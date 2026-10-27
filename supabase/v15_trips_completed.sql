-- ============================================================
-- v15: TRIPS COMPLETED ONLY WHEN YOU WERE THERE (Lokesh, 27 Oct 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- "Trips completed" on the profile counted every trip someone posted or
-- asked to join once its date had passed. Nobody had to go, so posting a
-- trip every day raised it. Now a trip counts only when the traveller was
-- there (Lokesh's choices, 27 Oct 2026):
--
--   * Automatic: on the trip's days, with Batasari open, the phone checks
--     whether it is at the destination and, if it is, says "reached" here.
--     Only that, and when - never where the phone is.
--   * Trips with or without companions count.
--   * Day outs and hangouts in your own city never count.
--   * Everyone starts from zero: older trips have no arrival.
--
-- The phone also checks that the destination is at least 40 km from where
-- the trip starts (lib/services/trip_arrivals.dart). This file checks who
-- is on the trip, its days and its kind.

create table if not exists public.trip_arrivals (
  trip_id uuid not null references public.companion_trips (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  reached_at timestamptz not null default now(),
  primary key (trip_id, user_id)
);

create index if not exists trip_arrivals_user_idx on public.trip_arrivals (user_id);

-- Only through the two functions below.
alter table public.trip_arrivals enable row level security;
revoke all on public.trip_arrivals from anon, authenticated;

-- The phone is at the trip's destination: remember that this traveller
-- reached it. False when it can't count - not on the trip, not one of its
-- days, or a day out in the city.
create or replace function public.mark_trip_reached(p_trip uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_trip record;
  v_today date := public.today_in_india();
begin
  select t.id, t.creator_id, t.category, t.destination, t.trip_date,
         coalesce(t.return_date, t.trip_date) as last_day
  into v_trip
  from public.companion_trips t
  where t.id = p_trip;

  if v_me is null or v_trip.id is null
     -- A day out or a hangout in the city, not a trip somewhere.
     or v_trip.category in ('City Plans', 'Hidden Gems')
     or coalesce(btrim(v_trip.destination), '') = ''
     -- Only on the trip's own days.
     or v_today < v_trip.trip_date
     or v_today > v_trip.last_day
     -- Only someone on the trip: who posted it, or someone accepted.
     or not (
       v_trip.creator_id = v_me
       or exists (
         select 1 from public.companion_trip_requests r
         where r.trip_id = p_trip and r.requester_id = v_me and r.status = 'accepted'
       )
     )
  then
    return false;
  end if;

  insert into public.trip_arrivals (trip_id, user_id)
  values (p_trip, v_me)
  on conflict do nothing;

  return true;
end;
$$;

-- The profile's "Trips completed": trips you reached whose last day is over.
create or replace function public.my_trips_completed()
returns integer
language sql
stable
security definer
set search_path to ''
as $$
  select count(*)::integer
  from public.trip_arrivals a
  join public.companion_trips t on t.id = a.trip_id
  where a.user_id = (select auth.uid())
    and coalesce(t.return_date, t.trip_date) < public.today_in_india();
$$;

revoke all on function public.mark_trip_reached(uuid) from public, anon;
revoke all on function public.my_trips_completed() from public, anon;
grant execute on function public.mark_trip_reached(uuid) to authenticated;
grant execute on function public.my_trips_completed() to authenticated;
