-- Rider help (Lokesh's notebook, 4 Dec 2026): a rider stuck on a ride -
-- out of petrol, a puncture or breakdown, or in trouble - asks the
-- Verified riders within 10 km who help others. The first to tap "I can
-- help" goes; the rest are told help is on the way.
--
-- Safe to run more than once. Run in Supabase: SQL Editor -> New query ->
-- paste all -> Run. Pushes need the backend's FIREBASE_SERVICE_ACCOUNT;
-- without it everything works, and riders see their alerts in the app.
--
-- How it goes:
--   * Help other riders is a choice a Verified rider makes once; Start
--     ride makes them findable for that ride (12 hours at most). While
--     riding, the app sends where they are every few minutes. Nobody
--     sees it: the database only works out who is within 10 km.
--   * A Verified rider asks (ask_riders_for_help). Riders who are
--     Verified, helping others, riding, seen in the last 15 minutes,
--     within 10 km, not going to someone else, not blocked either way,
--     not suspended, and in each other's Connect choice, are alerted -
--     the 30 nearest at once, 50 at most. Riders who start a ride near
--     later are alerted too, for an hour.
--   * Before anyone goes, riders see what's wrong, about how far and
--     which way - never the spot or who it is. The one who goes
--     (offer_rider_help: the first tap wins, in one update) sees the
--     spot, the rider's name and photo, and they can chat.
--   * The rider can send them back and ask others, or close it. The one
--     going can say they can't come. Not there in 15 minutes (25 when
--     they're within 2 km): the rider is asked about again, and the one
--     going is told. Open an hour with nobody going: closed, and the
--     rider told.
--   * Everything anyone is told goes in rider_help_news. The backend
--     sends it as a push (/api/rider-help/send); the app also reads it
--     while riding, so alerts reach a phone without push set up.
--   * A day after it ends, a request's spot is forgotten; after 30 days,
--     the request. A ride's position is only ever the latest, and is
--     forgotten when the ride stops.
--
-- To stop it: select cron.unschedule('rider-help');

-- ============================================================
-- 1. TABLES - read and written only through the functions below
-- ============================================================

create table if not exists public.rider_status (
  user_id uuid primary key references auth.users(id) on delete cascade,
  -- The rider's choice to be alerted when someone near is stuck.
  help_others boolean not null default false,
  riding_since timestamptz,
  riding_until timestamptz,
  -- The latest position while riding, and when it was taken.
  lat double precision,
  lng double precision,
  at timestamptz,
  updated_at timestamptz not null default now()
);

create index if not exists rider_status_riding
  on public.rider_status (riding_until)
  where riding_until is not null;

create table if not exists public.push_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references auth.users(id) on delete cascade,
  platform text not null default 'android' check (platform in ('android', 'ios', 'web')),
  updated_at timestamptz not null default now()
);

create index if not exists push_tokens_user on public.push_tokens (user_id);

create table if not exists public.rider_help_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  problem text not null check (problem in ('petrol', 'repair', 'trouble')),
  note text check (char_length(note) <= 140),
  -- The spot: moves with the rider while it's open or someone's coming.
  lat double precision,
  lng double precision,
  at timestamptz not null default now(),
  status text not null default 'open'
    check (status in ('open', 'coming', 'arrived', 'done', 'cancelled', 'expired')),
  helper_id uuid references auth.users(id) on delete set null,
  assigned_at timestamptz,
  arrived_at timestamptz,
  -- When it was last opened to riders (asked, or asked again).
  opened_at timestamptz not null default now(),
  closed_at timestamptz,
  created_at timestamptz not null default now()
);

-- One request at a time for each rider.
create unique index if not exists rider_help_one_active
  on public.rider_help_requests (user_id)
  where status in ('open', 'coming', 'arrived');

create index if not exists rider_help_active
  on public.rider_help_requests (status)
  where status in ('open', 'coming', 'arrived');

create index if not exists rider_help_helper
  on public.rider_help_requests (helper_id)
  where status in ('coming', 'arrived');

create index if not exists rider_help_closed
  on public.rider_help_requests (closed_at)
  where closed_at is not null;

create table if not exists public.rider_help_alerts (
  request_id uuid not null references public.rider_help_requests(id) on delete cascade,
  helper_id uuid not null references auth.users(id) on delete cascade,
  distance_m integer not null,
  alerted_at timestamptz not null default now(),
  -- null: not answered. coming: going (or went). no: not this time.
  -- taken: someone else went. released: said they can't come.
  -- sent_back: the rider sent them back. late: not there in time.
  -- closed: it ended before they answered.
  answer text check (answer in ('coming', 'no', 'taken', 'released', 'sent_back', 'late', 'closed')),
  answered_at timestamptz,
  primary key (request_id, helper_id)
);

create index if not exists rider_help_alerts_helper
  on public.rider_help_alerts (helper_id, alerted_at desc);

create table if not exists public.rider_help_messages (
  id bigint generated always as identity primary key,
  request_id uuid not null references public.rider_help_requests(id) on delete cascade,
  -- The one going when it was written: a new helper never reads the
  -- chat with the one before.
  helper_id uuid not null references auth.users(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 300),
  created_at timestamptz not null default now()
);

create index if not exists rider_help_messages_request
  on public.rider_help_messages (request_id, id);

create table if not exists public.rider_help_news (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null references public.rider_help_requests(id) on delete cascade,
  -- Which screen it opens: the rider who asked, or a rider who can help.
  role text not null check (role in ('asker', 'helper')),
  kind text not null,
  title text not null,
  body text not null,
  -- Quiet: no sound - it only updates what's already on the phone.
  quiet boolean not null default false,
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  sent_at timestamptz,
  tries smallint not null default 0
);

create index if not exists rider_help_news_user on public.rider_help_news (user_id, id);
create index if not exists rider_help_news_unsent on public.rider_help_news (id) where sent_at is null;

