-- ============================================================
-- SECURITY TIGHTENING (release 4)
-- ============================================================
--
-- From a security review of the app, website, portals and database:
--
--   * Posts: the author's name now comes from their profile, and a
--     post's photo must sit in the author's own folder. Before, the
--     app sent both and the database took them as given - so anyone
--     could post as "Batasari Team", or point a post at another
--     person's photo.
--   * Profile photos: must be the person's own upload in the avatars
--     folder. A "javascript:" address saved there would have run in
--     the staff portal when a reviewer clicked the photo.
--   * The avatars bucket takes only images, up to 8 MB, the same as
--     travel-posts and chat-photos. It accepted any file of any size,
--     which let anyone host web pages or large files on Batasari's
--     storage.
--   * Verification selfies: a rejected one is deleted at once; the
--     approved one is kept as proof of identity, seen by staff only
--     through a Safety report about that person, every look recorded.
--     Decisions record who made them.
--   * Chat safety, "reviewed when reported":
--       - every new chat opens with a notice that chats are monitored
--         for safety and reviewed when someone reports them;
--       - staff can read a chat only through a Safety report made from
--         inside it by one of its members, for 90 days, and every
--         time they open one it is logged (chat_review_log);
--       - chat photos follow the same rule - staff could previously
--         open any chat photo.
--
-- Every existing row already passes these checks (checked before
-- writing this). Run once in the Supabase SQL Editor.

-- ------------------------------------------------------------
-- POSTS
-- ------------------------------------------------------------

create or replace function public.travel_posts_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  select nullif(btrim(p.full_name), '')
    into v_name
    from public.profiles p
   where p.id = new.author_id;

  new.author_name := coalesce(v_name, 'Traveller');

  if new.image_url is not null and (
       new.image_url not like
         'https://iglnnsbtdbipkgiijbjg.supabase.co/storage/v1/object/public/travel-posts/'
         || new.author_id::text || '/%'
       or new.image_url like '%..%'
     ) then
    raise exception 'A post photo must be your own upload'
      using errcode = '22023';
  end if;

  return new;
end;
$$;

drop trigger if exists travel_posts_guard on public.travel_posts;

create trigger travel_posts_guard
  before insert on public.travel_posts
  for each row execute function public.travel_posts_guard();

-- ------------------------------------------------------------
-- PROFILE PHOTOS
-- ------------------------------------------------------------

alter table public.profiles
  drop constraint if exists profiles_image_url_own_avatar;

alter table public.profiles
  add constraint profiles_image_url_own_avatar check (
    profile_image_url is null
    or profile_image_url = ''
    or (
      profile_image_url like
        'https://iglnnsbtdbipkgiijbjg.supabase.co/storage/v1/object/public/avatars/'
        || id::text || '/%'
      and profile_image_url not like '%..%'
    )
  );

-- ------------------------------------------------------------
-- AVATARS BUCKET
-- ------------------------------------------------------------

update storage.buckets
   set file_size_limit = 8388608,
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
 where id = 'avatars';

