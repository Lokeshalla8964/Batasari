-- ============================================================
-- TRIP GROUPS AND THEIR MEMBERS
-- ============================================================
--
-- A group is the thing the rest of the trip features hang off: the
-- shared booking list, the budget split, "who books what". None of
-- those can be built while a group is what it is today.
--
-- What it is today is group_data.dart:
--
--     List<GroupModel> groups = [];
--
-- an in-memory list, appended to by create_group_screen, with members
-- stored as the string '1 Member'. Close the app and the group is
-- gone. Two phones that both "joined" the same group share nothing -
-- there is no same group, only two lists that happen to hold similar
-- text. Anything that says "only group members can see this ticket"
-- is a promise that data structure cannot keep.
--
-- So membership has to be a table before it can be a permission.
--
-- WHY MEMBERSHIP IS ITS OWN TABLE
-- -------------------------------
-- The obvious shortcut is a member_ids array column on the group.
-- It is one row, and it reads well. It also makes every question the
-- app actually asks awkward: which groups am I in, when did she join,
-- who owns this - and it gives RLS nothing to join against. A row per
-- membership costs nothing, and every policy below is a lookup in it.
--
-- WHY trip_groups AND NOT groups
-- ------------------------------
-- GROUPS is a SQL keyword (window frames). Postgres allows it as a
-- table name, but every hand-written query then reads ambiguously,
-- and this schema is read more often than it is written.

-- ============================================================
-- INVITE CODES
-- ============================================================

-- The code a member reads out, or pastes into invite_member_screen.
--
-- Same alphabet as generate_booking_reference and for the same
-- reason: no I, O, 0 or 1, because these get typed by hand off a
-- screenshot. Six characters is ~1e9 combinations; a private group's
-- code is the only thing standing in front of it, so the unique
-- constraint retries on collision rather than hoping.
create or replace function public.generate_group_invite_code()
returns text
language plpgsql
volatile
as $$
declare
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  candidate text;
  i integer;
begin
  loop
    candidate := '';

    for i in 1..6 loop
      candidate := candidate ||
        substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;

    exit when not exists (
      select 1 from public.trip_groups g where g.invite_code = candidate
    );
  end loop;

  return candidate;
end;
$$;

-- ============================================================
-- GROUPS
-- ============================================================

create table if not exists public.trip_groups (
  id uuid primary key default gen_random_uuid(),

  name        text not null check (length(btrim(name)) between 1 and 60),
  destination text,
  description text,

  -- Public: listed and discoverable. Private: reachable only with the
  -- invite code, and invisible to everyone else.
  is_public boolean not null default true,

  -- 'Anyone Can Join' and 'Admin Approval Required' in
  -- create_group_screen. See the insert policy on members for what
  -- 'request' currently means in practice.
  join_method text not null default 'request'
    check (join_method in ('open', 'request')),

  -- The cap create_group_screen already shows, enforced here as well.
  -- That dropdown is a client, and clients are editable; a free-tier
  -- limit only the dropdown knows about is not a limit.
  max_members integer not null default 10
    check (max_members between 2 and 500),

  owner_id uuid not null references auth.users (id) on delete cascade,

  invite_code text not null unique
    default public.generate_group_invite_code(),

  created_at timestamptz not null default now()
);

create index if not exists trip_groups_owner_idx
  on public.trip_groups (owner_id, created_at desc);

-- Browsing the public list is the one query that runs without a
-- membership to narrow it.
create index if not exists trip_groups_public_idx
  on public.trip_groups (created_at desc)
  where is_public;

-- ============================================================
-- MEMBERS
-- ============================================================

create table if not exists public.trip_group_members (
  group_id uuid not null
    references public.trip_groups (id) on delete cascade,

  user_id uuid not null
    references auth.users (id) on delete cascade,

  role text not null default 'member'
    check (role in ('owner', 'member')),

  joined_at timestamptz not null default now(),

  -- One membership per person per group, and the natural key for
  -- every lookup a policy makes.
  primary key (group_id, user_id)
);

-- "Which groups am I in" - the query the group list and my_trips both
-- open with. The primary key indexes the other direction only.
create index if not exists trip_group_members_user_idx
  on public.trip_group_members (user_id, joined_at desc);

-- ============================================================
-- MEMBERSHIP HELPERS
-- ============================================================
--
-- These exist because the policies need them, and the policies cannot
-- ask the question directly.
--
-- A select policy on trip_group_members that itself selects from
-- trip_group_members recurses: Postgres applies the policy to the
-- policy's own lookup, forever. security definer breaks the cycle by
-- running the lookup as the function owner, for whom RLS does not
-- apply. Both are stable, both pin an empty search_path, and neither
-- returns a row - only true or false - so nothing leaks through them.

create or replace function public.is_group_member(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
    select 1
    from public.trip_group_members m
    where m.group_id = p_group_id
      and m.user_id = (select auth.uid())
  );
$$;

create or replace function public.is_group_owner(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
    select 1
    from public.trip_groups g
    where g.id = p_group_id
      and g.owner_id = (select auth.uid())
  );
$$;

grant execute on function public.is_group_member(uuid) to authenticated;
grant execute on function public.is_group_owner(uuid)  to authenticated;

-- ============================================================
-- THE OWNER IS A MEMBER
-- ============================================================
--
-- Not a convenience. Every policy below is written in terms of
-- membership, so an owner who is not in the members table is locked
-- out of the group they just made. Done as a trigger rather than left
-- to the app, because the app forgetting it once produces exactly
-- that bug, silently.

