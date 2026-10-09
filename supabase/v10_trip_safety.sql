-- ============================================================
-- TRIP SAFETY: LIVE LOCATION FOR THE WHOLE TRIP, A PRIVATE LINK
-- FOR FAMILY, AND A FRIENDLY WORD FOR MEN TRAVELLING WITH WOMEN
-- ============================================================
--
-- Lokesh, 10 Oct 2026.
--
-- 1. Live location for the whole trip - until 11:59 pm (India) on its
--    last day - stopped whenever the traveller likes. Two separate
--    choices in the trip's chat, each only if they want it: their squad,
--    and their family through a private link (with Safe Mode on; never
--    sent without asking). Only the latest position is kept, and it goes
--    when sharing stops: stopped, ended, or the traveller left the squad.
--    Turning the squad on or off deletes the row and adds it again:
--    squad members' apps hear the delete at once, where an update they
--    may no longer read wouldn't reach them.
--
-- 2. The private link. Family who aren't on Batasari open
--    app.batasariapp.com/safe/<link>: first name, the trip, where she
--    is and when that was - nothing else, and nothing once sharing
--    stops. The link is random and new each time sharing starts.
--
-- 3. A word for men travelling with women. A verified man opening a
--    chat with a verified woman in it first sees a short, friendly
--    note about respect and taps "I understand"; when he did is kept
--    (conduct_acks), for him and for staff.
--
-- The chat gets a 'location' message marked live (older app versions
-- show it as a pin at the starting point).
--
-- Run once in the Supabase SQL Editor. Safe to run again.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Live location
-- ------------------------------------------------------------

create table if not exists public.live_locations (
  group_id uuid not null references public.trip_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  accuracy real,
  -- Who sees it: the squad, the private link for emergency contacts.
  to_squad boolean not null default true,
  to_contacts boolean not null default false,
  started_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  until timestamptz not null,
  primary key (group_id, user_id)
);

alter table public.live_locations enable row level security;

-- Read by the squad while it runs (and by the sharer); written only by
-- the functions below.
revoke all on public.live_locations from anon, authenticated;
grant select on public.live_locations to authenticated;

drop policy if exists live_locations_select on public.live_locations;
create policy live_locations_select on public.live_locations
  for select
  to authenticated
  using (
    user_id = (select auth.uid())
    or (until > now() and to_squad and public.is_group_member(group_id))
  );

-- The private links for emergency contacts. Read only through
-- safe_link(); nobody can list them.
create table if not exists public.safety_links (
  token text primary key,
  group_id uuid not null references public.trip_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (group_id, user_id)
);

alter table public.safety_links enable row level security;
revoke all on public.safety_links from anon, authenticated;

-- The chat shows moves as they happen.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'live_locations'
  ) then
    alter publication supabase_realtime add table public.live_locations;
  end if;
end $$;

-- 11:59 pm (India) on the squad's last trip day: its end date, or the
-- linked trip's return date, or failing those its start or trip date.
-- Null when the squad has no dates.
create or replace function public.squad_trip_end(p_group uuid)
returns timestamptz
language sql stable security definer set search_path = ''
as $$
  select ((coalesce(g.end_date, t.return_date, g.start_date, t.trip_date) + 1)::timestamp
          at time zone 'Asia/Kolkata')
  from public.trip_groups g
  left join public.companion_trips t on t.id = g.companion_trip_id
  where g.id = p_group;
$$;

revoke execute on function public.squad_trip_end(uuid) from public, anon;
grant execute on function public.squad_trip_end(uuid) to authenticated;

-- What a running share looks like to its owner: until when, who sees
-- it, and the private link when emergency contacts do.
create or replace function public.my_live_location(p_group uuid)
returns json
language sql stable security definer set search_path = ''
as $$
  select json_build_object(
    'until', l.until,
    'to_squad', l.to_squad,
    'to_contacts', l.to_contacts,
    'token', case when l.to_contacts then s.token end
  )
  from public.live_locations l
  left join public.safety_links s
    on s.group_id = l.group_id and s.user_id = l.user_id
  where l.group_id = p_group
    and l.user_id = (select auth.uid())
    and l.until > now();
$$;