alter table public.rider_status enable row level security;
alter table public.push_tokens enable row level security;
alter table public.rider_help_requests enable row level security;
alter table public.rider_help_alerts enable row level security;
alter table public.rider_help_messages enable row level security;
alter table public.rider_help_news enable row level security;

-- No policies: nobody reads or writes these tables directly - not even
-- their own rows. Every read goes through a function that shows only
-- what that person may see.
revoke all on public.rider_status, public.push_tokens, public.rider_help_requests,
  public.rider_help_alerts, public.rider_help_messages, public.rider_help_news
  from anon, authenticated;

-- ============================================================
-- 2. SMALL HELPERS
-- ============================================================

-- Straight-line metres between two points.
create or replace function public.rider_help_metres(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision)
returns integer
language sql
immutable
set search_path = ''
as $$
  select round(2 * 6371000 * asin(least(1.0, sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2)
    + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  ))))::integer
$$;

-- "800 m", "about 2.5 km", "about 12 km": as close as a rider needs to
-- decide, and no closer - the spot is for the one who goes.
create or replace function public.rider_help_far(p_m integer)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_m is null then null
    when p_m < 950 then (greatest(1, round(p_m / 100.0)) * 100)::integer::text || ' m'
    when p_m < 9750 then 'about ' || rtrim(rtrim((round(p_m / 500.0) * 0.5)::text, '0'), '.') || ' km'
    else 'about ' || round(p_m / 1000.0)::integer::text || ' km'
  end
$$;

-- Which way from the first point to the second, in eight words.
create or replace function public.rider_help_way(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision)
returns text
language sql
immutable
set search_path = ''
as $$
  select (array['north', 'north-east', 'east', 'south-east',
                'south', 'south-west', 'west', 'north-west'])[
    floor(mod((degrees(atan2(
      sin(radians(lng2 - lng1)) * cos(radians(lat2)),
      cos(radians(lat1)) * sin(radians(lat2))
        - sin(radians(lat1)) * cos(radians(lat2)) * cos(radians(lng2 - lng1))
    )) + 382.5)::numeric, 360) / 45)::integer + 1]
$$;

create or replace function public.rider_help_cap(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select upper(left(p, 1)) || substr(p, 2)
$$;

-- A first name, for what people are told.
create or replace function public.rider_help_name(p_user uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select nullif(left(split_part(btrim(p.full_name), ' ', 1), 24), '')
     from public.profiles p where p.id = p_user),
    'A rider')
$$;

create or replace function public.rider_help_needs(p_problem text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_problem
    when 'petrol' then 'needs petrol'
    when 'repair' then 'has a puncture or breakdown'
    else 'is in trouble'
  end
$$;

create or replace function public.rider_help_tell(
  p_user uuid, p_request uuid, p_role text, p_kind text,
  p_title text, p_body text, p_quiet boolean default false)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.rider_help_news (user_id, request_id, role, kind, title, body, quiet)
  values (p_user, p_request, p_role, p_kind, left(p_title, 120), left(p_body, 240), p_quiet)
$$;

create or replace function public.rider_help_verified(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select p.is_verified from public.profiles p where p.id = p_user), false)
$$;

-- ============================================================
-- 3. WHO IS ALERTED
-- ============================================================

-- Riders who'd be alerted for [p_request] now, nearest first.
create or replace function public.rider_help_candidates(p_request uuid)
returns table(helper_id uuid, distance_m integer, way text)
language sql
stable
security definer
set search_path = ''
as $$
  with r as (
    select q.id, q.user_id, q.lat, q.lng,
           coalesce(a.is_verified, false) as verified,
           coalesce(a.verified_gender, 'unspecified') as grp,
           coalesce(a.connect_mode, 'all') as connect_mode
    from public.rider_help_requests q
    join public.profiles a on a.id = q.user_id
    where q.id = p_request and q.status = 'open' and q.lat is not null
  ),
  near as (
    select s.user_id,
           public.rider_help_metres(r.lat, r.lng, s.lat, s.lng) as m,
           public.rider_help_way(s.lat, s.lng, r.lat, r.lng) as way,
           coalesce(p.verified_gender, 'unspecified') as grp,
           coalesce(p.connect_mode, 'all') as connect_mode
    from r
    join public.rider_status s
      -- A box of about 11 km each way first, so few distances are worked out.
      on s.lat between r.lat - 0.1 and r.lat + 0.1
     and s.lng between r.lng - 0.1 / greatest(cos(radians(r.lat)), 0.2)
                   and r.lng + 0.1 / greatest(cos(radians(r.lat)), 0.2)
    join public.profiles p on p.id = s.user_id
    where s.help_others
      and s.riding_until > now()
      and s.at > now() - interval '15 minutes'
      and s.user_id <> r.user_id
      and coalesce(p.is_verified, false)
  )
  select n.user_id, n.m, n.way
  from near n, r
  where n.m <= 10000
    and not public.is_blocked_between(r.user_id, n.user_id)
    and not public.is_suspended(n.user_id)
    -- Their choice: in "own", only their group reaches them.
    and (n.connect_mode = 'all' or (r.verified and n.grp = r.grp))
    -- The rider's choice: in "own", only their group is asked.
    and (r.connect_mode = 'all' or n.grp = r.grp)
    and not exists (select 1 from public.rider_help_alerts al
                    where al.request_id = r.id and al.helper_id = n.user_id)
    -- Already going to someone, or stuck themselves.
    and not exists (select 1 from public.rider_help_requests busy
                    where busy.helper_id = n.user_id and busy.status in ('coming', 'arrived'))
    and not exists (select 1 from public.rider_help_requests own
                    where own.user_id = n.user_id and own.status in ('open', 'coming', 'arrived'))
  order by n.m
  limit 30
$$;

-- Alerts the riders [rider_help_candidates] finds and tells each one.
-- [p_again]: riders asked before, who are told it still needs help.
create or replace function public.rider_help_alert(p_request uuid, p_again uuid[] default '{}')
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req public.rider_help_requests;
  v_have integer;
  v_n integer := 0;
  c record;