-- ------------------------------------------------------------
-- CHAT SAFETY NOTICE
-- ------------------------------------------------------------
--
-- The app shows a system message as "<name> <text>" ("Ravi joined the
-- trip"), so the notice is written to follow the owner's name:
-- "Ravi started this chat. ...". System messages never notify anyone
-- (my_updates counts text and photo only) and members can't delete
-- them.

create or replace function public.chat_safety_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  begin
    insert into public.trip_group_messages (group_id, user_id, kind, body)
    values (
      new.id,
      new.owner_id,
      'system',
      'started this chat. 🛡️ Chats are monitored for safety: if anyone '
        || 'reports this chat, the Batasari safety team reviews it. '
        || 'Never share your UPI PIN or an OTP with anyone.'
    );
  exception when others then
    -- A notice must never stop a chat from being created.
    null;
  end;

  return new;
end;
$$;

drop trigger if exists trip_groups_safety_notice on public.trip_groups;

create trigger trip_groups_safety_notice
  after insert on public.trip_groups
  for each row execute function public.chat_safety_notice();

-- ------------------------------------------------------------
-- REVIEWING A REPORTED CHAT
-- ------------------------------------------------------------
--
-- A report made inside a chat reads
--   "Reported person: <name> (<user id>)\nWhere: squad <name> (<chat id>)"
-- or "Where: conversation (<chat id>)" for a one-to-one chat. Staff may
-- read a chat when such a Safety report names it, the person who sent
-- it is in that chat, and it is under 90 days old. Nothing else opens
-- a chat to staff.

create table if not exists public.chat_review_log (
  id uuid primary key default gen_random_uuid(),
  staff_id uuid not null references auth.users (id) on delete cascade,
  group_id uuid not null,
  ticket_id uuid,
  viewed_at timestamptz not null default now()
);

alter table public.chat_review_log enable row level security;

drop policy if exists chat_review_log_admin_read on public.chat_review_log;

create policy chat_review_log_admin_read on public.chat_review_log
  for select to authenticated
  using (public.is_admin());

revoke insert, update, delete on public.chat_review_log from anon, authenticated;

-- The chat a Safety ticket was raised from, when its sender is in it.
create or replace function public.reported_chat_of(p_ticket uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select g.id
    from public.support_tickets t
    cross join lateral (
      select (regexp_match(t.body, 'Where: [^\n]*\(([0-9a-fA-F-]{36})\)'))[1] as chat
    ) w
    join public.trip_groups g on g.id::text = lower(w.chat)
    join public.trip_group_members m on m.group_id = g.id and m.user_id = t.user_id
   where t.id = p_ticket
     and t.category = 'Safety'
     and t.created_at > now() - interval '90 days';
$$;

revoke execute on function public.reported_chat_of(uuid) from public, anon, authenticated;

-- Whether staff may see a chat's photos: the same rule, for any report.
create or replace function public.staff_can_review_folder(p_folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_staff()
     and p_folder ~ '^[0-9a-fA-F-]{36}$'
     and exists (
       select 1
         from public.support_tickets t
         join public.trip_group_members m
           on m.group_id = p_folder::uuid and m.user_id = t.user_id
        where t.category = 'Safety'
          and t.created_at > now() - interval '90 days'
          and position('(' || lower(p_folder) || ')' in lower(t.body)) > 0
     );
$$;

revoke execute on function public.staff_can_review_folder(text) from public, anon;
grant execute on function public.staff_can_review_folder(text) to authenticated;

-- The staff portal's "Read the reported chat". Returns the chat and its
-- last 300 messages, and logs who opened it.
create or replace function public.staff_reported_chat(p_ticket uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_chat uuid;
  v_result jsonb;
begin
  if not public.is_staff() then
    raise exception 'Staff only' using errcode = '42501';
  end if;

  v_chat := public.reported_chat_of(p_ticket);

  if v_chat is null then
    raise exception 'This report does not open a chat: it must be a Safety report sent from inside the chat by one of its members, in the last 90 days.'
      using errcode = '42501';
  end if;

  insert into public.chat_review_log (staff_id, group_id, ticket_id)
  values ((select auth.uid()), v_chat, p_ticket);

  select jsonb_build_object(
    'id', g.id,
    'name', g.name,
    'kind', g.kind,
    'messages', coalesce((
      select jsonb_agg(x order by at_ts)
        from (
          select m.created_at as at_ts,
                 jsonb_build_object(
                   'at', m.created_at,
                   'sender', coalesce(nullif(btrim(p.full_name), ''), 'Traveller'),
                   'sender_id', m.user_id,
                   'kind', m.kind,
                   'body', m.body,
                   'path', m.meta ->> 'path'
                 ) as x
            from public.trip_group_messages m
            left join public.profiles p on p.id = m.user_id
           where m.group_id = g.id
           order by m.created_at desc
           limit 300
        ) recent
    ), '[]'::jsonb)
  )
  into v_result
  from public.trip_groups g
  where g.id = v_chat;

  return v_result;
end;
$$;

revoke execute on function public.staff_reported_chat(uuid) from public, anon;
grant execute on function public.staff_reported_chat(uuid) to authenticated;

-- Chat photos: members, or staff reviewing a reported chat.
drop policy if exists chat_photos_read_members on storage.objects;

create policy chat_photos_read_members on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-photos'
    and (
      public.is_group_member_folder((storage.foldername(name))[2])
      or public.staff_can_review_folder((storage.foldername(name))[2])
    )
  );

-- ------------------------------------------------------------
-- LIKES ON TRAVEL HUMOUR POSTS
-- ------------------------------------------------------------
--
-- The app saves a like as "insert, or update if it is already there"
-- (an upsert), which Postgres only allows with UPDATE permission.
-- v2_more.sql took UPDATE away, so every Like has failed with
-- "permission denied" and the app showed "Couldn't save that. Check your
-- connection." Update is allowed again on your own likes only - a like
-- can't be moved into someone else's name.

grant update (post_id, user_id) on public.travel_post_likes to authenticated;

drop policy if exists travel_post_likes_update on public.travel_post_likes;

create policy travel_post_likes_update on public.travel_post_likes
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists not_suspended_update on public.travel_post_likes;

create policy not_suspended_update on public.travel_post_likes
  as restrictive for update to authenticated
  using (not public.am_i_suspended())
  with check (not public.am_i_suspended());

-- ------------------------------------------------------------
-- VERIFICATION PHOTOS: DELETED ONCE DECIDED
-- ------------------------------------------------------------
--
-- Staff approve or reject through the backend (verifications.js), which
-- deletes the selfie and records who decided. The request row stays -
-- the app shows the traveller their tick, or why to try again - but no
-- longer points at a photo, and says which staff member decided.

alter table public.verification_requests
  alter column selfie_path drop not null;

alter table public.verification_requests
  add column if not exists reviewed_by uuid references auth.users (id) on delete set null;

-- An approved selfie is kept while the account exists: it is the proof
-- of who a verified traveller is if they cheat or harm someone. Staff
-- see a selfie directly only while its request waits for a decision;
-- after that, only through a Safety report about that person (the
-- backend's /api/staff/reported-person-photo), and every look is
-- recorded here.

create table if not exists public.staff_access_log (
  id uuid primary key default gen_random_uuid(),
  staff_id uuid references auth.users (id) on delete set null,
  subject_id uuid,
  ticket_id uuid,
  what text not null,
  viewed_at timestamptz not null default now()
);

alter table public.staff_access_log enable row level security;

drop policy if exists staff_access_log_admin_read on public.staff_access_log;

create policy staff_access_log_admin_read on public.staff_access_log
  for select to authenticated
  using (public.is_admin());

revoke insert, update, delete on public.staff_access_log from anon, authenticated;

drop policy if exists verifications_read_own_or_staff on storage.objects;

create policy verifications_read_own_or_staff on storage.objects
  for select to authenticated
  using (
    bucket_id = 'verifications'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or (
        public.is_staff()
        and exists (
          select 1
            from public.verification_requests v
           where v.selfie_path = objects.name
             and v.status = 'pending'
        )
      )
    )
  );

select 'Batasari v4 security ready' as done;
