-- ============================================================
-- v13: DAY PLANS WITH MANY STOPS (Lokesh, 19-20 Oct 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- A day out can now have as many stops as the day holds - a temple, then
-- lunch, then the zoo, then shopping, then a movie - each at a real
-- place. A plan is public (anyone can find it and ask to join the whole
-- day or only some stops) or private (only the people invited: family,
-- friends, colleagues). On the day each stop is ticked when someone
-- reaches it.
--
--   * companion_trip_stops: the day's stops, in order - words and places
--     only. A place's website or WhatsApp always comes from Batasari's
--     own server, checked, never from what someone typed.
--   * companion_trips.visibility, with_who and invite_code.
--   * companion_trip_invites: connections the organiser invited. They
--     join straight away (Lokesh, 20 Oct).
--   * companion_trip_requests.stop_ids: the stops someone asked to join;
--     none means the whole day.
--   * companion_trip_stop_ticks: who reached which stop, and when - only
--     "reached", never anyone's location.
--
-- Private plans never show in Explore, search, trending, the guest list
-- or the weekly nudge. Someone with a private plan's link can see it and
-- ask to join; they need the Verified tick, as for any plan, and the
-- organiser accepts (Lokesh, 20 Oct).

-- ------------------------------------------------------------
-- Plans: public or private, who it's with, the private link
-- ------------------------------------------------------------

alter table public.companion_trips add column if not exists visibility text not null default 'public';
alter table public.companion_trips drop constraint if exists companion_trips_visibility_check;
alter table public.companion_trips add constraint companion_trips_visibility_check
  check (visibility in ('public', 'private'));

alter table public.companion_trips add column if not exists with_who text;
alter table public.companion_trips drop constraint if exists companion_trips_with_who_check;
alter table public.companion_trips add constraint companion_trips_with_who_check
  check (with_who is null or with_who in ('family', 'friends', 'colleagues', 'other'));

-- The private plan's link: app.batasariapp.com/plan/<code>.
alter table public.companion_trips add column if not exists invite_code text;
create unique index if not exists companion_trips_invite_code_idx
  on public.companion_trips (invite_code) where invite_code is not null;

-- Meals, the zoo, caves, waterfalls and boating join the list.
alter table public.companion_trips drop constraint if exists companion_trips_activity_check;
alter table public.companion_trips add constraint companion_trips_activity_check
  check (activity is null or activity = any (array[
    'Roam the city',
    'Shopping',
    'Movie',
    'Food walk',
    'Cafe hopping',
    'Sports',
    'Event or concert',
    'Hangout spot',
    'Park or lake',
    'Gym',
    'Morning ride or trek',
    'Go-karting',
    'Amusement or water park',
    'Bowling or gaming',
    'Local sightseeing',
    'Temple visit',
    'Museum',
    'Photo walk',
    'Something else',
    'Breakfast',
    'Lunch',
    'Dinner',
    'Zoo',
    'Caves',
    'Waterfall',
    'Boating'
  ]));

-- A private plan gets its link's code, unguessable; a public one has none.
create or replace function public.day_plan_code()
returns trigger
language plpgsql
set search_path to ''
as $$
begin
  if new.visibility = 'private' and new.invite_code is null then
    new.invite_code := left(replace(gen_random_uuid()::text, '-', ''), 16);
  elsif new.visibility = 'public' then
    new.invite_code := null;
  end if;

  return new;
end;
$$;

drop trigger if exists companion_trips_day_plan_code on public.companion_trips;
create trigger companion_trips_day_plan_code
  before insert or update of visibility on public.companion_trips
  for each row execute function public.day_plan_code();

-- ------------------------------------------------------------
-- Stops
-- ------------------------------------------------------------

create table if not exists public.companion_trip_stops (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.companion_trips (id) on delete cascade,
  position integer not null check (position between 0 and 29),
  -- One of the activities, or the organiser's own words ("Snow World").
  activity text not null check (char_length(activity) between 1 and 40),
  place_name text check (place_name is null or char_length(place_name) between 1 and 120),
  place_lat double precision check (place_lat is null or place_lat between -90 and 90),
  place_lng double precision check (place_lng is null or place_lng between -180 and 180),
  -- The place on the map or on Wikidata, for its checked links.
  place_ref text check (place_ref is null
    or place_ref ~ '^((node|way|relation)/[0-9]{1,12}|wikidata/Q[0-9]{1,10})$'),
  start_time text check (start_time is null or char_length(start_time) <= 10),
  created_at timestamptz not null default now()
);

create index if not exists companion_trip_stops_trip_idx
  on public.companion_trip_stops (trip_id, position);

alter table public.companion_trip_stops enable row level security;
revoke all on public.companion_trip_stops from anon, authenticated;
grant select on public.companion_trip_stops to authenticated;

-- A stop shows to whoever can see its plan (the plan's own rule
-- decides). Written only through save_day_plan_stops().
drop policy if exists companion_trip_stops_select on public.companion_trip_stops;
create policy companion_trip_stops_select on public.companion_trip_stops
  for select to authenticated
  using (exists (select 1 from public.companion_trips t where t.id = trip_id));

-- ------------------------------------------------------------
-- Invites, and joining some stops
-- ------------------------------------------------------------

create table if not exists public.companion_trip_invites (
  trip_id uuid not null references public.companion_trips (id) on delete cascade,
  invitee_id uuid not null references auth.users (id) on delete cascade,
  invited_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (trip_id, invitee_id)
);

create index if not exists companion_trip_invites_invitee_idx
  on public.companion_trip_invites (invitee_id);

alter table public.companion_trip_invites enable row level security;
revoke all on public.companion_trip_invites from anon, authenticated;
grant select on public.companion_trip_invites to authenticated;

drop policy if exists companion_trip_invites_select on public.companion_trip_invites;
create policy companion_trip_invites_select on public.companion_trip_invites
  for select to authenticated
  using (invitee_id = (select auth.uid()) or invited_by = (select auth.uid()) or public.is_staff());

create or replace function public.is_invited_to_trip(p_trip uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.companion_trip_invites i
    where i.trip_id = p_trip and i.invitee_id = (select auth.uid())
  );
$$;

-- The stops someone asked to join; none means the whole day.
alter table public.companion_trip_requests add column if not exists stop_ids uuid[];

-- ------------------------------------------------------------
-- Ticks: who reached which stop
-- ------------------------------------------------------------

create table if not exists public.companion_trip_stop_ticks (
  stop_id uuid not null references public.companion_trip_stops (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  reached_at timestamptz not null default now(),
  -- Ticked by hand rather than on arriving.
  by_hand boolean not null default false,
  primary key (stop_id, user_id)
);

create index if not exists companion_trip_stop_ticks_user_idx
  on public.companion_trip_stop_ticks (user_id);

alter table public.companion_trip_stop_ticks enable row level security;
revoke all on public.companion_trip_stop_ticks from anon, authenticated;

-- ------------------------------------------------------------
-- Who sees a plan
-- ------------------------------------------------------------

-- Public plans as before; a private plan only for the people in it,
-- the people invited, and staff.
drop policy if exists companion_trips_select on public.companion_trips;
create policy companion_trips_select on public.companion_trips
  for select to authenticated
  using (
    (visibility = 'public'
      and trip_date >= (select public.today_in_india())
      and (coalesce(who_can_join, 'anyone') = 'anyone'
           or who_can_join = (select public.my_trip_group())))
    or public.is_part_of_trip(id, creator_id)
    or public.is_invited_to_trip(id)
  );

-- Asking to join, as live (verified only, the date, women/men only),
-- and now: a private plan only for someone invited or with its link,
-- and only the plan's own stops.
create or replace function public.guard_trip_request()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  me_verified boolean;
  me_gender text;
  rule text;
  leaves date;
  shown text;
begin
  if (select auth.uid()) is null then
    return new;
  end if;

  select p.is_verified, p.verified_gender
  into me_verified, me_gender
  from public.profiles p
  where p.id = new.requester_id;

  if not coalesce(me_verified, false) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  select t.who_can_join, t.trip_date, t.visibility into rule, leaves, shown
  from public.companion_trips t
  where t.id = new.trip_id;

  if leaves < public.today_in_india() then
    raise exception 'This trip has already left - its date has passed.'
      using errcode = 'check_violation', hint = 'trip_past';
  end if;

  if rule = 'women_only' and me_gender is distinct from 'woman' then
    raise exception 'This trip is for verified women only.'
      using errcode = 'insufficient_privilege', hint = 'women_only';
  elsif rule = 'men_only' and me_gender is distinct from 'man' then
    raise exception 'This trip is for verified men only.'
      using errcode = 'insufficient_privilege', hint = 'men_only';
  end if;

  if shown = 'private'
     and not exists (
       select 1 from public.companion_trip_invites i
       where i.trip_id = new.trip_id and i.invitee_id = new.requester_id
     )
     and coalesce(current_setting('batasari.plan_link', true), '') <> new.trip_id::text then
    raise exception 'This plan is private - ask the organiser for its link.'
      using errcode = 'insufficient_privilege', hint = 'private_plan';
  end if;

  if new.stop_ids is not null and cardinality(new.stop_ids) = 0 then
    new.stop_ids := null;
  end if;

  if new.stop_ids is not null and exists (
    select 1 from unnest(new.stop_ids) as s (id)
    where not exists (
      select 1 from public.companion_trip_stops st
      where st.id = s.id and st.trip_id = new.trip_id
    )
  ) then
    raise exception 'Those stops aren''t part of this plan.'
      using errcode = 'check_violation', hint = 'bad_stops';
  end if;

  return new;
end;
$$;

-- ------------------------------------------------------------
-- Saving a plan's stops
-- ------------------------------------------------------------

-- The organiser's stops, in order. A stop sent with its id is kept (its
-- ticks stay); one left out is removed; one without an id is added. The
-- plan's own activity follows its first stop, for older copies of the
-- app that show only one.
create or replace function public.save_day_plan_stops(p_trip uuid, p_stops jsonb)
returns integer
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_count integer := jsonb_array_length(coalesce(p_stops, '[]'::jsonb));
  v_stop jsonb;
  v_pos integer := 0;
  v_text text;
  v_keep uuid[] := '{}';
  v_id uuid;
  v_first text;
begin
  if v_me is null or not exists (
    select 1 from public.companion_trips t where t.id = p_trip and t.creator_id = v_me
  ) then
    raise exception 'Only the organiser can change the plan''s stops' using errcode = '42501';
  end if;

  if v_count < 1 or v_count > 20 then
    raise exception 'A day plan has 1 to 20 stops' using errcode = '22023';
  end if;

  for v_stop in select value from jsonb_array_elements(p_stops) loop
    v_text := btrim(coalesce(v_stop->>'activity', '')) || ' ' || btrim(coalesce(v_stop->>'place_name', ''));

    if v_text ~ '(\d[ -]?){10,}'
       or v_text ~* '(https?://|www\.|wa\.me|t\.me|\.(com|in|net|org|co|link|ly)\y)' then
      raise exception 'Please leave out phone numbers and links' using errcode = '22023';
    end if;

    v_id := nullif(v_stop->>'id', '')::uuid;

    if v_id is not null and exists (
      select 1 from public.companion_trip_stops s where s.id = v_id and s.trip_id = p_trip
    ) then
      update public.companion_trip_stops set
        position = v_pos,
        activity = btrim(v_stop->>'activity'),
        place_name = nullif(btrim(coalesce(v_stop->>'place_name', '')), ''),
        place_lat = (v_stop->>'place_lat')::double precision,
        place_lng = (v_stop->>'place_lng')::double precision,
        place_ref = nullif(v_stop->>'place_ref', ''),
        start_time = nullif(btrim(coalesce(v_stop->>'start_time', '')), '')
      where id = v_id;
    else
      insert into public.companion_trip_stops (
        trip_id, position, activity, place_name, place_lat, place_lng, place_ref, start_time
      ) values (
        p_trip, v_pos, btrim(v_stop->>'activity'),
        nullif(btrim(coalesce(v_stop->>'place_name', '')), ''),
        (v_stop->>'place_lat')::double precision,
        (v_stop->>'place_lng')::double precision,
        nullif(v_stop->>'place_ref', ''),
        nullif(btrim(coalesce(v_stop->>'start_time', '')), '')
      ) returning id into v_id;
    end if;

    v_keep := v_keep || v_id;

    if v_pos = 0 then
      v_first := btrim(v_stop->>'activity');
    end if;

    v_pos := v_pos + 1;
  end loop;

  delete from public.companion_trip_stops
  where trip_id = p_trip and not (id = any (v_keep));

  update public.companion_trips t set
    activity = case
      when v_first = any (array[
        'Roam the city',
    'Shopping',
    'Movie',
    'Food walk',
    'Cafe hopping',
    'Sports',
    'Event or concert',
    'Hangout spot',
    'Park or lake',
    'Gym',
    'Morning ride or trek',
    'Go-karting',
    'Amusement or water park',
    'Bowling or gaming',
    'Local sightseeing',
    'Temple visit',
    'Museum',
    'Photo walk',
    'Something else',
    'Breakfast',
    'Lunch',
    'Dinner',
    'Zoo',
    'Caves',
    'Waterfall',
    'Boating'
      ]) then v_first
      else 'Something else'
    end
  where t.id = p_trip;

  return v_count;
end;
$$;

-- ------------------------------------------------------------
-- Private plans: invites and the link
-- ------------------------------------------------------------

-- The organiser invites some of their connections. Answers how many
-- were newly invited.
create or replace function public.invite_to_plan(p_trip uuid, p_people uuid[])
returns integer
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_count integer;
begin
  if v_me is null or not exists (
    select 1 from public.companion_trips t where t.id = p_trip and t.creator_id = v_me
  ) then
    raise exception 'Only the organiser can invite people' using errcode = '42501';
  end if;

  insert into public.companion_trip_invites (trip_id, invitee_id, invited_by)
  select p_trip, person, v_me
  from unnest(coalesce(p_people, '{}')) as person
  where person <> v_me
    and exists (
      select 1 from public.connections c
      where c.status = 'accepted'
        and ((c.requester = v_me and c.addressee = person)
          or (c.requester = person and c.addressee = v_me))
    )
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = v_me and b.blocked_id = person)
         or (b.blocker_id = person and b.blocked_id = v_me)
    )
  on conflict do nothing;

  get diagnostics v_count = row_count;

  return v_count;