-- Starts (or restarts) sharing in a squad.
create or replace function public.start_live_location(
  p_group uuid,
  p_lat double precision,
  p_lng double precision,
  p_accuracy real default null,
  p_to_squad boolean default true,
  p_to_contacts boolean default false
)
returns json
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  ends timestamptz;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if not (p_to_squad or p_to_contacts) then
    raise exception 'Choose who sees your location.' using errcode = 'check_violation';
  end if;

  if not public.is_group_member(p_group) then
    raise exception 'Only people in this squad can share their location here.'
      using errcode = 'insufficient_privilege';
  end if;

  if public.am_i_suspended() then
    raise exception 'Your account is suspended.' using errcode = 'insufficient_privilege';
  end if;

  if not coalesce((select p.is_verified from public.profiles p where p.id = me), false) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  ends := public.squad_trip_end(p_group);

  -- No dates, or the trip is over: a day.
  if ends is null or ends <= now() then
    ends := now() + interval '24 hours';
  end if;

  -- Never more than a month, whatever the dates say.
  ends := least(ends, now() + interval '30 days');

  -- Positions that ended over a day ago go.
  delete from public.live_locations where until < now() - interval '1 day';
  delete from public.safety_links s
  where not exists (
    select 1 from public.live_locations l
    where l.group_id = s.group_id and l.user_id = s.user_id
  );

  -- Delete and add, not update: see the note at the top.
  delete from public.live_locations where group_id = p_group and user_id = me;

  insert into public.live_locations (
    group_id, user_id, lat, lng, accuracy, to_squad, to_contacts, until
  )
  values (p_group, me, p_lat, p_lng, p_accuracy, p_to_squad, p_to_contacts, ends);

  -- A new link each time: an old one stops working.
  delete from public.safety_links where group_id = p_group and user_id = me;

  if p_to_contacts then
    insert into public.safety_links (token, group_id, user_id)
    values (replace(gen_random_uuid()::text, '-', ''), p_group, me);
  end if;

  if p_to_squad then
    insert into public.trip_group_messages (group_id, user_id, kind, body, meta)
    values (
      p_group, me, 'location', 'Shared their live location',
      jsonb_build_object('lat', p_lat, 'lng', p_lng, 'live', true, 'until', ends)
    );
  end if;

  return public.my_live_location(p_group);
end;
$$;

-- A new position; returns when sharing ends, or null when it has
-- stopped (the app then stops sending).
create or replace function public.update_live_location(
  p_group uuid,
  p_lat double precision,
  p_lng double precision,
  p_accuracy real default null
)
returns timestamptz
language sql security definer set search_path = ''
as $$
  update public.live_locations
     set lat = p_lat, lng = p_lng, accuracy = p_accuracy, updated_at = now()
   where group_id = p_group
     and user_id = (select auth.uid())
     and until > now()
  returning until;
$$;

-- Turns sharing with the squad, or the family link, on or off while a
-- share runs; both off ends it. Turning the squad on tells the chat.
create or replace function public.set_live_location_audience(
  p_group uuid,
  p_to_squad boolean,
  p_to_contacts boolean
)
returns json
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  was record;
begin
  if not (p_to_squad or p_to_contacts) then
    delete from public.live_locations where group_id = p_group and user_id = me;
    delete from public.safety_links where group_id = p_group and user_id = me;
    return null;
  end if;

  select l.to_squad, l.lat, l.lng, l.accuracy, l.started_at, l.updated_at, l.until
    into was
  from public.live_locations l
  where l.group_id = p_group and l.user_id = me and l.until > now();

  -- Nothing running: start_live_location starts it.
  if not found then
    return null;
  end if;

  if p_to_squad = was.to_squad then
    update public.live_locations
       set to_contacts = p_to_contacts
     where group_id = p_group and user_id = me;
  else
    -- The squad on or off: delete and add, not update (the note at the top).
    delete from public.live_locations where group_id = p_group and user_id = me;

    insert into public.live_locations (
      group_id, user_id, lat, lng, accuracy, to_squad, to_contacts,
      started_at, updated_at, until
    )
    values (
      p_group, me, was.lat, was.lng, was.accuracy, p_to_squad, p_to_contacts,
      was.started_at, was.updated_at, was.until
    );
  end if;

  if p_to_squad and not was.to_squad then
    insert into public.trip_group_messages (group_id, user_id, kind, body, meta)
    values (
      p_group, me, 'location', 'Shared their live location',
      jsonb_build_object('lat', was.lat, 'lng', was.lng, 'live', true, 'until', was.until)
    );
  end if;

  if not p_to_contacts then
    delete from public.safety_links where group_id = p_group and user_id = me;
  elsif not exists (
    select 1 from public.safety_links where group_id = p_group and user_id = me
  ) then
    insert into public.safety_links (token, group_id, user_id)
    values (replace(gen_random_uuid()::text, '-', ''), p_group, me);
  end if;

  return public.my_live_location(p_group);
end;
$$;

create or replace function public.stop_live_location(p_group uuid)
returns void
language sql security definer set search_path = ''
as $$
  delete from public.live_locations
  where group_id = p_group and user_id = (select auth.uid());
  delete from public.safety_links
  where group_id = p_group and user_id = (select auth.uid());