begin
  select * into v_req from public.rider_help_requests where id = p_request and status = 'open';
  if not found then
    return 0;
  end if;

  select count(*) into v_have from public.rider_help_alerts where request_id = p_request;

  for c in select * from public.rider_help_candidates(p_request) loop
    exit when v_have + v_n >= 50;

    insert into public.rider_help_alerts (request_id, helper_id, distance_m)
    values (p_request, c.helper_id, c.distance_m)
    on conflict do nothing;

    if found then
      v_n := v_n + 1;

      if c.helper_id = any (coalesce(p_again, '{}')) then
        perform public.rider_help_tell(c.helper_id, p_request, 'helper', 'again',
          'A rider near you still needs help',
          public.rider_help_cap(public.rider_help_far(c.distance_m)) || ' ' || c.way
            || ' of you. Can you go?');
      else
        perform public.rider_help_tell(c.helper_id, p_request, 'helper', 'new',
          'A rider near you ' || public.rider_help_needs(v_req.problem),
          public.rider_help_cap(public.rider_help_far(c.distance_m)) || ' ' || c.way
            || ' of you. The first rider to say yes goes.');
      end if;
    end if;
  end loop;

  return v_n;
end;
$$;

-- The one going isn't any more: the request opens to riders again.
-- p_why: released (they can't come), sent_back (the rider sent them
-- back), late (not there in time).
create or replace function public.rider_help_reopen(p_request uuid, p_why text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req public.rider_help_requests;
  v_helper text;
  v_again uuid[];
begin
  select * into v_req from public.rider_help_requests
  where id = p_request
    and status in ('coming', 'arrived')
    -- Late only while still on the way: never undo "they're here".
    and (p_why <> 'late' or status = 'coming')
  for update;

  if not found then
    return;
  end if;

  v_helper := public.rider_help_name(v_req.helper_id);

  update public.rider_help_requests
     set status = 'open', helper_id = null, assigned_at = null, arrived_at = null, opened_at = now()
   where id = p_request;

  update public.rider_help_alerts
     set answer = p_why, answered_at = now()
   where request_id = p_request and helper_id = v_req.helper_id;

  -- The one who was going.
  if p_why = 'sent_back' then
    perform public.rider_help_tell(v_req.helper_id, p_request, 'helper', 'sent_back',
      'You''re not needed there now', 'The rider has sent you back. Thanks for going.');
  elsif p_why = 'late' then
    perform public.rider_help_tell(v_req.helper_id, p_request, 'helper', 'late',
      'The rider is asking others now', 'You hadn''t reached them in 15 minutes. Thanks for trying.');
  end if;

  -- The rider who asked.
  if p_why = 'released' then
    perform public.rider_help_tell(v_req.user_id, p_request, 'asker', 'released',
      v_helper || ' can''t come after all', 'Riders near you are being asked again.');
  elsif p_why = 'late' then
    perform public.rider_help_tell(v_req.user_id, p_request, 'asker', 'late',
      'Asking other riders near you', v_helper || ' hasn''t reached you in 15 minutes.');
  end if;

  -- Riders who were told "help is on the way" are asked again if
  -- they're still riding near; the rest are no longer part of it.
  select coalesce(array_agg(helper_id), '{}') into v_again
  from public.rider_help_alerts
  where request_id = p_request and answer = 'taken';

  delete from public.rider_help_alerts
  where request_id = p_request and answer = 'taken';

  perform public.rider_help_alert(p_request, v_again);
end;
$$;

-- Sends what's waiting: the database calls the backend with the secret
-- v21 made, and the backend sends the pushes.
create or replace function public.rider_help_kick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  if not exists (
    select 1 from public.rider_help_news
    where sent_at is null and tries < 3 and created_at > now() - interval '30 minutes'
  ) then
    return;
  end if;

  select s.decrypted_secret into v_secret
  from vault.decrypted_secrets s
  where s.name = 'auto_verify_secret'
  limit 1;

  if v_secret is null then
    return;
  end if;

  -- Sent once this transaction is saved, so the backend finds the rows.
  perform net.http_post(
    url := 'https://backend-nine-eta-47.vercel.app/api/rider-help/send',
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-auto-verify-secret', v_secret),
    timeout_milliseconds := 30000);
exception when others then
  -- A push that can't go now goes with the next minute's tick.
  raise warning 'rider_help_kick: %', sqlerrm;
end;
$$;

-- ============================================================
-- 4. RIDING
-- ============================================================

-- What the Bikers tab needs to know about you.
create or replace function public.rider_help_home()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    return null;
  end if;

  return (
    select jsonb_build_object(
      'verified', coalesce(p.is_verified, false),
      'help_others', coalesce(s.help_others, false),
      'riding', coalesce(s.riding_until > now(), false),
      'riding_until', case when s.riding_until > now() then s.riding_until end,
      -- In Connect's "own", only this group is asked, and only it can ask you.
      'only_group', case when p.connect_mode = 'own' then coalesce(p.verified_gender, 'unspecified') end,
      'asking', (select jsonb_build_object('id', q.id, 'status', q.status, 'problem', q.problem)
                 from public.rider_help_requests q
                 where q.user_id = v_me and q.status in ('open', 'coming', 'arrived')
                 limit 1),
      'going', (select jsonb_build_object('id', q.id, 'status', q.status, 'problem', q.problem)
                from public.rider_help_requests q
                where q.helper_id = v_me and q.status in ('coming', 'arrived')
                limit 1),
      'can_help', (select count(*)
                   from public.rider_help_alerts al
                   join public.rider_help_requests q on q.id = al.request_id
                   where al.helper_id = v_me and al.answer is null and q.status = 'open'
                     and not public.is_blocked_between(q.user_id, v_me))
    )
    from (select v_me as id) me
    left join public.profiles p on p.id = me.id
    left join public.rider_status s on s.user_id = me.id
  );
end;
$$;

-- Help other riders: the rider's choice, made once.
create or replace function public.set_help_others(p_on boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if coalesce(p_on, false) and not public.rider_help_verified(v_me) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  insert into public.rider_status (user_id, help_others, updated_at)
  values (v_me, coalesce(p_on, false), now())
  on conflict (user_id) do update
    set help_others = excluded.help_others,
        updated_at = now();

  -- Off: the ride stops too, and its position is forgotten.
  if not coalesce(p_on, false) then
    update public.rider_status
       set riding_since = null, riding_until = null, lat = null, lng = null, at = null
     where user_id = v_me;
  end if;

  return public.rider_help_home();
end;
$$;

-- Start ride: findable by riders who get stuck near you, for 12 hours
-- at most. Riders already asking near you are alerted to you at once.
create or replace function public.start_ride(p_lat double precision default null, p_lng double precision default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_has_spot boolean := p_lat between -90 and 90 and p_lng between -180 and 180;
  r record;
  v_n integer := 0;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if not public.rider_help_verified(v_me) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  if public.is_suspended(v_me) then
    raise exception 'Your account is suspended, so ride mode is off.';
  end if;

  if not coalesce((select s.help_others from public.rider_status s where s.user_id = v_me), false) then
    raise exception 'Turn on Help other riders first.' using hint = 'help_others_off';
  end if;

  update public.rider_status
     set riding_since = now(),
         riding_until = now() + interval '12 hours',
         lat = case when coalesce(v_has_spot, false) then p_lat end,
         lng = case when coalesce(v_has_spot, false) then p_lng end,
         at = case when coalesce(v_has_spot, false) then now() end,
         updated_at = now()
   where user_id = v_me;

  if coalesce(v_has_spot, false) then
    for r in
      select q.id from public.rider_help_requests q
      where q.status = 'open'
        and q.lat between p_lat - 0.1 and p_lat + 0.1
        and q.lng between p_lng - 0.12 and p_lng + 0.12
    loop
      v_n := v_n + public.rider_help_alert(r.id);
    end loop;

    if v_n > 0 then
      perform public.rider_help_kick();
    end if;
  end if;

  return public.rider_help_home();
end;
$$;

create or replace function public.stop_ride()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  update public.rider_status
     set riding_since = null, riding_until = null, lat = null, lng = null, at = null, updated_at = now()
   where user_id = v_me;

  return public.rider_help_home();
end;
$$;

-- The spot of your own request follows you while it's open or someone's
-- on the way - pushing the bike to the pump, say.
create or replace function public.move_rider_help(p_lat double precision, p_lng double precision)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null or not (p_lat between -90 and 90 and p_lng between -180 and 180) then
    return;
  end if;

  update public.rider_help_requests
     set lat = p_lat, lng = p_lng, at = now()
   where user_id = v_me
     and status in ('open', 'coming')
     and (lat is distinct from p_lat or lng is distinct from p_lng);
end;
$$;

-- Where a riding rider is, every few minutes. Returns whether the ride
-- is still on (it ends after 12 hours), and anything you've been told
-- since news id [p_after] - for phones without push. With no p_after,
-- only the latest id, so nothing old is shown.
create or replace function public.set_ride_position(
  p_lat double precision, p_lng double precision, p_after bigint default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_riding boolean := false;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if p_lat between -90 and 90 and p_lng between -180 and 180 then
    update public.rider_status
       set lat = p_lat, lng = p_lng, at = now()
     where user_id = v_me and riding_until > now() and help_others
    returning true into v_riding;

    perform public.move_rider_help(p_lat, p_lng);
  else
    select coalesce(s.riding_until > now() and s.help_others, false) into v_riding
    from public.rider_status s where s.user_id = v_me;
  end if;

  return jsonb_build_object(
    'riding', coalesce(v_riding, false),
    'last', (select max(n.id) from public.rider_help_news n where n.user_id = v_me),
    'news', case when p_after is null then '[]'::jsonb else coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', n.id, 'request', n.request_id, 'role', n.role, 'kind', n.kind,
               'title', n.title, 'body', n.body, 'quiet', n.quiet)
             order by n.id)
      from public.rider_help_news n
      where n.user_id = v_me and n.id > p_after and n.created_at > now() - interval '30 minutes'
    ), '[]'::jsonb) end);