end;
$$;

-- Someone invited joins straight away - for the whole day, or some
-- stops. Answers the request's id.
create or replace function public.join_invited_plan(p_trip uuid, p_stops uuid[] default null)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_request uuid;
  v_total integer;
  v_filled integer;
begin
  if v_me is null or not exists (
    select 1 from public.companion_trip_invites i where i.trip_id = p_trip and i.invitee_id = v_me
  ) then
    raise exception 'Only someone invited can join this way' using errcode = '42501';
  end if;

  select spots_total, spots_filled into v_total, v_filled
  from public.companion_trips where id = p_trip
  for update;

  select r.id into v_request
  from public.companion_trip_requests r
  where r.trip_id = p_trip and r.requester_id = v_me and r.status in ('pending', 'accepted');

  if v_request is not null then
    if exists (select 1 from public.companion_trip_requests where id = v_request and status = 'accepted') then
      return v_request;
    end if;
  else
    if v_filled >= v_total then
      raise exception 'This plan is already full' using errcode = 'P0001';
    end if;

    insert into public.companion_trip_requests (trip_id, requester_id, stop_ids)
    values (p_trip, v_me, p_stops)
    returning id into v_request;
  end if;

  update public.companion_trip_requests
  set status = 'accepted', responded_at = now()
  where id = v_request;

  update public.companion_trips
  set spots_filled = spots_filled + 1,
      status = case when spots_filled + 1 >= spots_total then 'full' else status end
  where id = p_trip;

  return v_request;
