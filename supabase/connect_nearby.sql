-- ============================================================
-- CONNECT NEARBY (Lokesh, 20 Dec 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- His notes: Connect had too many filters - keep All, Nearby, Online,
-- Age and Language. "Nearby keep free use not premium." "Show them all
-- who are nearby traveller in any place train or flight or bus."
-- "Language filter show them the language who are there and
-- available."
--
-- Nearby is free, and only for Verified travellers who turn it on:
--   * Turning it on keeps a rough spot - rounded to 2 decimals, about a
--     kilometre - until 24 hours after they last opened Nearby. Turning
--     it off deletes it at once; an hourly job deletes the old ones.
--   * They see Verified travellers who also turned it on, within 10 km,
--     nearest first: how far in whole kilometres ("under 2" when
--     closer) and when that spot was last updated. Never the spot,
--     never a map.
--   * The same rules as the rest of Connect: blocks, suspensions,
--     "searchable", and "Only women" both ways.
--   * A spot moves at most once in 5 minutes, so nobody can try place
--     after place to look around.
--
-- connect_people also returns each traveller's languages now, so the
-- app's Language filter lists only the languages of the travellers
-- shown. It is dropped and made again because its columns change; the
-- parameters are the same, so every app version's calls still match.

-- ============================================================
-- ROUGH SPOTS
-- ============================================================

create table if not exists public.nearby_spots (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  lat numeric(5, 2) not null check (lat between -90 and 90),
  lng numeric(5, 2) not null check (lng between -180 and 180),
  -- When this spot was taken: the app shows "20 min ago".
  spot_at timestamptz not null default now(),
  until timestamptz not null
);

alter table public.nearby_spots enable row level security;
-- No policies: only the functions below read or write it.
revoke all on public.nearby_spots from public, anon, authenticated;

-- ============================================================
-- TURN ON, CHECK, TURN OFF
-- ============================================================

-- Shows you in Nearby at your rough spot; returns until when. Called
-- each time Nearby opens, so the 24 hours count from the last visit.
create or replace function public.nearby_show_me(
  p_lat double precision,
  p_lng double precision
)
returns timestamptz
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_until timestamptz := now() + interval '24 hours';
begin
  if v_me is null then
    raise exception 'Sign in to use Nearby.'
      using errcode = 'insufficient_privilege';
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = v_me and coalesce(p.is_verified, false)
  ) then
    raise exception 'Get the Verified tick to use Nearby.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  if p_lat is null or p_lng is null
     or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'Nearby needs your location.'
      using errcode = 'invalid_parameter_value';
  end if;

  insert into public.nearby_spots as s (user_id, lat, lng, spot_at, until)
  values (v_me, round(p_lat::numeric, 2), round(p_lng::numeric, 2), now(), v_until)
  on conflict (user_id) do update
    set until = excluded.until,
        -- A new place at most once in 5 minutes.
        lat = case when s.spot_at <= now() - interval '5 minutes'
                   then excluded.lat else s.lat end,
        lng = case when s.spot_at <= now() - interval '5 minutes'
                   then excluded.lng else s.lng end,
        spot_at = case when s.spot_at <= now() - interval '5 minutes'
                       then excluded.spot_at else s.spot_at end;

  return v_until;
end;
$$;

-- Until when you're in Nearby, or null when you aren't.
create or replace function public.my_nearby()
returns timestamptz
language sql
stable
security definer
set search_path to ''
as $$
  select s.until
  from public.nearby_spots s
  where s.user_id = (select auth.uid())
    and s.until > now()
$$;

-- Takes you out of Nearby: your rough spot is deleted at once.
create or replace function public.nearby_stop()
returns void
language sql
security definer
set search_path to ''
as $$
  delete from public.nearby_spots
  where user_id = (select auth.uid())
$$;

-- ============================================================
-- WHO IS NEARBY
-- ============================================================

