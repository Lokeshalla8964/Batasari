-- ============================================================
-- FASTER TRIP LISTS, TRIPS GONE THE DAY AFTER THEIR DATE,
-- FREE MESSAGES BETWEEN CONNECTED TRAVELLERS, HONEST TRENDING
-- ============================================================
--
-- 1. public_profiles(ids): the name, photo and Verified tick of many
--    travellers in one call. Trip lists used to ask for one traveller
--    at a time, one after another - 30 trips meant 30 calls before the
--    list could show. (Signed-in only, like public_profile.)
--
-- 2. Lokesh, 8 Oct 2026: a trip whose date has passed disappears the
--    next day. "Today" is India's date. Lists no longer show it to
--    anyone who isn't part of it - for every app version at once, so
--    this is done by the row rules, not only in the app. The people in
--    it still see it (the organiser, anyone who asked to join, members
--    of its squad) - the after-trip "would you travel with them
--    again?" needs it - and staff see everything.
--
-- 3. guest_open_trips (signed-out browsing) follows the same rule.
--
-- 4. Asking to join a trip whose date has passed is refused (hint
--    trip_past) - from any app version.
--
-- 5. Private messages (Lokesh, 9 Oct 2026, for the testing period):
--    free for everyone, and only between connected travellers. You can
--    start a one-to-one chat with someone once one of you has accepted
--    the other's connect request - nobody gets a private chat from
--    someone they didn't accept. Premium no longer decides it. A chat
--    that already exists still opens for both, as before; blocking
--    still ends everything.
--
-- 6. Trending (Lokesh, 9 Oct 2026): a place is trending when at least
--    3 different travellers have open trips there in the next 45 days -
--    one person's copies count once (one tester's 5 copies of a trip
--    made Secunderabad "5"). The app shows a "Trending" tag on the
--    place's trips and page instead of a list; older app versions,
--    finding nothing trending, show "Popular in India" instead.
--
-- Run once in the Supabase SQL Editor. Safe to run again.
-- ============================================================

create or replace function public.public_profiles(p_ids uuid[])
returns table (id uuid, full_name text, profile_image_url text, is_verified boolean)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.full_name, p.profile_image_url, coalesce(p.is_verified, false)
  from public.profiles p
  where p.id = any(coalesce(p_ids, '{}'::uuid[]))
  limit 200;
$$;

revoke execute on function public.public_profiles(uuid[]) from public, anon;
grant execute on function public.public_profiles(uuid[]) to authenticated;

-- Today in India - the day trips are dated in.
create or replace function public.today_in_india()
returns date
language sql stable set search_path = ''
as $$
  select (now() at time zone 'Asia/Kolkata')::date;
$$;

grant execute on function public.today_in_india() to anon, authenticated;

-- Whether the signed-in traveller is part of a trip: its organiser,
-- someone who asked to join it, or a member of its squad. Security
-- definer so the row rule below can ask without the requests' and
-- squads' own row rules asking about trips in turn.
create or replace function public.is_part_of_trip(p_trip uuid, p_creator uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select (select auth.uid()) is not null and (
    p_creator = (select auth.uid())
    or exists (
      select 1 from public.companion_trip_requests r
      where r.trip_id = p_trip and r.requester_id = (select auth.uid())
    )
    or exists (
      select 1
      from public.trip_groups g
      join public.trip_group_members m on m.group_id = g.id
      where g.companion_trip_id = p_trip and m.user_id = (select auth.uid())
    )
    or public.is_staff()
  );
$$;

revoke execute on function public.is_part_of_trip(uuid, uuid) from public, anon;
grant execute on function public.is_part_of_trip(uuid, uuid) to authenticated;

drop policy if exists companion_trips_select on public.companion_trips;
create policy companion_trips_select on public.companion_trips
  for select
  to authenticated
  using (
    trip_date >= (select public.today_in_india())
    or public.is_part_of_trip(id, creator_id)
  );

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
           t.spots_total, t.spots_filled, t.status, t.created_at,
           t.who_can_join, t.activity, t.start_time,
           nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), '') as creator_name,
           p.profile_image_url as creator_avatar,
           coalesce(p.is_verified, false) as creator_verified
    from public.companion_trips t
    left join public.profiles p on p.id = t.creator_id
    where t.status = 'open'
      and t.trip_date >= public.today_in_india()
    order by t.trip_date
    limit greatest(1, least(p_limit, 100))
  ) x;
$function$;

create or replace function public.guard_trip_request()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  me_verified boolean;
  me_gender text;
  rule text;
  leaves date;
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

  select t.who_can_join, t.trip_date into rule, leaves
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

  return new;
end;
$function$;

create or replace function public.open_direct_squad(p_other uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  me uuid := (select auth.uid());
  existing uuid;
  created uuid;
begin
  if me is null then
    raise exception 'Sign in to send a message.' using errcode = 'insufficient_privilege';
  end if;

  if p_other is null or p_other = me then
    raise exception 'Choose someone else to message.' using errcode = 'check_violation';
  end if;

  if not exists (select 1 from auth.users u where u.id = p_other) then
    raise exception 'That traveller does not exist.' using errcode = 'no_data_found';
  end if;

  if public.is_blocked_between(me, p_other) then
    raise exception 'You can''t message this person.' using errcode = 'check_violation';
  end if;

  select g.id into existing
  from public.trip_groups g
  where g.kind = 'direct'
    and exists (select 1 from public.trip_group_members a where a.group_id = g.id and a.user_id = me)
    and exists (select 1 from public.trip_group_members b where b.group_id = g.id and b.user_id = p_other)
  limit 1;

  -- A chat that already exists opens for either person.
  if existing is not null then
    return existing;
  end if;

  -- Starting a new one: only with someone you're connected with, so
  -- nobody gets a private chat from someone they didn't accept.
  if not exists (
    select 1
    from public.connections c
    where c.status = 'accepted'
      and ((c.requester = me and c.addressee = p_other)
        or (c.requester = p_other and c.addressee = me))
  ) then
    raise exception 'Connect first: once they accept, you can message each other.'
      using errcode = 'insufficient_privilege', hint = 'connect_first';
  end if;

  insert into public.trip_groups (name, kind, is_public, join_method, max_members, owner_id)
  values ('Direct message', 'direct', false, 'request', 2, me)
  returning id into created;

  insert into public.trip_group_members (group_id, user_id, role)
  values (created, p_other, 'member')
  on conflict (group_id, user_id) do nothing;

  return created;
end;
$function$;

create or replace function public.trending_places(p_limit integer default 8)
 returns table(place text, trips bigint)
 language sql
 stable security definer
 set search_path to ''
as $function$
  select initcap(lower(btrim(
           case when t.category in ('City Plans', 'Hidden Gems')
                  or nullif(btrim(t.destination), '') is null
                then t.city else t.destination end
         ))) as place,
         count(distinct t.creator_id) as trips
  from public.companion_trips t
  where t.status = 'open'
    and t.trip_date >= public.today_in_india()
    and t.trip_date <= public.today_in_india() + 45
  group by 1
  having count(distinct t.creator_id) >= 3
  order by 2 desc, 1
  limit greatest(1, least(p_limit, 20));
$function$;