end;
$$;

-- A private plan from its link: what anyone signed in sees before
-- asking to join. Null when the link is wrong or the plan is gone.
create or replace function public.plan_by_code(p_code text)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  select json_build_object(
    'id', t.id,
    'category', t.category,
    'city', t.city,
    'destination', t.destination,
    'trip_date', t.trip_date,
    'start_time', t.start_time,
    'activity', t.activity,
    'notes', t.notes,
    'spots_total', t.spots_total,
    'spots_filled', t.spots_filled,
    'status', t.status,
    'who_can_join', t.who_can_join,
    'visibility', t.visibility,
    'with_who', t.with_who,
    'creator_id', t.creator_id,
    'creator_name', nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), ''),
    'creator_avatar', p.profile_image_url,
    'creator_verified', coalesce(p.is_verified, false),
    'created_at', t.created_at,
    'stops', coalesce((
      select json_agg(json_build_object(
        'id', s.id, 'position', s.position, 'activity', s.activity,
        'place_name', s.place_name, 'place_lat', s.place_lat, 'place_lng', s.place_lng,
        'place_ref', s.place_ref, 'start_time', s.start_time
      ) order by s.position)
      from public.companion_trip_stops s where s.trip_id = t.id
    ), '[]'::json)
  )
  from public.companion_trips t
  left join public.profiles p on p.id = t.creator_id
  where (select auth.uid()) is not null
    and length(coalesce(p_code, '')) = 16
    and t.invite_code = p_code
    and t.status <> 'cancelled';
