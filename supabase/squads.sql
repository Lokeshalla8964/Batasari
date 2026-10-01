-- ============================================================
-- SQUADS: CHAT, EXPENSES, AND TRIPS THAT BECOME GROUPS
-- ============================================================
--
-- A trip group ("squad") used to be a row in an in-memory list: close
-- the app and it was gone, and two phones in the "same" group shared
-- nothing. trip_groups and trip_group_members made membership real
-- (see groups.sql). This makes a squad something you can use:
--
--   - messages, so the squad can actually talk
--   - expenses, so the squad can split the cost and settle up
--   - an accepted companion-trip request lands both people in one
--     squad automatically, so "find someone to travel with" ends in a
--     conversation instead of a dead end
--
-- Two fixes ride along, because both break posting a trip today:
--
--   - companion_trips.who_can_join: the app has sent it on every
--     insert since the Connect filter shipped, but the column was never
--     added (companion_who_can_join.sql was written, not applied).
--     Every "post a trip" has been failing.
--   - "Bike Rides" was never an allowed category, so every ride posted
--     from the Bikers tab failed the same way.

-- ============================================================
-- FIXES TO companion_trips
-- ============================================================

alter table public.companion_trips
  add column if not exists who_can_join text not null default 'anyone';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'companion_trips_who_can_join_check'
  ) then
    alter table public.companion_trips
      add constraint companion_trips_who_can_join_check
      check (who_can_join in ('anyone', 'women_only', 'men_only'));
  end if;
end $$;

create index if not exists companion_trips_who_can_join_idx
  on public.companion_trips (who_can_join, status)
  where status = 'open';

alter table public.companion_trips
  drop constraint if exists companion_trips_category_check;

alter table public.companion_trips
  add constraint companion_trips_category_check
  check (category in (
    'Weekend Trips', 'Budget Trips', 'Spiritual Trips', 'Hidden Gems',
    'Bike Rides'
  ));

-- "This weekend": open trips by date is the query the home screen
-- runs on every open.
create index if not exists companion_trips_upcoming_idx
  on public.companion_trips (trip_date)
  where status = 'open';

-- ============================================================
-- trip_groups: KNOW WHICH TRIP A SQUAD IS FOR
-- ============================================================

alter table public.trip_groups
  add column if not exists companion_trip_id uuid unique
    references public.companion_trips (id) on delete set null,
  add column if not exists from_city  text,
  add column if not exists start_date date,
  add column if not exists end_date   date;

-- ============================================================
-- profiles: WHERE TO SEND A SETTLE-UP
-- ============================================================
--
-- A UPI id, so "you owe Ravi Rs 340" can be one tap into GPay or
-- PhonePe. The money goes person to person through UPI; Batasari never
-- holds it, so there is no gateway, no fee and nothing to license.

alter table public.profiles
  add column if not exists upi_id text;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'profiles_upi_id_check'
  ) then
    alter table public.profiles
      add constraint profiles_upi_id_check
      check (upi_id is null or upi_id ~ '^[A-Za-z0-9._-]{2,256}@[A-Za-z]{2,64}$');
  end if;
end $$;

-- ============================================================
-- HELPERS
-- ============================================================

-- Whether a given user (not the caller) is in a squad. Needed to check
-- that an expense's payer is actually a member.
create or replace function public.is_user_in_group(p_group_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
    select 1 from public.trip_group_members m
    where m.group_id = p_group_id and m.user_id = p_user_id
  );
$$;

