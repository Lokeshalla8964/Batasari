-- ============================================================
-- BATASARI v5: SECRET PLACES TRAVELLERS SHARE
-- ============================================================
--
-- Locals know places no guide lists: a lake behind a village, a
-- viewpoint up a hill, a quiet waterfall. Travellers can now share them
-- - a name, a photo, a few words, and where it is - and others nearby
-- find them under Near you > Secret places.
--
-- A shared place is public at once; nobody approves it first. What
-- keeps it safe instead:
--   * the sharer is signed in, not suspended, and the photo is their
--     own upload;
--   * at most 5 places a day each, and the same place only once;
--   * no phone numbers or links in the name or words - no touts, no
--     "call this number for a guide" scams;
--   * the sharer marks the risks (deep water, steep edges...) and
--     everyone sees the warning;
--   * only the sharer's first name is shown, and others see a place
--     two hours after it is shared, never the time;
--   * three reports hide a place at once, until staff look; staff can
--     keep it or remove it with its photo (backend/moderation.js).
--
-- Run once in the Supabase SQL Editor. Expect
-- "Batasari v5 secret places ready".

create table if not exists public.secret_places (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  author_name text not null default 'Traveller',
  name text not null check (char_length(btrim(name)) between 3 and 60),
  about text not null default '' check (char_length(about) <= 400),
  lat double precision not null check (lat between 6 and 37.6),
  lng double precision not null check (lng between 68 and 97.5),
  photo_url text not null,
  risks text[] not null default '{}'
    check (risks <@ array['deep_water', 'steep', 'slippery', 'remote', 'wild_animals', 'permission']::text[]),
  report_count integer not null default 0,
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists secret_places_where_idx
  on public.secret_places (lat, lng) where not hidden;

create index if not exists secret_places_author_idx
  on public.secret_places (author_id, created_at desc);

alter table public.secret_places enable row level security;

-- Everyone sees the places that are not hidden - two hours after they
-- were shared, since the place is where the sharer stood: nobody can
-- tell they are there at that moment. The sharer sees theirs at once,
-- and staff see everything. Two policies: anon may not call is_staff().
drop policy if exists secret_places_read_public on public.secret_places;
create policy secret_places_read_public on public.secret_places
  for select to anon
  using (not hidden and created_at < now() - interval '2 hours');

drop policy if exists secret_places_read on public.secret_places;
create policy secret_places_read on public.secret_places
  for select to authenticated
  using (
    (not hidden and created_at < now() - interval '2 hours')
    or author_id = (select auth.uid())
    or public.is_staff()
  );

drop policy if exists secret_places_insert_own on public.secret_places;
create policy secret_places_insert_own on public.secret_places
  for insert to authenticated
  with check (author_id = (select auth.uid()));

drop policy if exists secret_places_update_own on public.secret_places;
create policy secret_places_update_own on public.secret_places
  for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));

drop policy if exists secret_places_delete on public.secret_places;
create policy secret_places_delete on public.secret_places
  for delete to authenticated
  using (author_id = (select auth.uid()) or public.is_staff());

-- While suspended: no new places and no edits (as v3_moderation.sql
-- does for posts and trips).
drop policy if exists not_suspended_insert on public.secret_places;
create policy not_suspended_insert on public.secret_places as restrictive
  for insert to authenticated
  with check (not public.am_i_suspended());

drop policy if exists not_suspended_update on public.secret_places;
create policy not_suspended_update on public.secret_places as restrictive
  for update to authenticated
  using (not public.am_i_suspended())
  with check (not public.am_i_suspended());

-- Only these columns can be written by travellers; the rest are set by
-- the guard below or by staff through the backend.
revoke all on table public.secret_places from anon, authenticated;
grant select on table public.secret_places to anon, authenticated;
grant insert (name, about, lat, lng, photo_url, risks) on table public.secret_places to authenticated;
grant update (name, about, risks) on table public.secret_places to authenticated;
grant delete on table public.secret_places to authenticated;
grant select, insert, update, delete on table public.secret_places to service_role;

create or replace function public.secret_places_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_first text;
  v_today integer;
  v_text text;