$$;

-- Asking to join a private plan from its link: an ordinary request the
-- organiser accepts, and only for the Verified (the usual checks run).
create or replace function public.request_plan_by_code(p_code text, p_stops uuid[] default null)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_trip uuid;
  v_request uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in to ask to join' using errcode = '42501';
  end if;

  select t.id into v_trip
  from public.companion_trips t
  where length(coalesce(p_code, '')) = 16 and t.invite_code = p_code and t.status <> 'cancelled';

  if v_trip is null then
    raise exception 'This link doesn''t work any more - ask the organiser for a new one.' using errcode = 'P0002';
  end if;

  perform set_config('batasari.plan_link', v_trip::text, true);

  insert into public.companion_trip_requests (trip_id, requester_id, stop_ids)
  values (v_trip, (select auth.uid()), p_stops)
  returning id into v_request;

  perform set_config('batasari.plan_link', '', true);

  return v_request;
end;
$$;

-- ------------------------------------------------------------
-- On the day: ticks
-- ------------------------------------------------------------

-- Ticks a stop as reached (on arriving, or by hand), or takes the tick
-- back. Only for the plan's organiser and the people who joined it. A
-- new tick tells the squad: "Ravi reached Nehru Zoological Park".
create or replace function public.set_stop_tick(p_stop uuid, p_on boolean, p_by_hand boolean default false)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_stop record;
  v_squad uuid;
  v_added integer;
begin
  select s.id, s.trip_id, s.activity, s.place_name, t.creator_id into v_stop
  from public.companion_trip_stops s
  join public.companion_trips t on t.id = s.trip_id
  where s.id = p_stop;

  if v_me is null or v_stop.id is null or not (
    v_stop.creator_id = v_me
    or exists (
      select 1 from public.companion_trip_requests r
      where r.trip_id = v_stop.trip_id and r.requester_id = v_me and r.status = 'accepted'
    )
  ) then
    raise exception 'Only people on this day out can tick its stops' using errcode = '42501';
  end if;

  if not p_on then
    delete from public.companion_trip_stop_ticks where stop_id = p_stop and user_id = v_me;
    return false;
  end if;

  insert into public.companion_trip_stop_ticks (stop_id, user_id, by_hand)
  values (p_stop, v_me, coalesce(p_by_hand, false))
  on conflict do nothing;

  get diagnostics v_added = row_count;

  if v_added > 0 then
    select g.id into v_squad from public.trip_groups g where g.companion_trip_id = v_stop.trip_id;

    if v_squad is not null then
      insert into public.trip_group_messages (group_id, user_id, kind, body)
      values (v_squad, v_me, 'system', 'reached ' || coalesce(v_stop.place_name, v_stop.activity));
    end if;
  end if;

  return true;
