-- ============================================================
-- v6: FIXES FROM THE 2026-10-06 SECURITY CHECK
-- ============================================================
--
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- 1. The phone numbers two travel companions get after a request is
--    accepted are now only numbers proven by an SMS code - the phone
--    someone signs in with. Before, it was whatever had been typed
--    into the profile, so anyone could hand out someone else's number.
--    Someone without one sees "Use Message to talk in the app".
--
-- 2. A date of birth can't be changed once it is saved. Before, anyone
--    could change it later and undo the 18+ rule. Staff, the SQL
--    Editor and the backend can still correct one.
--
-- 3. Someone you have blocked, or who has blocked you, can no longer
--    read your About card.
--
-- Checked afterwards with a two-account test run inside a rolled-back
-- transaction (User A trying to read, edit or delete User B's things).
-- ============================================================


-- 1. Only SMS-verified numbers are swapped -------------------------

create or replace function public.get_accepted_companion_contact(p_request_id uuid)
returns table (poster_phone text, companion_phone text)
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_trip_id uuid;
  v_creator_id uuid;
  v_requester_id uuid;
begin
  select r.trip_id, r.requester_id
    into v_trip_id, v_requester_id
    from public.companion_trip_requests r
   where r.id = p_request_id
     and r.status = 'accepted';

  if v_trip_id is null then
    raise exception 'No accepted request found for that id';
  end if;

  select t.creator_id into v_creator_id
    from public.companion_trips t
   where t.id = v_trip_id;

  if (select auth.uid()) is null
     or (select auth.uid()) not in (v_creator_id, v_requester_id) then
    raise exception 'Not authorised to view this contact exchange';
  end if;

  -- auth.users keeps the number without its "+".
  return query
  select
    (select case when u.phone like '+%' then u.phone else '+' || u.phone end
       from auth.users u
      where u.id = v_creator_id
        and u.phone_confirmed_at is not null
        and coalesce(u.phone, '') <> ''),
    (select case when u.phone like '+%' then u.phone else '+' || u.phone end
       from auth.users u
      where u.id = v_requester_id
        and u.phone_confirmed_at is not null
        and coalesce(u.phone, '') <> '');
end;
$$;


-- 2. Date of birth is fixed once saved ------------------------------

create or replace function public.profiles_guard_dob()
returns trigger
language plpgsql
set search_path to ''
as $$
begin
  -- Only signed-in app users are held to it: the SQL Editor and the
  -- backend (no auth.uid()) and staff can correct a wrong date.
  if old.date_of_birth is not null
     and new.date_of_birth is distinct from old.date_of_birth
     and (select auth.uid()) is not null
     and not public.is_staff() then
    raise exception 'Your date of birth can''t be changed once saved. Ask support if it''s wrong.';
  end if;

  return new;
end;
$$;

drop trigger if exists profiles_guard_dob on public.profiles;

create trigger profiles_guard_dob
  before update of date_of_birth on public.profiles
  for each row execute function public.profiles_guard_dob();


-- 3. Blocked people can't read your About card ---------------------

create or replace function public.public_about(p_user uuid)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  select json_build_object(
    'bio', nullif(btrim(p.bio), ''),
    'occupation', nullif(btrim(p.occupation), ''),
    'age', case when p.date_of_birth is null then null
                else extract(year from age(p.date_of_birth))::int end,
    'home_city', nullif(btrim(p.home_city), ''),
    'languages', nullif(btrim(p.languages), ''),
    'travel_interests', nullif(btrim(p.travel_interests), ''),
    'travel_budget', p.travel_budget,
    'travel_pace', p.travel_pace,
    'would_travel_again', (
      select count(distinct f.from_user)::int
        from public.trip_feedback f
       where f.to_user = p.id
         and f.would_again
    )
  )
  from public.profiles p
  where p.id = p_user
    and not public.is_blocked_between((select auth.uid()), p.id);
$$;