end;
$$;

-- ============================================================
-- 5. ASKING FOR HELP
-- ============================================================

create or replace function public.ask_riders_for_help(
  p_problem text, p_note text, p_lat double precision, p_lng double precision)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_id uuid;
  v_note text := nullif(left(btrim(coalesce(p_note, '')), 140), '');
  v_n integer;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if p_problem is null or p_problem not in ('petrol', 'repair', 'trouble') then
    raise exception 'Pick what''s wrong first.';
  end if;

  if p_lat is null or p_lng is null
     or not (p_lat between -90 and 90 and p_lng between -180 and 180) then
    raise exception 'Your location is needed to find riders near you.';
  end if;

  if not public.rider_help_verified(v_me) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  if public.is_suspended(v_me) then
    raise exception 'Your account is suspended. If you''re unsafe, call 112.';
  end if;

  -- Already asking: that one stands.
  select q.id into v_id from public.rider_help_requests q
  where q.user_id = v_me and q.status in ('open', 'coming', 'arrived');

  if found then
    return jsonb_build_object('id', v_id, 'existing', true,
      'alerted', (select count(*) from public.rider_help_alerts where request_id = v_id));
  end if;

  if not public.rate_limit_hit('rider-help:' || v_me, 5, 86400) then
    raise exception 'You''ve asked riders for help 5 times today. If you''re unsafe, call 112.';
  end if;

  begin
    insert into public.rider_help_requests (user_id, problem, note, lat, lng)
    values (v_me, p_problem, v_note, p_lat, p_lng)
    returning id into v_id;
  exception when unique_violation then
    -- Asked twice at once from two taps: the first one stands.
    select q.id into v_id from public.rider_help_requests q
    where q.user_id = v_me and q.status in ('open', 'coming', 'arrived');

    return jsonb_build_object('id', v_id, 'existing', true,
      'alerted', (select count(*) from public.rider_help_alerts where request_id = v_id));
  end;

  v_n := public.rider_help_alert(v_id);
  perform public.rider_help_kick();

  return jsonb_build_object('id', v_id, 'existing', false, 'alerted', v_n);