end;
$$;

-- A plan's stops with who has reached each: for its organiser and the
-- people who joined - my own tick, and the group's (first names and
-- photos, never where anyone is). Null for anyone else.
create or replace function public.day_plan_ticks(p_trip uuid)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  members as (
    select t.creator_id as user_id from public.companion_trips t where t.id = p_trip
    union
    select r.requester_id from public.companion_trip_requests r
    where r.trip_id = p_trip and r.status = 'accepted'
  )
  select case when (select id from me) in (select user_id from members) then
    coalesce((
      select json_agg(json_build_object(
        'stop_id', s.id,
        'mine', (select json_build_object('reached_at', k.reached_at, 'by_hand', k.by_hand)
                 from public.companion_trip_stop_ticks k
                 where k.stop_id = s.id and k.user_id = (select id from me)),
        'reached', coalesce((
          select json_agg(json_build_object(
            'user_id', k.user_id,
            'name', coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Traveller'),
            'avatar_url', p.profile_image_url,
            'reached_at', k.reached_at
          ) order by k.reached_at)
          from public.companion_trip_stop_ticks k
          left join public.profiles p on p.id = k.user_id
          where k.stop_id = s.id and k.user_id in (select user_id from members)
        ), '[]'::json)
      ) order by s.position)
      from public.companion_trip_stops s
      where s.trip_id = p_trip
    ), '[]'::json)
  end;
$$;

-- The day plans I'm in - mine, or joined - from p_from to p_to, for
-- Home's "Today" card: each with its stops and my ticks.
create or replace function public.my_day_plans(p_from date, p_to date)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  plans as (
    select t.* from public.companion_trips t, me
    where t.trip_date between p_from and least(p_to, p_from + 14)
      and t.status <> 'cancelled'
      and exists (select 1 from public.companion_trip_stops s where s.trip_id = t.id)
      and (t.creator_id = me.id or exists (
        select 1 from public.companion_trip_requests r
        where r.trip_id = t.id and r.requester_id = me.id and r.status = 'accepted'
      ))
  )
  select coalesce(json_agg(json_build_object(
    'id', p.id,
    'city', p.city,
    'destination', p.destination,
    'notes', p.notes,
    'trip_date', p.trip_date,
    'visibility', p.visibility,
    'with_who', p.with_who,
    'creator_id', p.creator_id,
    'mine', p.creator_id = (select id from me),
    'going', 1 + (select count(*) from public.companion_trip_requests r where r.trip_id = p.id and r.status = 'accepted'),
    'stops', (
      select json_agg(json_build_object(
        'id', s.id, 'position', s.position, 'activity', s.activity,
        'place_name', s.place_name, 'place_lat', s.place_lat, 'place_lng', s.place_lng,
        'place_ref', s.place_ref, 'start_time', s.start_time,
        'reached_at', (select k.reached_at from public.companion_trip_stop_ticks k
                       where k.stop_id = s.id and k.user_id = (select id from me)),
        'by_hand', (select k.by_hand from public.companion_trip_stop_ticks k
                    where k.stop_id = s.id and k.user_id = (select id from me))
      ) order by s.position)
      from public.companion_trip_stops s where s.trip_id = p.id
    )
  ) order by p.trip_date, p.created_at), '[]'::json)
  from plans p;
$$;

-- ------------------------------------------------------------
-- Lists that must leave private plans out
-- ------------------------------------------------------------

-- Signed-out visitors' list, as live - public plans only, with a day
-- plan's stops for its card.
create or replace function public.guest_open_trips(p_limit integer default 50)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce(json_agg(x order by x.trip_date), '[]'::json)
  from (
    select t.id, t.category, t.city, t.destination,
           t.trip_date, t.return_date, t.transport_cost, t.hotel_cost,
           t.spots_total, t.spots_filled, t.status, t.created_at,
           t.who_can_join, t.activity, t.start_time,
           nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), '') as creator_name,
           p.profile_image_url as creator_avatar,
           coalesce(p.is_verified, false) as creator_verified,
           (select json_agg(json_build_object('activity', s.activity, 'place_name', s.place_name,
                                              'start_time', s.start_time) order by s.position)
            from public.companion_trip_stops s where s.trip_id = t.id) as stops
    from public.companion_trips t
    left join public.profiles p on p.id = t.creator_id
    where t.status = 'open'
      and t.visibility = 'public'
      and t.trip_date >= public.today_in_india()
      and coalesce(t.who_can_join, 'anyone') = 'anyone'
    order by t.trip_date
    limit greatest(1, least(p_limit, 100))
  ) x;
$$;