create or replace function public.add_group_owner_as_member()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  insert into public.trip_group_members (group_id, user_id, role)
  values (new.id, new.owner_id, 'owner')
  on conflict (group_id, user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists trip_groups_add_owner on public.trip_groups;
create trigger trip_groups_add_owner
  after insert on public.trip_groups
  for each row
  execute function public.add_group_owner_as_member();

-- ============================================================
-- THE MEMBER CAP
-- ============================================================
--
-- Enforced here because an insert policy cannot count. security
-- definer again: the count has to see every member row, including
-- those of a group the joiner is not yet in.

create or replace function public.enforce_group_member_cap()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  cap     integer;
  current_members integer;
begin
  select g.max_members into cap
  from public.trip_groups g
  where g.id = new.group_id;

  select count(*) into current_members
  from public.trip_group_members m
  where m.group_id = new.group_id;

  if current_members >= cap then
    raise exception 'This group is full (% of % members).',
      current_members, cap
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

drop trigger if exists trip_group_members_cap on public.trip_group_members;
create trigger trip_group_members_cap
  before insert on public.trip_group_members
  for each row
  execute function public.enforce_group_member_cap();

-- ============================================================
-- RLS
-- ============================================================

alter table public.trip_groups        enable row level security;
alter table public.trip_group_members enable row level security;

-- A public group is browsable by anyone signed in; that is what
-- public means. A private group is visible only to the people in it -
-- including its name, which for a private group is itself private.
drop policy if exists trip_groups_select on public.trip_groups;
create policy trip_groups_select on public.trip_groups
  for select to authenticated
  using (
    is_public
    or public.is_group_member(id)
    or public.is_staff()
  );

-- You can only create a group you own. owner_id is not the app's to
-- choose: a client that could set it to someone else could create
-- groups in their name.
drop policy if exists trip_groups_insert on public.trip_groups;
create policy trip_groups_insert on public.trip_groups
  for insert to authenticated
  with check (owner_id = (select auth.uid()));

-- Renaming, the cap, the join method - the owner's to change. The
-- with check repeats the using clause, so ownership cannot be handed
-- to someone else by an update.
drop policy if exists trip_groups_update on public.trip_groups;
create policy trip_groups_update on public.trip_groups
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

drop policy if exists trip_groups_delete on public.trip_groups;
create policy trip_groups_delete on public.trip_groups
  for delete to authenticated
  using (owner_id = (select auth.uid()));

-- Members see each other. Non-members see nobody, in a public group
-- as much as a private one: who someone travels with is not part of
-- what a public listing advertises.
drop policy if exists trip_group_members_select on public.trip_group_members;
create policy trip_group_members_select on public.trip_group_members
  for select to authenticated
  using (
    public.is_group_member(group_id)
    or public.is_staff()
  );

-- Two ways in, and only two.
--
-- Yourself, into a public group whose join method is 'open'. You
-- insert your own row and nobody else's, and role is forced to
-- 'member' - the owner row comes from the trigger above, which runs
-- as definer and is not subject to this policy.
--
-- Or the owner, adding anyone. That is what an invite is today.
--
-- 'request' groups therefore have no self-join path at all: there is
-- no join-request table yet (companion_trip_requests covers companion
-- trips, not groups), so until one exists, approval groups are
-- invite-only in practice. Deliberate - better than a request the
-- owner never sees.
drop policy if exists trip_group_members_insert on public.trip_group_members;
create policy trip_group_members_insert on public.trip_group_members
  for insert to authenticated
  with check (
    (
      user_id = (select auth.uid())
      and role = 'member'
      and exists (
        select 1
        from public.trip_groups g
        where g.id = group_id
          and g.is_public
          and g.join_method = 'open'
      )
    )
    or public.is_group_owner(group_id)
  );

-- Leave a group, or be removed from one by its owner.
--
-- The owner's own row is excluded: deleting it would leave a group
-- whose every policy asks about a membership that no longer exists.
-- An owner who wants out deletes the group.
drop policy if exists trip_group_members_delete on public.trip_group_members;
create policy trip_group_members_delete on public.trip_group_members
  for delete to authenticated
  using (
    role <> 'owner'
    and (
      user_id = (select auth.uid())
      or public.is_group_owner(group_id)
    )
  );

-- No update policy. There is nothing on a membership row worth
-- changing yet, and "promote to owner" needs a decision about what
-- happens to the previous owner before it needs a policy.

-- ============================================================
-- JOINING BY CODE
-- ============================================================
--
-- The invite code is the whole point of a private group, and a select
-- policy cannot help here: to find the group by its code you would
-- have to be able to read it, and if you could read it you would not
-- need the code.
--
-- So this runs as definer, takes the code, and inserts the caller -
-- and nobody else - as a member. It is the one path by which someone
-- joins a group they cannot yet see.
create or replace function public.join_group_by_code(p_code text)
returns uuid
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  target uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in to join a group.'
      using errcode = 'insufficient_privilege';
  end if;

  select g.id into target
  from public.trip_groups g
  where upper(g.invite_code) = upper(btrim(p_code));

  if target is null then
    raise exception 'That invite code does not match a group.'
      using errcode = 'no_data_found';
  end if;

  -- The cap trigger still applies; a full group rejects the insert.
  insert into public.trip_group_members (group_id, user_id, role)
  values (target, (select auth.uid()), 'member')
  on conflict (group_id, user_id) do nothing;

  return target;
end;
$$;

grant execute on function public.join_group_by_code(text) to authenticated;

comment on table public.trip_groups is
  'A travel group. Replaces the in-memory list in group_data.dart; '
  'everything that depends on "who is in this trip" - shared '
  'bookings, budget splits, booking tasks - joins against '
  'trip_group_members.';

-- Confirm. Expect zeros.
select
  (select count(*) from public.trip_groups)        as groups,
  (select count(*) from public.trip_group_members) as members;