-- Verified travellers in Nearby within 10 km of your own rough spot -
-- only when you're in Nearby too. Age is a Premium filter, as in
-- connect_people.
create or replace function public.connect_nearby(
  p_min_age integer default null,
  p_max_age integer default null,
  p_limit integer default 60
)
returns table (
  id uuid,
  full_name text,
  profile_image_url text,
  home_city text,
  age integer,
  verified_gender text,
  heading_to text,
  heading_from date,
  heading_until date,
  online boolean,
  connection text,
  languages text,
  distance_km integer,
  spot_at timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  with me as (
    select p.id,
           coalesce(p.verified_gender, 'unspecified') as grp,
           p.connect_mode,
           public.user_tier(p.id) = 'premium' as member,
           s.lat,
           s.lng
    from public.profiles p
    join public.nearby_spots s on s.user_id = p.id and s.until > now()
    where p.id = (select auth.uid())
      and coalesce(p.is_verified, false)
      and not public.is_suspended(p.id)
  ),
  near as (
    select p.*,
           s.spot_at as seen_at,
           6371 * 2 * asin(sqrt(
             power(sin(radians((s.lat - me.lat)::float8) / 2), 2)
             + cos(radians(me.lat::float8)) * cos(radians(s.lat::float8))
               * power(sin(radians((s.lng - me.lng)::float8) / 2), 2)
           )) as km,
           case when p.heading_to is not null
                 and coalesce(p.heading_until, p.heading_from, current_date) >= current_date
                then p.heading_to end as going,
           (p.last_seen_at > now() - interval '5 minutes') as is_online
    from me
    join public.nearby_spots s
      on s.user_id <> me.id
     and s.until > now()
     -- A quick box of about 11 km first, then the exact distance.
     and abs(s.lat - me.lat) <= 0.1
     and abs(s.lng - me.lng) <= 0.1 / greatest(cos(radians(me.lat::float8)), 0.2)
    join public.profiles p on p.id = s.user_id
    where coalesce(p.is_verified, false)
      and p.searchable
      and not public.is_blocked_between(me.id, p.id)
      and not public.is_suspended(p.id)
      -- Their choice: in "own", only their group sees them.
      and (p.connect_mode = 'all'
           or coalesce(p.verified_gender, 'unspecified') = me.grp)
      -- Your choice: in "own", you see only your group.
      and (me.connect_mode = 'all'
           or coalesce(p.verified_gender, 'unspecified') = me.grp)
  )
  select n.id,
         nullif(btrim(n.full_name), ''),
         n.profile_image_url,
         nullif(btrim(n.home_city), ''),
         extract(year from age(n.date_of_birth))::int,
         public.shown_gender(n.verified_gender, n.is_verified, n.gender),
         n.going,
         case when n.going is not null then n.heading_from end,
         case when n.going is not null then n.heading_until end,
         coalesce(n.is_online, false),
         coalesce((
           select case
                    when c.status = 'accepted' then 'connected'
                    when c.requester = me.id then 'sent'
                    else 'received'
                  end
           from public.connections c
           where least(c.requester, c.addressee) = least(me.id, n.id)
             and greatest(c.requester, c.addressee) = greatest(me.id, n.id)
         ), 'none'),
         nullif(btrim(n.languages), ''),
         -- Whole kilometres; closer than 2 comes back as 1 ("Under 2 km").
         case when n.km < 2 then 1 else round(n.km)::int end,
         n.seen_at
  from near n, me
  where n.km <= 10
    and (not me.member or p_min_age is null
         or extract(year from age(n.date_of_birth)) >= p_min_age)
    and (not me.member or p_max_age is null
         or extract(year from age(n.date_of_birth)) <= p_max_age)
  order by n.km, n.seen_at desc
  limit least(greatest(coalesce(p_limit, 60), 1), 100);
$$;

revoke all on function public.nearby_show_me(double precision, double precision) from public, anon;
revoke all on function public.my_nearby() from public, anon;
revoke all on function public.nearby_stop() from public, anon;
revoke all on function public.connect_nearby(integer, integer, integer) from public, anon;
grant execute on function public.nearby_show_me(double precision, double precision) to authenticated;
grant execute on function public.my_nearby() to authenticated;
grant execute on function public.nearby_stop() to authenticated;
grant execute on function public.connect_nearby(integer, integer, integer) to authenticated;

-- Old spots go within the hour, even when nobody opens Nearby.
select cron.unschedule(jobid) from cron.job where jobname = 'nearby-spots-cleanup';

select cron.schedule(
  'nearby-spots-cleanup',
  '13 * * * *',
  $$ delete from public.nearby_spots where until < now() $$
);

-- ============================================================
-- CONNECT_PEOPLE: AS LIVE, PLUS LANGUAGES
-- ============================================================

drop function if exists public.connect_people(text, text, boolean, integer, text, integer, integer);

create function public.connect_people(
  p_place text default null,
  p_gender text default null,
  p_online_only boolean default false,
  p_limit integer default 60,
  p_language text default null,
  p_min_age integer default null,
  p_max_age integer default null
)
returns table (
  id uuid,
  full_name text,
  profile_image_url text,
  home_city text,
  age integer,
  verified_gender text,
  heading_to text,
  heading_from date,
  heading_until date,
  online boolean,
  connection text,
  languages text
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
         ), 'none'),
         -- The app's Language filter lists the languages of those shown.
         nullif(btrim(pe.languages), '')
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

-- Confirm.
select
  to_regclass('public.nearby_spots') is not null                       as spots_table,
  to_regprocedure('public.connect_nearby(integer, integer, integer)') is not null as connect_nearby,
  to_regprocedure('public.nearby_show_me(double precision, double precision)') is not null as show_me,
  (select count(*) from cron.job where jobname = 'nearby-spots-cleanup') = 1 as cleanup_job,
  exists (select 1 from information_schema.routines r
          join information_schema.parameters x on x.specific_name = r.specific_name
          where r.routine_schema = 'public' and r.routine_name = 'connect_people'
            and x.parameter_mode = 'OUT' and x.parameter_name = 'languages') as people_languages;