begin
  if tg_op = 'INSERT' then
    new.author_id := (select auth.uid());

    if new.author_id is null then
      raise exception 'Sign in to share a place' using errcode = '42501';
    end if;

    -- The first name only: a secret place is shared with strangers.
    select nullif(split_part(btrim(p.full_name), ' ', 1), '')
      into v_first
      from public.profiles p
     where p.id = new.author_id;

    new.author_name := coalesce(v_first, 'Traveller');
    new.report_count := 0;
    new.hidden := false;
    new.created_at := now();

    if new.photo_url not like
         'https://iglnnsbtdbipkgiijbjg.supabase.co/storage/v1/object/public/secret-places/'
         || new.author_id::text || '/%'
       or new.photo_url like '%..%' then
      raise exception 'The photo must be your own upload' using errcode = '22023';
    end if;

    select count(*)
      into v_today
      from public.secret_places s
     where s.author_id = new.author_id
       and s.created_at > now() - interval '1 day';

    if v_today >= 5 then
      raise exception 'You can share up to 5 places a day' using errcode = 'P0001';
    end if;

    if exists (
      select 1
        from public.secret_places s
       where s.author_id = new.author_id
         and lower(btrim(s.name)) = lower(btrim(new.name))
         and abs(s.lat - new.lat) < 0.003
         and abs(s.lng - new.lng) < 0.003
    ) then
      raise exception 'You have already shared this place' using errcode = 'P0001';
    end if;
  end if;

  new.name := btrim(regexp_replace(new.name, '\s+', ' ', 'g'));
  new.about := btrim(coalesce(new.about, ''));

  -- No phone numbers (ten digits or more, spaced or dashed - not
  -- opening hours like 6.00-18.00) and no links.
  v_text := new.name || ' ' || new.about;

  if v_text ~ '(\d[ -]?){10,}'
     or v_text ~* '(https?://|www\.|wa\.me|t\.me|\.(com|in|net|org|co|link|ly)\y)' then
    raise exception 'Please leave out phone numbers and links' using errcode = '22023';
  end if;

  return new;
end;
$$;

drop trigger if exists secret_places_guard on public.secret_places;

create trigger secret_places_guard
  before insert or update on public.secret_places
  for each row execute function public.secret_places_guard();

-- ------------------------------------------------------------
-- REPORTS
-- ------------------------------------------------------------

create table if not exists public.secret_place_reports (
  place_id uuid not null references public.secret_places (id) on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  reason text not null check (reason in ('fake', 'unsafe', 'private', 'offensive', 'spam', 'other')),
  created_at timestamptz not null default now(),
  primary key (place_id, reporter_id)
);

alter table public.secret_place_reports enable row level security;

-- Reporting stays open while suspended, as blocking does: it protects
-- people.
drop policy if exists secret_place_reports_insert_own on public.secret_place_reports;
create policy secret_place_reports_insert_own on public.secret_place_reports
  for insert to authenticated
  with check (reporter_id = (select auth.uid()));

drop policy if exists secret_place_reports_read on public.secret_place_reports;
create policy secret_place_reports_read on public.secret_place_reports
  for select to authenticated
  using (reporter_id = (select auth.uid()) or public.is_staff());

revoke all on table public.secret_place_reports from anon, authenticated;
grant select on table public.secret_place_reports to authenticated;
grant insert (place_id, reason) on table public.secret_place_reports to authenticated;
grant select, insert, update, delete on table public.secret_place_reports to service_role;

-- Each report counts once per person; the third hides the place until
-- staff look.
create or replace function public.secret_place_reported()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.secret_places s
     set report_count = s.report_count + 1,
         hidden = s.hidden or s.report_count + 1 >= 3
   where s.id = new.place_id;

  return new;
end;
$$;

drop trigger if exists secret_place_reported on public.secret_place_reports;

create trigger secret_place_reported
  after insert on public.secret_place_reports
  for each row execute function public.secret_place_reported();

-- ------------------------------------------------------------
-- PHOTOS
-- ------------------------------------------------------------

-- Public by link, like post photos; nobody can list the bucket but
-- their own folder (storage_no_public_listing.sql).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('secret-places', 'secret-places', true, 8388608,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do update
  set public = true,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists secret_places_upload_own on storage.objects;
create policy secret_places_upload_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'secret-places'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and not public.am_i_suspended()
  );

drop policy if exists secret_places_list_own on storage.objects;
create policy secret_places_list_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'secret-places'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists secret_places_delete_own on storage.objects;
create policy secret_places_delete_own on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'secret-places'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

select 'Batasari v5 secret places ready';
