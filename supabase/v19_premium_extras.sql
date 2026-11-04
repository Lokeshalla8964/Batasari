-- ============================================================
-- v19: PREMIUM EXTRAS (Lokesh, 1 Nov 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- "Some option will hidden from normal users, it can show premium
-- users." Two more things Premium members get (with 2% off and first
-- look at private packages, v17). The app shows them to everyone with a
-- Premium lock; the database is what decides:
--
--   * Connect filters: people who speak a language, and an age range.
--     connect_people ignores them for anyone who isn't Premium.
--   * Trip boost: a member's own open, public trip goes to the top of
--     the trip lists for 24 hours, marked "Boosted". Once a week.
--
-- Nothing safety-related is behind Premium (SOS, Safe Mode, emergency
-- contacts, the family link, women-only trips, verification, report and
-- block stay free for everyone).

-- ============================================================
-- CONNECT FILTERS
-- ============================================================

-- As live, plus p_language, p_min_age and p_max_age. Dropped first:
-- new parameters would otherwise leave the old function alongside and
-- make every call ambiguous. The app's existing calls (four named
-- parameters) still match - the new ones default to null.
drop function if exists public.connect_people(text, text, boolean, integer);

create or replace function public.connect_people(
  p_place       text    default null,
  p_gender      text    default null,
  p_online_only boolean default false,
  p_limit       integer default 60,
  p_language    text    default null,
  p_min_age     integer default null,
  p_max_age     integer default null
)
returns table (
  id                uuid,
  full_name         text,
  profile_image_url text,
  home_city         text,
  age               integer,
  verified_gender   text,
  heading_to        text,
  heading_from      date,
  heading_until     date,
  online            boolean,
  connection        text
)
language sql
stable
security definer
set search_path to ''
as $$
  with me as (
    select p.id,
           coalesce(p.is_verified, false) as verified,
           p.verified_gender,
           coalesce(p.verified_gender, 'unspecified') as grp,
           p.connect_mode,
           -- The Premium filters count only for members.
           public.user_tier(p.id) = 'premium' as member
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  wanted as (
    -- "Goa, India" looks for Goa; % and _ are letters here, not wildcards.
    select nullif(
             replace(replace(replace(lower(btrim(split_part(coalesce(p_place, ''), ',', 1))),
               '\', '\\'), '%', '\%'), '_', '\_'),
             '') as place,
           nullif(
             replace(replace(replace(lower(btrim(coalesce(p_language, ''))),
               '\', '\\'), '%', '\%'), '_', '\_'),
             '') as language
  ),
  people as (
    select p.*,
           case when p.heading_to is not null
                 and coalesce(p.heading_until, p.heading_from, current_date) >= current_date
                then p.heading_to end as going,
           (p.last_seen_at > now() - interval '5 minutes') as is_online,
           coalesce(p.verified_gender, 'unspecified') as grp
    from public.profiles p, me
    where p.id <> me.id
      and coalesce(p.is_verified, false)
      and p.searchable
      and not public.is_blocked_between(me.id, p.id)
      and not public.is_suspended(p.id)
      -- Their choice: in "own", only their group sees them.
      and (p.connect_mode = 'all'
           or (me.verified and coalesce(p.verified_gender, 'unspecified') = me.grp))
      -- Your choice: in "own", you see only your group.
      and (me.connect_mode = 'all'
           or coalesce(p.verified_gender, 'unspecified') = me.grp)
  )
  select pe.id,
         nullif(btrim(pe.full_name), ''),
         pe.profile_image_url,
         nullif(btrim(pe.home_city), ''),
         extract(year from age(pe.date_of_birth))::int,
         -- Shown on every card (1.0.7): Female, Male or Prefer not to say.
         public.shown_gender(pe.verified_gender, pe.is_verified, pe.gender),
         pe.going,
         case when pe.going is not null then pe.heading_from end,
         case when pe.going is not null then pe.heading_until end,
         me.verified and coalesce(pe.is_online, false),
         coalesce((
           select case
                    when c.status = 'accepted' then 'connected'
                    when c.requester = me.id then 'sent'
                    else 'received'
                  end
           from public.connections c
           where least(c.requester, c.addressee) = least(me.id, pe.id)
             and greatest(c.requester, c.addressee) = greatest(me.id, pe.id)
         ), 'none')
  from people pe, me, wanted w
  where (p_gender is null
         or (p_gender in ('woman', 'man') and pe.verified_gender = p_gender)
         or (p_gender = 'unspecified' and pe.verified_gender is null))
    and (w.place is null or lower(pe.going) like '%' || w.place || '%')
    and (not coalesce(p_online_only, false) or (me.verified and coalesce(pe.is_online, false)))
    -- Without a place: people going somewhere, or online now.
    and (w.place is not null or pe.going is not null or (me.verified and coalesce(pe.is_online, false)))
    -- Premium: a language they speak, and an age range.
    and (not me.member or w.language is null
         or lower(coalesce(pe.languages, '')) like '%' || w.language || '%')
    and (not me.member or p_min_age is null
         or extract(year from age(pe.date_of_birth)) >= p_min_age)
    and (not me.member or p_max_age is null
         or extract(year from age(pe.date_of_birth)) <= p_max_age)
  order by (me.verified and coalesce(pe.is_online, false)) desc,
           (pe.going is not null) desc,
           pe.heading_from asc nulls last,
           pe.last_seen_at desc nulls last
  limit least(greatest(coalesce(p_limit, 60), 1), 100);
$$;

revoke all on function public.connect_people(text, text, boolean, integer, text, integer, integer) from public, anon;
grant execute on function public.connect_people(text, text, boolean, integer, text, integer, integer) to authenticated;

-- ============================================================
-- TRIP BOOST
-- ============================================================

-- Until when a trip is at the top of the lists. The app sorts boosted
-- trips first and marks them "Boosted".
alter table public.companion_trips
  add column if not exists boosted_until timestamptz;

-- Every boost, for "once a week".
create table if not exists public.trip_boosts (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  trip_id    uuid not null references public.companion_trips (id) on delete cascade,
  boosted_at timestamptz not null default now()
);

create index if not exists trip_boosts_user_idx
  on public.trip_boosts (user_id, boosted_at desc);

alter table public.trip_boosts enable row level security;
revoke all on public.trip_boosts from anon, authenticated;

-- When the caller can boost next: now, or 7 days after their last.
create or replace function public.my_next_boost()
returns timestamptz
language sql
stable
security definer
set search_path to ''
as $$
  select greatest(
    now(),
    coalesce((select max(b.boosted_at) + interval '7 days'
              from public.trip_boosts b
              where b.user_id = (select auth.uid())), now())
  );
$$;

-- Boosts one of the caller's own open, public trips for 24 hours.
create or replace function public.boost_my_trip(p_trip_id uuid)
returns timestamptz
language plpgsql
security definer
set search_path to ''
as $$
declare
  me      uuid := (select auth.uid());
  v_until timestamptz;
begin
  if me is null then
    raise exception 'sign in first';
  end if;

  if coalesce(public.user_tier(me), 'free') <> 'premium' then
    raise exception 'boosting a trip is part of Premium';
  end if;

  if not exists (
    select 1 from public.companion_trips t
    where t.id = p_trip_id
      and t.creator_id = me
      and t.status = 'open'
      and t.visibility = 'public'
      and t.trip_date >= (now() at time zone 'Asia/Kolkata')::date
  ) then
    raise exception 'only your own open, public trip can be boosted';
  end if;

  if exists (
    select 1 from public.trip_boosts b
    where b.user_id = me and b.boosted_at > now() - interval '7 days'
  ) then
    raise exception 'one boost a week - your next one is ready 7 days after the last';
  end if;

  v_until := now() + interval '24 hours';

  update public.companion_trips
  set boosted_until = v_until
  where id = p_trip_id;

  insert into public.trip_boosts (user_id, trip_id) values (me, p_trip_id);

  return v_until;
end;
$$;

revoke all on function public.my_next_boost() from public, anon;
revoke all on function public.boost_my_trip(uuid) from public, anon;
grant execute on function public.my_next_boost() to authenticated;
grant execute on function public.boost_my_trip(uuid) to authenticated;

-- Confirm.
select
  exists (select 1 from information_schema.columns
          where table_schema = 'public' and table_name = 'companion_trips'
            and column_name = 'boosted_until')             as boost_column,
  to_regclass('public.trip_boosts') is not null              as boosts_table,
  to_regprocedure('public.connect_people(text, text, boolean, integer, text, integer, integer)') is not null
                                                             as connect_filters;