-- Trending places, as live - public plans only.
create or replace function public.trending_places(p_limit integer default 8)
returns table (place text, trips bigint)
language sql
stable
security definer
set search_path to ''
as $$
  select initcap(lower(btrim(
           case when t.category in ('City Plans', 'Hidden Gems')
                  or nullif(btrim(t.destination), '') is null
                then t.city else t.destination end
         ))) as place,
         count(distinct t.creator_id) as trips
  from public.companion_trips t
  where t.status = 'open'
    and t.visibility = 'public'
    and t.trip_date >= public.today_in_india()
    and t.trip_date <= public.today_in_india() + 45
  group by 1
  having count(distinct t.creator_id) >= 3
  order by 2 desc, 1
  limit greatest(1, least(p_limit, 20));
$$;

-- The weekly fun line (v11b, live) counts public plans only.
create or replace function public.my_nudge()
returns json
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me uuid := (select auth.uid());
  local_now timestamp := now() at time zone 'Asia/Kolkata';
  today date := (now() at time zone 'Asia/Kolkata')::date;
  langs text;
  joined timestamptz;
  friday date;
  weekend_trips integer;
  top_place text;
  line public.nudge_lines%rowtype;
begin
  if me is null then
    return null;
  end if;

  -- Polite hours only: 10 am to 8 pm in India.
  if extract(hour from local_now) < 10 or extract(hour from local_now) >= 20 then
    return null;
  end if;

  -- At most one a week.
  if exists (
    select 1 from public.nudge_sent s
    where s.user_id = me and s.sent_at > now() - interval '7 days'
  ) then
    return null;
  end if;

  select lower(coalesce(p.languages, '')), p.created_at
    into langs, joined
  from public.profiles p
  where p.id = me;

  -- Not in someone's first two days.
  if joined is null or joined > now() - interval '2 days' then
    return null;
  end if;

  -- The coming weekend: Friday to Sunday (this week's, until Sunday).
  friday := today + ((5 - extract(isodow from today)::int + 7) % 7);
  if extract(isodow from today)::int in (6, 7) then
    friday := today - (extract(isodow from today)::int - 5);
  end if;

  select count(*) into weekend_trips
  from public.companion_trips t
  where t.trip_date between greatest(friday, today) and friday + 2
    and t.status = 'open'
    and t.visibility = 'public';

  select t.destination into top_place
  from public.companion_trips t
  where t.trip_date between today and today + 21
    and t.status = 'open'
    and t.visibility = 'public'
    and nullif(btrim(t.destination), '') is not null
  group by t.destination
  having count(*) >= 2
  order by count(*) desc, t.destination
  limit 1;

  select l.* into line
  from public.nudge_lines l
  where l.active
    and (l.lang = 'en'
         or (l.lang = 'te' and langs like '%telugu%')
         or (l.lang = 'hi' and langs like '%hindi%'))
    and (l.needs = 'none'
         or (l.needs = 'trips' and weekend_trips >= 2)
         or (l.needs = 'place' and top_place is not null))
    and not exists (
      select 1 from public.nudge_sent s
      where s.user_id = me and s.line_id = l.id
    )
  -- Their own language first (Lokesh, 2026-10-18): someone who chose
  -- Telugu or Hindi hears it every week, and English only once every line
  -- in their language has been used. Lines built on live trips come up
  -- more often.
  order by
    case when l.lang = 'en' then 1 else 0 end,
    case when l.needs = 'none' then random() else random() * 0.6 end
  limit 1;

  if not found then
    return null;
  end if;

  insert into public.nudge_sent (user_id, line_id) values (me, line.id);

  return json_build_object(
    'id', 'nudge-' || line.id,
    'kind', 'nudge',
    'title', replace(replace(line.title, '{n}', weekend_trips::text), '{place}', coalesce(top_place, '')),
    'body', replace(replace(line.body, '{n}', weekend_trips::text), '{place}', coalesce(top_place, '')),
    'place', case when line.needs = 'place' then top_place end,
    'at', now()
  );
end;
$$;

-- ------------------------------------------------------------
-- Notifications: "Asha invited you to a day out"
-- (my_updates as v12, live, with one more kind of event)
-- ------------------------------------------------------------

create or replace function public.my_updates(p_since timestamp with time zone)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  hidden as (
    select blocked_id as uid from public.user_blocks, me where blocker_id = me.id
    union
    select blocker_id from public.user_blocks, me where blocked_id = me.id
  ),
  new_requests as (
    select r.id, r.trip_id, r.requester_id, r.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'Someone') as who,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'Day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what,
           t.category
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on t.creator_id = me.id
    left join public.profiles p on p.id = r.requester_id
    where r.status = 'pending'
      and not r.muted
      and r.created_at > p_since
      and r.requester_id not in (select uid from hidden)
  ),
  answered as (
    select r.id, r.trip_id, r.status, r.responded_at,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'the day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on r.requester_id = me.id
    where r.responded_at is not null
      and r.responded_at > p_since
      and r.status in ('accepted', 'declined')
  ),
  messages as (
    select g.id as squad_id, g.name, g.kind,
           count(*) as n,
           max(m.created_at) as last_at,
           (array_agg(m.body order by m.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(btrim(p.full_name), ''), 'Someone') order by m.created_at desc))[1] as last_who
    from public.trip_group_messages m
    join public.trip_groups g on g.id = m.group_id
    join public.trip_group_members mem on mem.group_id = g.id
    join me on mem.user_id = me.id
    left join public.profiles p on p.id = m.user_id
    where m.created_at > p_since
      and m.user_id <> me.id
      and m.kind in ('text', 'photo')
      and m.user_id not in (select uid from hidden)
    group by g.id, g.name, g.kind
  ),
  verification as (
    select v.id, v.status, v.note, v.reviewed_at
    from public.verification_requests v
    join me on v.user_id = me.id
    where v.reviewed_at is not null
      and v.reviewed_at > p_since
      and v.status in ('approved', 'rejected')
  ),
  paused as (
    select p.verified_paused_at, p.verified_pause_reason
    from public.profiles p
    join me on p.id = me.id
    where p.verified_paused_at > p_since
      and not coalesce(p.is_verified, false)
  ),
  replies as (
    select t.id as ticket_id, t.subject,
           count(*) as n,
           max(m.created_at) as last_at
    from public.ticket_messages m
    join public.support_tickets t on t.id = m.ticket_id
    join me on t.user_id = me.id
    where m.from_staff
      and not m.internal
      and m.created_at > p_since
    group by t.id, t.subject
  ),
  connect_asks as (
    select c.id, c.requester, c.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.addressee = me.id
    left join public.profiles p on p.id = c.requester
    where c.status = 'pending'
      and c.created_at > p_since
      and c.requester not in (select uid from hidden)
  ),
  -- Plans someone invited me to (v13).
  plan_invites as (
    select i.trip_id, i.created_at,
           coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone') as who,
           t.trip_date
    from public.companion_trip_invites i
    join me on i.invitee_id = me.id
    join public.companion_trips t on t.id = i.trip_id
    left join public.profiles p on p.id = i.invited_by
    where i.created_at > p_since
      and i.invited_by not in (select uid from hidden)
  ),
  -- New comments on my posts, one line per post (v12).
  post_comments as (
    select c.post_id, count(*) as n,
           max(c.created_at) as last_at,
           (array_agg(c.body order by c.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone')
                      order by c.created_at desc))[1] as last_who
    from public.travel_post_comments c
    join public.travel_posts tp on tp.id = c.post_id
    join me on tp.author_id = me.id
    left join public.profiles p on p.id = c.user_id
    where c.created_at > p_since
      and c.user_id <> me.id
      and not c.hidden
      and c.user_id not in (select uid from hidden)
    group by c.post_id
  ),
  -- Replies to my comments on someone else's post (v12). On my own
  -- post, post_comments has already told me.
  comment_replies as (
    select c.post_id, count(*) as n,
           max(c.created_at) as last_at,
           (array_agg(c.body order by c.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone')
                      order by c.created_at desc))[1] as last_who
    from public.travel_post_comments c
    join public.travel_post_comments parent on parent.id = c.parent_id
    join me on parent.user_id = me.id
    join public.travel_posts tp on tp.id = c.post_id
    left join public.profiles p on p.id = c.user_id
    where c.created_at > p_since
      and c.user_id <> me.id
      and tp.author_id is distinct from me.id
      and not c.hidden
      and c.user_id not in (select uid from hidden)
    group by c.post_id
  ),
  connect_yes as (
    select c.id, c.addressee, c.responded_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.requester = me.id
    left join public.profiles p on p.id = c.addressee
    where c.status = 'accepted'
      and c.responded_at > p_since
      and c.addressee not in (select uid from hidden)
  )
  select json_build_object(
    'now', now(),
    'events', coalesce((
      select json_agg(e order by e->>'at')
      from (
        select json_build_object(
          'kind', 'request', 'id', 'req-' || id, 'trip_id', trip_id, 'at', created_at,
          'request_id', id, 'user_id', requester_id,
          'title', who || ' wants to join your ' ||
                   case when category = 'City Plans' then 'plan' else 'trip' end,
          'body', what || '. Open Batasari to accept or decline.'
        ) as e from new_requests
        union all
        select json_build_object(
          'kind', status, 'id', 'ans-' || id, 'trip_id', trip_id, 'at', responded_at,
          'request_id', id,
          'title', case when status = 'accepted' then 'You''re in!' else 'Request not accepted' end,
          'body', case when status = 'accepted'
                       then 'Your request to join ' || what || ' was accepted. Say hi in the squad chat.'
                       else 'Your request to join ' || what || ' wasn''t accepted this time.' end
        ) from answered
        union all
        select json_build_object(
          'kind', 'message', 'id', 'msg-' || squad_id || '-' || extract(epoch from last_at)::bigint,
          'squad_id', squad_id, 'squad_kind', kind, 'at', last_at,
          'title', case when kind = 'direct' then last_who
                        else coalesce(nullif(btrim(name), ''), 'Your squad') end,
          'body', case when n > 1 then n || ' new messages · ' else '' end ||
                  case when kind = 'direct' then '' else last_who || ': ' end ||
                  left(coalesce(last_body, ''), 120)
        ) from messages
        union all
        select json_build_object(
          'kind', 'verification', 'id', 'ver-' || id, 'at', reviewed_at,
          'title', case when status = 'approved' then 'You''re verified'
                        else 'Verification photo not approved' end,
          'body', case when status = 'approved'
                       then 'The Verified tick now shows next to your name.'
                       else coalesce(nullif(rtrim(btrim(note), '.'), '') || '. ', '') ||
                            'Open Profile to try again.' end
        ) from verification
        union all
        select json_build_object(
          'kind', 'verification',
          'id', 'pause-' || extract(epoch from verified_paused_at)::bigint,
          'at', verified_paused_at,
          'title', 'Your Verified tick is paused',
          'body', coalesce(nullif(rtrim(btrim(verified_pause_reason), '.'), '') || '. ', '') ||
                  'Take a new face check in Profile to get it back.'
        ) from paused
        union all
        select json_build_object(
          'kind', 'support', 'id', 'sup-' || ticket_id || '-' || extract(epoch from last_at)::bigint,
          'ticket_id', ticket_id, 'at', last_at,
          'title', 'Support replied',
          'body', 'About "' || left(coalesce(subject, 'your ticket'), 60) || '". '
                  || 'Open Help & Support -> My Support Tickets to read it.'
        ) from replies
        union all
        select json_build_object(
          'kind', 'connect', 'id', 'con-' || id, 'at', created_at,
          'connection_id', id, 'user_id', requester,
          'title', who || ' wants to connect',
          'body', 'Open Connect to accept or decline.'
        ) from connect_asks
        union all
        select json_build_object(
          'kind', 'connected', 'id', 'cok-' || id, 'at', responded_at,
          'connection_id', id, 'user_id', addressee,
          'title', 'You''re connected with ' || who,
          'body', who || ' accepted your request. See them in Connect -> My connections.'
        ) from connect_yes
        union all
        select json_build_object(
          'kind', 'comment', 'id', 'cmt-' || post_id || '-' || extract(epoch from last_at)::bigint,
          'post_id', post_id, 'at', last_at,
          'title', case when n > 1 then n || ' new comments on your post'
                        else last_who || ' commented on your post' end,
          'body', case when n > 1 then last_who || ': ' else '' end || left(coalesce(last_body, ''), 120)
        ) from post_comments
        union all
        select json_build_object(
          'kind', 'comment', 'id', 'rep-' || post_id || '-' || extract(epoch from last_at)::bigint,
          'post_id', post_id, 'at', last_at,
          'title', last_who || ' replied to your comment',
          'body', left(coalesce(last_body, ''), 120)
        ) from comment_replies
        union all
        select json_build_object(
          'kind', 'plan_invite', 'id', 'inv-' || trip_id, 'trip_id', trip_id, 'at', created_at,
          'title', who || ' invited you to a day out',
          'body', 'On ' || to_char(trip_date, 'FMDay DD Mon') || '. Open Batasari to see the plan and join.'
        ) from plan_invites
      ) x
    ), '[]'::json)
  );