-- Squad members with the few profile fields a squad needs to see.
--
-- profiles is readable only by its owner, and that is right - a
-- stranger should not be able to read anyone's phone or birthday. But
-- people travelling together need each other's names, and the UPI id
-- to settle up. This returns exactly that, and only to members.
create or replace function public.squad_members(p_group_id uuid)
returns table (
  user_id uuid,
  full_name text,
  profile_image_url text,
  upi_id text,
  role text,
  joined_at timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select m.user_id, p.full_name, p.profile_image_url, p.upi_id,
         m.role, m.joined_at
  from public.trip_group_members m
  left join public.profiles p on p.id = m.user_id
  where m.group_id = p_group_id
    and public.is_group_member(p_group_id)
  order by m.joined_at;
$$;

-- ============================================================
-- MESSAGES
-- ============================================================

create table if not exists public.trip_group_messages (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.trip_groups (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,

  -- text: a message. location: a shared position, lat/lng in meta.
  -- system: "joined the trip" and the like, written by triggers only.
  kind text not null default 'text'
    check (kind in ('text', 'location', 'system')),

  body text not null check (length(body) between 1 and 2000),
  meta jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists trip_group_messages_group_idx
  on public.trip_group_messages (group_id, created_at desc);

alter table public.trip_group_messages enable row level security;

drop policy if exists trip_group_messages_select on public.trip_group_messages;
create policy trip_group_messages_select on public.trip_group_messages
  for select to authenticated
  using (public.is_group_member(group_id));

-- As yourself, into a squad you are in, and never as 'system' - those
-- come from triggers, so a member cannot forge "X left the trip".
drop policy if exists trip_group_messages_insert on public.trip_group_messages;
create policy trip_group_messages_insert on public.trip_group_messages
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and kind in ('text', 'location')
    and public.is_group_member(group_id)
  );

drop policy if exists trip_group_messages_delete on public.trip_group_messages;
create policy trip_group_messages_delete on public.trip_group_messages
  for delete to authenticated
  using (user_id = (select auth.uid()) and kind <> 'system');

-- ============================================================
-- EXPENSES
-- ============================================================
--
-- Split equally across the squad's members when balances are worked
-- out. Equal split is what almost every group trip does, and anything
-- cleverer is a question the squad can settle in chat.

create table if not exists public.trip_group_expenses (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.trip_groups (id) on delete cascade,
  paid_by uuid not null references auth.users (id) on delete cascade,
  amount numeric(10, 2) not null check (amount > 0 and amount <= 1000000),
  description text not null check (length(btrim(description)) between 1 and 120),
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists trip_group_expenses_group_idx
  on public.trip_group_expenses (group_id, created_at desc);

alter table public.trip_group_expenses enable row level security;

drop policy if exists trip_group_expenses_select on public.trip_group_expenses;
create policy trip_group_expenses_select on public.trip_group_expenses
  for select to authenticated
  using (public.is_group_member(group_id));

-- Anyone in the squad can record what someone in the squad paid.
drop policy if exists trip_group_expenses_insert on public.trip_group_expenses;
create policy trip_group_expenses_insert on public.trip_group_expenses
  for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and public.is_group_member(group_id)
    and public.is_user_in_group(group_id, paid_by)
  );

drop policy if exists trip_group_expenses_delete on public.trip_group_expenses;
create policy trip_group_expenses_delete on public.trip_group_expenses
  for delete to authenticated
  using (created_by = (select auth.uid()));

-- ============================================================
-- AN ACCEPTED REQUEST BECOMES A SQUAD
-- ============================================================
--
-- The moment a trip's creator accepts someone, both of them should be
-- somewhere they can talk. Done in the database so it cannot be
-- skipped by an older app version, and so it happens exactly once per
-- trip however many requests are accepted.
--
-- The membership insert is guarded: accepting a request is the thing
-- the creator asked for, and a full squad must not undo it.

create or replace function public.squad_from_accepted_request()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  trip  public.companion_trips%rowtype;
  squad uuid;
begin
  if new.status <> 'accepted' or old.status = 'accepted' then
    return new;
  end if;

  select * into trip from public.companion_trips where id = new.trip_id;

  if not found then
    return new;
  end if;

  select g.id into squad
  from public.trip_groups g
  where g.companion_trip_id = trip.id;

  if squad is null then
    insert into public.trip_groups (
      name, destination, from_city, start_date, end_date,
      is_public, join_method, max_members, owner_id, companion_trip_id
    )
    values (
      left(coalesce(nullif(btrim(trip.city), ''), 'Trip') || ' → ' || trip.destination, 60),
      trip.destination,
      trip.city,
      trip.trip_date,
      trip.return_date,
      false,
      'request',
      least(500, greatest(10, coalesce(trip.spots_total, 1) + 1)),
      trip.creator_id,
      trip.id
    )
    returning id into squad;
  end if;

  begin
    insert into public.trip_group_members (group_id, user_id, role)
    values (squad, new.requester_id, 'member')
    on conflict (group_id, user_id) do nothing;

    insert into public.trip_group_messages (group_id, user_id, kind, body)
    values (squad, new.requester_id, 'system', 'joined the trip');
  exception when others then
    raise warning 'squad membership for request % not added: %', new.id, sqlerrm;
  end;

  return new;
end;
$$;

drop trigger if exists companion_request_accepted_squad on public.companion_trip_requests;
create trigger companion_request_accepted_squad
  after update of status on public.companion_trip_requests
  for each row
  execute function public.squad_from_accepted_request();

-- ============================================================
-- LIVE CHAT
-- ============================================================

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'trip_group_messages'
  ) then
    alter publication supabase_realtime add table public.trip_group_messages;
  end if;
end $$;

-- ============================================================
-- GRANTS
-- ============================================================
--
-- Tables created through the management API arrive with no grants;
-- without these even the service role is refused. RLS still decides
-- what each signed-in user sees.

grant select, insert, update, delete on public.trip_group_messages to service_role;
grant select, insert, update, delete on public.trip_group_expenses to service_role;
grant select, insert, delete on public.trip_group_messages to authenticated;
grant select, insert, delete on public.trip_group_expenses to authenticated;

grant execute on function public.is_user_in_group(uuid, uuid) to authenticated;
grant execute on function public.squad_members(uuid) to authenticated;

-- ============================================================
-- APPLIED AFTER: OWNER VISIBILITY
-- ============================================================
--
-- Creating a private squad failed: INSERT ... RETURNING checks the new
-- row against the SELECT policy before the AFTER INSERT trigger adds
-- the owner as a member, so the owner could not see their own squad
-- and the insert was refused. Found by an end-to-end RLS test; public
-- squads had only worked because anyone can see those.

drop policy if exists trip_groups_select on public.trip_groups;
create policy trip_groups_select on public.trip_groups
  for select to authenticated
  using (
    is_public
    or owner_id = (select auth.uid())
    or public.is_group_member(id)
    or public.is_staff()
  );

-- ============================================================
-- APPLIED AFTER: DIRECT MESSAGES AS TWO-PERSON SQUADS
-- ============================================================
--
-- One chat system, not two. See the migration
-- direct_messages_as_two_person_squads for open_direct_squad(), which
-- is idempotent: a second "Message" tap reopens the same thread.

alter table public.trip_groups
  add column if not exists kind text not null default 'squad';
