-- Trip costs that split as people join (Lokesh's notes, 3 Dec 2026).
-- Safe to run more than once.
-- Run in Supabase: SQL Editor -> New query -> paste all -> Run.
--
-- Plan a trip posts what each person pays for themselves (their ticket,
-- food, entry), one room for the stay (two to a room) and one car's fuel
-- and tolls (four to a car). The app works out each person's figure
-- from how many are going, the same way Plan a trip does, so a trip
-- planned for four shows the same figure once four have joined.
--
-- It used to post a train ticket times the group as a shared cost,
-- divided by whoever had joined: a new trip for four showed four
-- tickets "each".
--
-- transport_cost and hotel_cost keep their meaning - what the organiser
-- books for the group, split between everyone who goes. All three new
-- columns are 0 on trips posted without a plan, and app versions from
-- before this ignore them.

alter table public.companion_trips
  add column if not exists cost_each numeric not null default 0,
  add column if not exists room_cost numeric not null default 0,
  add column if not exists car_cost numeric not null default 0;

alter table public.companion_trips
  drop constraint if exists companion_trips_cost_split_check;

alter table public.companion_trips
  add constraint companion_trips_cost_split_check check (
    cost_each between 0 and 10000000
    and room_cost between 0 and 10000000
    and car_cost between 0 and 10000000
  );

comment on column public.companion_trips.cost_each is
  'From Plan a trip: what each person pays for themselves (ticket, food, entry). Not shared.';
comment on column public.companion_trips.room_cost is
  'From Plan a trip: one room for the whole stay, two to a room, shared by everyone going.';
comment on column public.companion_trips.car_cost is
  'From Plan a trip: one car''s fuel and tolls there and back, four to a car, shared.';

-- Guests (not signed in) see the same figures. As it is live on
-- 3 Dec 2026, with the three columns added.
create or replace function public.guest_open_trips(p_limit integer default 50)
 returns json
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(json_agg(x order by x.trip_date), '[]'::json)
  from (
    select t.id, t.category, t.city, t.destination,
           t.trip_date, t.return_date, t.transport_cost, t.hotel_cost,
           t.cost_each, t.room_cost, t.car_cost,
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
$function$;

revoke all on function public.guest_open_trips(integer) from public;
grant execute on function public.guest_open_trips(integer) to anon, authenticated, service_role;