$$;

revoke all on function public.day_plan_code() from public, anon, authenticated;
revoke all on function public.is_invited_to_trip(uuid) from public, anon;
revoke all on function public.save_day_plan_stops(uuid, jsonb) from public, anon;
revoke all on function public.invite_to_plan(uuid, uuid[]) from public, anon;
revoke all on function public.join_invited_plan(uuid, uuid[]) from public, anon;
revoke all on function public.plan_by_code(text) from public, anon;
revoke all on function public.request_plan_by_code(text, uuid[]) from public, anon;
revoke all on function public.set_stop_tick(uuid, boolean, boolean) from public, anon;
revoke all on function public.day_plan_ticks(uuid) from public, anon;
revoke all on function public.my_day_plans(date, date) from public, anon;

grant execute on function public.is_invited_to_trip(uuid) to authenticated;
grant execute on function public.save_day_plan_stops(uuid, jsonb) to authenticated;
grant execute on function public.invite_to_plan(uuid, uuid[]) to authenticated;
grant execute on function public.join_invited_plan(uuid, uuid[]) to authenticated;
grant execute on function public.plan_by_code(text) to authenticated;
grant execute on function public.request_plan_by_code(text, uuid[]) to authenticated;
grant execute on function public.set_stop_tick(uuid, boolean, boolean) to authenticated;
grant execute on function public.day_plan_ticks(uuid) to authenticated;
grant execute on function public.my_day_plans(date, date) to authenticated;
grant execute on function public.guest_open_trips(integer) to anon, authenticated;
grant execute on function public.trending_places(integer) to anon, authenticated;
grant execute on function public.my_nudge() to authenticated;
grant execute on function public.my_updates(timestamp with time zone) to authenticated;