$$;

revoke execute on function public.my_live_location(uuid) from public, anon;
revoke execute on function public.start_live_location(uuid, double precision, double precision, real, boolean, boolean) from public, anon;
revoke execute on function public.update_live_location(uuid, double precision, double precision, real) from public, anon;
revoke execute on function public.set_live_location_audience(uuid, boolean, boolean) from public, anon;
revoke execute on function public.stop_live_location(uuid) from public, anon;
grant execute on function public.my_live_location(uuid) to authenticated;
grant execute on function public.start_live_location(uuid, double precision, double precision, real, boolean, boolean) to authenticated;
grant execute on function public.update_live_location(uuid, double precision, double precision, real) to authenticated;
grant execute on function public.set_live_location_audience(uuid, boolean, boolean) to authenticated;
grant execute on function public.stop_live_location(uuid) to authenticated;

-- Leaving a squad (or being removed) stops sharing there.
create or replace function public.end_live_location_on_leave()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.live_locations
  where group_id = old.group_id and user_id = old.user_id;
  delete from public.safety_links
  where group_id = old.group_id and user_id = old.user_id;
  return old;
end;
$$;

revoke execute on function public.end_live_location_on_leave() from public, anon, authenticated;

drop trigger if exists end_live_location_on_leave on public.trip_group_members;
create trigger end_live_location_on_leave
  after delete on public.trip_group_members
  for each row execute function public.end_live_location_on_leave();

-- ------------------------------------------------------------
-- 2. The private link, for family
-- ------------------------------------------------------------

-- What the link shows: first name, the trip, where and when. Null once
-- sharing has stopped, ended, or no longer goes to contacts.
create or replace function public.safe_link(p_token text)
returns json
language sql stable security definer set search_path = ''
as $$
  select json_build_object(
    'name', nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), ''),
    'trip', coalesce(nullif(btrim(g.destination), ''), g.name),
    'lat', l.lat,
    'lng', l.lng,
    'accuracy', l.accuracy,
    'updated_at', l.updated_at,
    'until', l.until
  )
  from public.safety_links s
  join public.live_locations l
    on l.group_id = s.group_id and l.user_id = s.user_id
  join public.profiles p on p.id = s.user_id
  join public.trip_groups g on g.id = s.group_id
  where s.token = p_token
    and l.to_contacts
    and l.until > now();
$$;

revoke execute on function public.safe_link(text) from public;
grant execute on function public.safe_link(text) to anon, authenticated;

-- ------------------------------------------------------------
-- 3. A friendly word for men travelling with women
-- ------------------------------------------------------------

create table if not exists public.conduct_acks (
  user_id uuid not null references auth.users(id) on delete cascade,
  group_id uuid not null references public.trip_groups(id) on delete cascade,
  acked_at timestamptz not null default now(),
  primary key (user_id, group_id)
);

alter table public.conduct_acks enable row level security;

revoke all on public.conduct_acks from anon, authenticated;
grant select on public.conduct_acks to authenticated;

drop policy if exists conduct_acks_select on public.conduct_acks;
create policy conduct_acks_select on public.conduct_acks
  for select
  to authenticated
  using (user_id = (select auth.uid()) or public.is_staff());

-- Whether the signed-in traveller sees the note before this chat: a
-- verified man, with a verified woman in the chat, who hasn't tapped
-- "I understand" here yet.
create or replace function public.needs_conduct_note(p_group uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
      select 1 from public.profiles me
      where me.id = (select auth.uid())
        and coalesce(me.is_verified, false)
        and me.verified_gender = 'man'
    )
    and public.is_group_member(p_group)
    and exists (
      select 1
      from public.trip_group_members m
      join public.profiles p on p.id = m.user_id
      where m.group_id = p_group
        and m.user_id <> (select auth.uid())
        and coalesce(p.is_verified, false)
        and p.verified_gender = 'woman'
    )
    and not exists (
      select 1 from public.conduct_acks a
      where a.group_id = p_group and a.user_id = (select auth.uid())
    );
$$;

create or replace function public.accept_conduct_note(p_group uuid)
returns void
language sql security definer set search_path = ''
as $$
  insert into public.conduct_acks (user_id, group_id)
  select (select auth.uid()), p_group
  where public.is_group_member(p_group)
  on conflict (user_id, group_id) do nothing;
$$;

revoke execute on function public.needs_conduct_note(uuid) from public, anon;
revoke execute on function public.accept_conduct_note(uuid) from public, anon;
grant execute on function public.needs_conduct_note(uuid) to authenticated;
grant execute on function public.accept_conduct_note(uuid) to authenticated;