end;
$$;

-- The rider sends back the one coming, and riders near are asked again.
create or replace function public.send_back_rider_helper(p_request uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if not exists (select 1 from public.rider_help_requests
                 where id = p_request and user_id = v_me and status in ('coming', 'arrived')) then
    return;
  end if;

  perform public.rider_help_reopen(p_request, 'sent_back');
  perform public.rider_help_kick();
end;
$$;

-- Done (sorted) or cancelled (not needed) by the rider who asked; done
-- by the one who came, once they're there.
create or replace function public.finish_rider_help(p_request uuid, p_how text default 'done')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_req public.rider_help_requests;
  v_how text := p_how;
  v_asker text;
  a record;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if v_how is null or v_how not in ('done', 'cancelled') then
    raise exception 'Unknown ending: %', p_how;
  end if;

  select * into v_req from public.rider_help_requests
  where id = p_request and status in ('open', 'coming', 'arrived')
  for update;

  if not found then
    return;
  end if;

  if v_me = v_req.user_id then
    null;
  elsif v_me = v_req.helper_id and v_req.status = 'arrived' then
    v_how := 'done';
  else
    raise exception 'Only the rider who asked can close this.';
  end if;

  update public.rider_help_requests
     set status = v_how, closed_at = now()
   where id = p_request;

  v_asker := public.rider_help_name(v_req.user_id);

  -- The one coming hears it from the rider; never left riding to someone
  -- who doesn't need them.
  if v_req.helper_id is not null and v_me = v_req.user_id then
    if v_how = 'done' then
      perform public.rider_help_tell(v_req.helper_id, p_request, 'helper', 'done',
        'All sorted - thank you!', v_asker || ' is on the way again. Thanks for helping.');
    else
      perform public.rider_help_tell(v_req.helper_id, p_request, 'helper', 'cancelled',
        'Not needed any more', v_asker || ' has sorted it out. Thanks for going.');
    end if;
  end if;

  -- Riders who hadn't answered: the alert on their phone says so.
  for a in
    select al.helper_id from public.rider_help_alerts al
    where al.request_id = p_request and al.answer is null
  loop
    perform public.rider_help_tell(a.helper_id, p_request, 'helper', 'closed',
      'Not needed any more', 'The rider has sorted it out.', true);
  end loop;

  update public.rider_help_alerts
     set answer = 'closed', answered_at = now()
   where request_id = p_request and answer is null;

  perform public.rider_help_kick();
end;
$$;

-- ============================================================
-- 6. HELPING
-- ============================================================

-- "I can help": the first tap wins. Returns ok and the state for you:
-- going, taken (someone else is going) or closed.
create or replace function public.offer_rider_help(p_request uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_alert public.rider_help_alerts;
  v_req public.rider_help_requests;
  v_m integer;
  a record;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_alert from public.rider_help_alerts
  where request_id = p_request and helper_id = v_me;

  if not found then
    raise exception 'This request isn''t one you were asked about.';
  end if;

  if not public.rider_help_verified(v_me) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  if public.is_suspended(v_me) then
    raise exception 'Your account is suspended.';
  end if;

  if v_alert.answer = 'coming' then
    return jsonb_build_object('ok', true, 'state', 'going');
  end if;

  if v_alert.answer is not null and v_alert.answer <> 'no' then
    return jsonb_build_object('ok', false, 'state',
      case when v_alert.answer = 'taken' then 'taken' else 'closed' end);
  end if;

  if exists (select 1 from public.rider_help_requests q
             where q.helper_id = v_me and q.status in ('coming', 'arrived') and q.id <> p_request) then
    raise exception 'You''re already going to help another rider.';
  end if;

  -- One update: of two taps at once, the second finds it taken.
  update public.rider_help_requests q
     set status = 'coming', helper_id = v_me, assigned_at = now()
   where q.id = p_request
     and q.status = 'open'
     and not public.is_blocked_between(q.user_id, v_me)
  returning * into v_req;

  if not found then
    return jsonb_build_object('ok', false, 'state', coalesce(
      (select case when q.status in ('coming', 'arrived') then 'taken'
                   when q.status = 'open' then 'closed'
                   else 'closed' end
       from public.rider_help_requests q where q.id = p_request),
      'closed'));
  end if;

  update public.rider_help_alerts
     set answer = 'coming', answered_at = now()
   where request_id = p_request and helper_id = v_me;

  -- Everyone else asked: someone is going.
  for a in
    select al.helper_id from public.rider_help_alerts al
    where al.request_id = p_request and al.helper_id <> v_me and al.answer is null
  loop
    perform public.rider_help_tell(a.helper_id, p_request, 'helper', 'taken',
      'Help is on the way', 'Another rider is going to help them. Thanks for being there.', true);
  end loop;

  update public.rider_help_alerts
     set answer = 'taken', answered_at = now()
   where request_id = p_request and helper_id <> v_me and answer is null;

  select public.rider_help_metres(v_req.lat, v_req.lng, s.lat, s.lng) into v_m
  from public.rider_status s
  where s.user_id = v_me and s.at > now() - interval '15 minutes';

  perform public.rider_help_tell(v_req.user_id, p_request, 'asker', 'coming',
    public.rider_help_name(v_me) || ' is coming to help',
    public.rider_help_cap(public.rider_help_far(coalesce(v_m, v_alert.distance_m)))
      || ' away. You can chat with them in Batasari.');

  perform public.rider_help_kick();

  return jsonb_build_object('ok', true, 'state', 'going');
end;
$$;

-- "Can't help now": the alert goes from your list.
create or replace function public.decline_rider_help(p_request uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.rider_help_alerts
     set answer = 'no', answered_at = now()
   where request_id = p_request and helper_id = (select auth.uid()) and answer is null;
end;
$$;

-- The one going can't come after all: riders near are asked again.
create or replace function public.release_rider_help(p_request uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if not exists (select 1 from public.rider_help_requests
                 where id = p_request and helper_id = v_me and status in ('coming', 'arrived')) then
    return;
  end if;

  perform public.rider_help_reopen(p_request, 'released');
  perform public.rider_help_kick();
end;
$$;

-- "I'm here" from the one going, or "They're here" from the rider.
create or replace function public.rider_help_here(p_request uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_req public.rider_help_requests;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_req from public.rider_help_requests
  where id = p_request and status = 'coming' and (user_id = v_me or helper_id = v_me)
  for update;

  if not found then
    return;
  end if;

  update public.rider_help_requests
     set status = 'arrived', arrived_at = now()
   where id = p_request;

  if v_me = v_req.helper_id then
    perform public.rider_help_tell(v_req.user_id, p_request, 'asker', 'here',
      public.rider_help_name(v_me) || ' says they''re here',
      'Can''t see them? Send a message in Batasari.');
    perform public.rider_help_kick();
  end if;
end;
$$;

-- A short chat between the rider and the one going, while they're on
-- the way or there.
create or replace function public.send_rider_help_message(p_request uuid, p_body text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_req public.rider_help_requests;
  v_body text := btrim(coalesce(p_body, ''));
  v_id bigint;
begin
  if v_me is null then
    raise exception 'Sign in first.';
  end if;

  if char_length(v_body) = 0 then
    raise exception 'Write a message first.';
  end if;

  v_body := left(v_body, 300);

  select * into v_req from public.rider_help_requests
  where id = p_request and status in ('coming', 'arrived') and (user_id = v_me or helper_id = v_me);

  if not found then
    raise exception 'This chat has ended.';
  end if;

  if not public.rate_limit_hit('rider-help-chat:' || v_me, 40, 600) then
    raise exception 'That''s a lot of messages - wait a minute.';
  end if;

  insert into public.rider_help_messages (request_id, helper_id, user_id, body)
  values (p_request, v_req.helper_id, v_me, v_body)
  returning id into v_id;

  perform public.rider_help_tell(
    case when v_me = v_req.user_id then v_req.helper_id else v_req.user_id end,
    p_request,
    case when v_me = v_req.user_id then 'helper' else 'asker' end,
    'message',
    public.rider_help_name(v_me),
    left(v_body, 140));

  perform public.rider_help_kick();

  return v_id;
end;
$$;

-- ============================================================
-- 7. WHAT EACH SIDE SEES
-- ============================================================

-- Your own request: open, or ended in the last 30 minutes.
create or replace function public.my_rider_help()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_req public.rider_help_requests;
begin
  if v_me is null then
    return null;
  end if;

  select * into v_req from public.rider_help_requests q
  where q.user_id = v_me
    and (q.status in ('open', 'coming', 'arrived') or q.closed_at > now() - interval '30 minutes')
  order by q.created_at desc
  limit 1;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'id', v_req.id,
    'problem', v_req.problem,
    'note', v_req.note,
    'status', v_req.status,
    'created_at', v_req.created_at,
    'opened_at', v_req.opened_at,
    'closed_at', v_req.closed_at,
    'alerted', (select count(*) from public.rider_help_alerts al where al.request_id = v_req.id),
    'helper', case when v_req.helper_id is not null then (
      select jsonb_build_object(
        'id', h.id,
        'name', public.rider_help_name(h.id),
        'photo', h.profile_image_url,
        'verified', coalesce(h.is_verified, false),
        -- How far they are, while their ride sends where they are.
        'distance_m', case when s.at > now() - interval '15 minutes' and v_req.lat is not null
                           then public.rider_help_metres(v_req.lat, v_req.lng, s.lat, s.lng) end,
        'seen_at', case when s.at > now() - interval '15 minutes' then s.at end,
        'assigned_at', v_req.assigned_at,
        'arrived_at', v_req.arrived_at)
      from public.profiles h
      left join public.rider_status s on s.user_id = h.id
      where h.id = v_req.helper_id) end,
    'messages', case when v_req.helper_id is not null then coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'mine', m.user_id = v_me, 'body', m.body, 'at', m.created_at)
             order by m.id)
      from (select * from public.rider_help_messages m
            where m.request_id = v_req.id and m.helper_id = v_req.helper_id
            order by m.id desc limit 50) m
    ), '[]'::jsonb) else '[]'::jsonb end);
end;
$$;

-- Requests you've been alerted to in the last 3 hours, newest first,
-- each with what it means for you now (state):
--   ask     - open: you can say you'll help
--   going   - you're going: the spot, their name and photo, the chat
--   there   - you've reached them
--   taken   - someone else is going
--   done    - sorted, after you helped
--   closed  - it ended, or isn't yours any more (released, sent_back, late)
-- Before you go: what's wrong, about how far and which way. Never the
-- spot, or who it is.
create or replace function public.rider_help_for_me()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    return '[]'::jsonb;
  end if;

  return coalesce((
    select jsonb_agg(x.item order by x.alerted_at desc)
    from (
      select al.alerted_at,
             jsonb_build_object(
               'id', q.id,
               'problem', q.problem,
               'note', q.note,
               'alerted_at', al.alerted_at,
               'state', st.state,
               'why', case when al.answer in ('released', 'sent_back', 'late') then al.answer
                           when q.status in ('done', 'cancelled', 'expired') then q.status end,
               'distance_m', coalesce(
                 case when s.at > now() - interval '15 minutes' and q.lat is not null
                      then public.rider_help_metres(s.lat, s.lng, q.lat, q.lng) end,
                 al.distance_m),
               'way', case when s.at > now() - interval '15 minutes' and q.lat is not null
                           then public.rider_help_way(s.lat, s.lng, q.lat, q.lng) end,
               'asker', case when st.mine then jsonb_build_object(
                          'id', q.user_id,
                          'name', public.rider_help_name(q.user_id),
                          'photo', p.profile_image_url,
                          'verified', coalesce(p.is_verified, false)) end,
               'lat', case when st.mine then q.lat end,
               'lng', case when st.mine then q.lng end,
               'spot_at', case when st.mine then q.at end,
               'assigned_at', case when st.mine then q.assigned_at end,
               'messages', case when st.mine then coalesce((
                 select jsonb_agg(jsonb_build_object(
                          'id', m.id, 'mine', m.user_id = v_me, 'body', m.body, 'at', m.created_at)
                        order by m.id)
                 from (select * from public.rider_help_messages m
                       where m.request_id = q.id and m.helper_id = v_me
                       order by m.id desc limit 50) m
               ), '[]'::jsonb) end
             ) as item,
             st.state
      from public.rider_help_alerts al
      join public.rider_help_requests q on q.id = al.request_id
      left join public.profiles p on p.id = q.user_id
      left join public.rider_status s on s.user_id = v_me
      cross join lateral (
        select
          (q.helper_id = v_me and q.status in ('coming', 'arrived')) as mine,
          case
            when q.helper_id = v_me and q.status = 'coming' then 'going'
            when q.helper_id = v_me and q.status = 'arrived' then 'there'
            when q.helper_id = v_me and q.status = 'done' and q.closed_at > now() - interval '30 minutes' then 'done'
            when al.answer = 'no' then null
            -- No longer yours, though it's open again for others.
            when al.answer in ('released', 'sent_back', 'late')
                 and al.answered_at > now() - interval '15 minutes' then 'closed'
            when q.status = 'open' and al.answer is null then 'ask'
            when q.status = 'open' then null
            when q.status in ('coming', 'arrived') and al.answer = 'taken'
                 and al.answered_at > now() - interval '15 minutes' then 'taken'
            when q.status in ('done', 'cancelled', 'expired')
                 and q.closed_at > now() - interval '15 minutes' then 'closed'
          end as state
      ) st
      where al.helper_id = v_me
        and al.alerted_at > now() - interval '3 hours'
        and not public.is_blocked_between(q.user_id, v_me)
    ) x
    where x.state is not null
  ), '[]'::jsonb);
end;
$$;

-- ============================================================
-- 8. EVERY MINUTE
-- ============================================================

create or replace function public.rider_help_tick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  -- 1. An hour open, and nobody going: closed, and the rider told.
  for r in
    select q.id, q.user_id, q.problem from public.rider_help_requests q
    where q.status = 'open' and q.opened_at < now() - interval '60 minutes'
  loop
    update public.rider_help_requests set status = 'expired', closed_at = now() where id = r.id;
    update public.rider_help_alerts set answer = 'closed', answered_at = now()
     where request_id = r.id and answer is null;

    perform public.rider_help_tell(r.user_id, r.id, 'asker', 'expired', 'No rider could come',
      case r.problem
        when 'petrol' then 'Try the petrol pumps near you in Batasari, or ask again.'
        when 'repair' then 'Try the repair shops near you in Batasari, or ask again.'
        else 'If you''re unsafe, call 112. You can ask riders again in Batasari.'
      end);
  end loop;

  -- 2. Blocked since one of them set off: sent back.
  for r in
    select q.id from public.rider_help_requests q
    where q.status in ('coming', 'arrived') and public.is_blocked_between(q.user_id, q.helper_id)
  loop
    perform public.rider_help_reopen(r.id, 'sent_back');
  end loop;

  -- 3. On the way and within 300 m, seen in the last 5 minutes: there.
  update public.rider_help_requests q
     set status = 'arrived', arrived_at = now()
    from public.rider_status s
   where q.status = 'coming'
     and s.user_id = q.helper_id
     and s.at > now() - interval '5 minutes'
     and q.lat is not null
     and public.rider_help_metres(q.lat, q.lng, s.lat, s.lng) <= 300;

  -- 4. Not there in 15 minutes (25 when they're within 2 km): the rider
  --    is asked about again, and the one going is told.
  for r in
    select q.id, q.assigned_at, s.at as seen,
           public.rider_help_metres(q.lat, q.lng, s.lat, s.lng) as m
    from public.rider_help_requests q
    left join public.rider_status s on s.user_id = q.helper_id
    where q.status = 'coming' and q.assigned_at < now() - interval '15 minutes'
  loop
    continue when r.assigned_at > now() - interval '25 minutes'
              and r.seen > now() - interval '5 minutes'
              and r.m <= 2000;

    perform public.rider_help_reopen(r.id, 'late');
  end loop;

  -- 5. Still open: riders who've come near since.
  for r in select q.id from public.rider_help_requests q where q.status = 'open' loop
    perform public.rider_help_alert(r.id);
  end loop;

  -- 6. Three hours after someone went: closed without a word.
  update public.rider_help_requests
     set status = 'done', closed_at = now()
   where status in ('coming', 'arrived') and assigned_at < now() - interval '3 hours';

  -- 7. Rides end after 12 hours, and where they were is forgotten.
  update public.rider_status
     set riding_since = null, riding_until = null, lat = null, lng = null, at = null
   where riding_until < now();

  -- 8. A day on, a request's spot is forgotten; after 30 days, the request.
  update public.rider_help_requests
     set lat = null, lng = null
   where closed_at < now() - interval '1 day' and lat is not null;

  delete from public.rider_help_requests where closed_at < now() - interval '30 days';
  delete from public.rider_help_news where created_at < now() - interval '2 days';

  perform public.rider_help_kick();
end;
$$;

-- Whether the minute's tick has anything to do.
create or replace function public.rider_help_due()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.rider_help_requests where status in ('open', 'coming', 'arrived'))
      or exists (select 1 from public.rider_help_news
                 where sent_at is null and tries < 3 and created_at > now() - interval '30 minutes')
      or exists (select 1 from public.rider_status where riding_until < now())
      or exists (select 1 from public.rider_help_requests
                 where closed_at < now() - interval '1 day' and lat is not null)
      or exists (select 1 from public.rider_help_news where created_at < now() - interval '2 days')
$$;

-- ============================================================
-- 9. PUSH TOKENS, AND THE BACKEND'S SIDE
-- ============================================================

create or replace function public.save_push_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    return;
  end if;

  if char_length(coalesce(p_token, '')) not between 20 and 4096 then
    raise exception 'Not a push token.';
  end if;

  insert into public.push_tokens (token, user_id, platform, updated_at)
  values (p_token, v_me,
          case when p_platform in ('android', 'ios', 'web') then p_platform else 'android' end,
          now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();

  -- Five phones at most: the one not seen longest goes.
  delete from public.push_tokens t
  where t.user_id = v_me
    and t.token not in (select k.token from public.push_tokens k
                        where k.user_id = v_me order by k.updated_at desc limit 5);
end;
$$;

-- Signing out: this phone stops getting your pushes.
create or replace function public.forget_push_token(p_token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_tokens where token = p_token and user_id = (select auth.uid())
$$;

-- The backend takes what's waiting to be sent, with each person's
-- phones. Taken for two minutes: two calls at once never send one twice.
create or replace function public.rider_help_claim_news(p_limit integer default 100)
returns table(id bigint, user_id uuid, request_id uuid, role text, kind text,
              title text, body text, quiet boolean, tokens text[])
language plpgsql
security definer
set search_path = ''
as $$
begin
  return query
  with picked as (
    select n.id from public.rider_help_news n
    where n.sent_at is null
      and n.tries < 3
      and n.created_at > now() - interval '30 minutes'
      and (n.claimed_at is null or n.claimed_at < now() - interval '2 minutes')
    order by n.id
    limit greatest(1, least(coalesce(p_limit, 100), 500))
    for update skip locked
  ),
  claimed as (
    update public.rider_help_news n
       set claimed_at = now(), tries = n.tries + 1
      from picked
     where n.id = picked.id
    returning n.id, n.user_id, n.request_id, n.role, n.kind, n.title, n.body, n.quiet
  )
  select c.id, c.user_id, c.request_id, c.role, c.kind, c.title, c.body, c.quiet,
         coalesce((select array_agg(t.token order by t.updated_at desc)
                   from public.push_tokens t where t.user_id = c.user_id), '{}'::text[])
  from claimed c
  order by c.id;
end;
$$;

create or replace function public.rider_help_news_sent(p_ids bigint[])
returns void
language sql
security definer
set search_path = ''
as $$
  update public.rider_help_news set sent_at = now() where id = any (p_ids)
$$;

-- Phones Firebase says are gone (the app was removed).
create or replace function public.forget_push_tokens(p_tokens text[])
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_tokens where token = any (p_tokens)
$$;

-- ============================================================
-- 10. WHO MAY CALL WHAT
-- ============================================================

revoke all on function
  public.rider_help_metres(double precision, double precision, double precision, double precision),
  public.rider_help_far(integer),
  public.rider_help_way(double precision, double precision, double precision, double precision),
  public.rider_help_cap(text),
  public.rider_help_name(uuid),
  public.rider_help_needs(text),
  public.rider_help_tell(uuid, uuid, text, text, text, text, boolean),
  public.rider_help_verified(uuid),
  public.rider_help_candidates(uuid),
  public.rider_help_alert(uuid, uuid[]),
  public.rider_help_reopen(uuid, text),
  public.rider_help_kick(),
  public.rider_help_tick(),
  public.rider_help_due(),
  public.rider_help_claim_news(integer),
  public.rider_help_news_sent(bigint[]),
  public.forget_push_tokens(text[]),
  public.rider_help_home(),
  public.set_help_others(boolean),
  public.start_ride(double precision, double precision),
  public.stop_ride(),
  public.move_rider_help(double precision, double precision),
  public.set_ride_position(double precision, double precision, bigint),
  public.ask_riders_for_help(text, text, double precision, double precision),
  public.send_back_rider_helper(uuid),
  public.finish_rider_help(uuid, text),
  public.offer_rider_help(uuid),
  public.decline_rider_help(uuid),
  public.release_rider_help(uuid),
  public.rider_help_here(uuid),
  public.send_rider_help_message(uuid, text),
  public.my_rider_help(),
  public.rider_help_for_me(),
  public.save_push_token(text, text),
  public.forget_push_token(text)
from public, anon, authenticated;

grant execute on function
  public.rider_help_home(),
  public.set_help_others(boolean),
  public.start_ride(double precision, double precision),
  public.stop_ride(),
  public.move_rider_help(double precision, double precision),
  public.set_ride_position(double precision, double precision, bigint),
  public.ask_riders_for_help(text, text, double precision, double precision),
  public.send_back_rider_helper(uuid),
  public.finish_rider_help(uuid, text),
  public.offer_rider_help(uuid),
  public.decline_rider_help(uuid),
  public.release_rider_help(uuid),
  public.rider_help_here(uuid),
  public.send_rider_help_message(uuid, text),
  public.my_rider_help(),
  public.rider_help_for_me(),
  public.save_push_token(text, text),
  public.forget_push_token(text)
to authenticated;

grant execute on function
  public.rider_help_claim_news(integer),
  public.rider_help_news_sent(bigint[]),
  public.forget_push_tokens(text[])
to service_role;

-- ============================================================
-- 11. THE MINUTE'S TICK
-- ============================================================

select cron.schedule(
  'rider-help',
  '* * * * *',
  $$ select public.rider_help_tick() where public.rider_help_due() $$
);

-- Every minute's run is logged; a week of it is plenty.
select cron.schedule(
  'rider-help-history',
  '41 3 * * *',
  $$ delete from cron.job_run_details
     where jobid in (select jobid from cron.job where jobname = 'rider-help')
       and end_time < now() - interval '7 days' $$
);

-- Check: both jobs, and the tables.
select jobname, schedule, active from cron.job where jobname like 'rider-help%';
