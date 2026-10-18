-- =====================================================================
-- v11 - Batasari 1.0.7: Lokesh's notebook list
-- Run once in the Supabase SQL Editor, BEFORE the 1.0.7 app goes out.
-- Safe to run again.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Item 1. Gender and languages at sign-up
-- ---------------------------------------------------------------------
-- Every account chooses a gender once - woman, man or unspecified
-- ("Prefer not to say") - and it is locked after that: only staff, the
-- SQL Editor or the backend can correct it, the same rule as the date
-- of birth (profiles_guard_dob). Languages already have a column.
-- Accounts verified before sign-up asked take the gender staff
-- confirmed with the tick.

alter table public.profiles drop constraint if exists profiles_gender_check;
alter table public.profiles
  add constraint profiles_gender_check
  check (gender is null or gender in ('woman', 'man', 'unspecified'));

comment on column public.profiles.gender is
  'Chosen once at sign-up: woman, man or unspecified (Prefer not to say). '
  'Shown on profile cards. Locked by profiles_guard_gender; staff can '
  'correct it.';

update public.profiles
   set gender = verified_gender
 where gender is null
   and verified_gender in ('woman', 'man');

create or replace function public.profiles_guard_gender()
returns trigger
language plpgsql
set search_path to ''
as $$
begin
  -- Only signed-in app users are held to it: the SQL Editor and the
  -- backend (no auth.uid()) and staff can correct a wrong one.
  if old.gender is not null
     and new.gender is distinct from old.gender
     and (select auth.uid()) is not null
     and not public.is_staff() then
    raise exception 'Your gender can''t be changed once saved. Ask support if it''s wrong.';
  end if;

  return new;
end;
$$;

drop trigger if exists profiles_guard_gender on public.profiles;
create trigger profiles_guard_gender
  before update of gender on public.profiles
  for each row execute function public.profiles_guard_gender();

-- A verified account's group is what staff confirmed - unspecified when
-- they confirmed none, the group Connect already uses - so give such
-- accounts that too (sign-up then shows it locked).
update public.profiles
   set gender = 'unspecified'
 where gender is null
   and coalesce(is_verified, false)
   and verified_gender is null;

-- ---------------------------------------------------------------------
-- Item 8. Connect by gender, and gender on every profile card
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-14:
--  * Men have no own group: they see and are seen in All. A man who had
--    chosen "own" goes back to All and can't choose it again.
--  * Women keep Women (a woman's first Connect starts there - the app
--    does that), and Prefer not to say keeps its own group.
--  * Every profile card shows gender: Female, Male or Prefer not to say.
--    For a verified traveller it is the group staff confirmed; for
--    anyone else, the one chosen at sign-up.

create or replace function public.shown_gender(
  p_verified_gender text,
  p_is_verified boolean,
  p_gender text
)
returns text
language sql
immutable
set search_path to ''
as $$
  select coalesce(
    p_verified_gender,
    case when coalesce(p_is_verified, false) then 'unspecified' end,
    case when p_gender in ('woman', 'man', 'unspecified') then p_gender end
  );
$$;

revoke execute on function public.shown_gender(text, boolean, text)
  from public, anon, authenticated;

update public.profiles
   set connect_mode = 'all'
 where verified_gender = 'man'
   and connect_mode = 'own';

create or replace function public.set_connect_mode(p_mode text)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if p_mode not in ('all', 'own') then
    raise exception 'Choose All, or your own group.' using errcode = 'check_violation';
  end if;

  if p_mode = 'own'
     and not coalesce((select is_verified from public.profiles where id = me), false) then
    raise exception 'Get the Verified tick to choose who sees you.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  -- Men have no own group (Lokesh, 2026-10-14).
  if p_mode = 'own'
     and (select verified_gender from public.profiles where id = me) = 'man' then
    raise exception 'Men see and are seen by everyone in Connect.'
      using errcode = 'check_violation', hint = 'no_men_group';
  end if;

  update public.profiles set connect_mode = p_mode where id = me;

  return p_mode;
end;
$$;

create or replace function public.connect_people(
  p_place text default null,
  p_gender text default null,
  p_online_only boolean default false,
  p_limit integer default 60
)
returns table (
  id uuid, full_name text, profile_image_url text, home_city text,
  age integer, verified_gender text, heading_to text, heading_from date,
  heading_until date, online boolean, connection text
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
           p.connect_mode
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  wanted as (
    -- "Goa, India" looks for Goa; % and _ are letters here, not wildcards.
    select nullif(
             replace(replace(replace(lower(btrim(split_part(coalesce(p_place, ''), ',', 1))),
               '\', '\\'), '%', '\%'), '_', '\_'),
             '') as place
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
         ), 'none')
  from people pe, me, wanted w
  where (p_gender is null
         or (p_gender in ('woman', 'man') and pe.verified_gender = p_gender)
         or (p_gender = 'unspecified' and pe.verified_gender is null))
    and (w.place is null or lower(pe.going) like '%' || w.place || '%')
    and (not coalesce(p_online_only, false) or (me.verified and coalesce(pe.is_online, false)))
    -- Without a place: people going somewhere, or online now.
    and (w.place is not null or pe.going is not null or (me.verified and coalesce(pe.is_online, false)))
  order by (me.verified and coalesce(pe.is_online, false)) desc,
           (pe.going is not null) desc,
           pe.heading_from asc nulls last,
           pe.last_seen_at desc nulls last
  limit least(greatest(coalesce(p_limit, 60), 1), 100);
$$;

create or replace function public.connect_find(
  p_place text default null,
  p_gender text default null,
  p_online_only boolean default false,
  p_limit integer default 60,
  p_from text default null,
  p_near boolean default false
)
returns table (
  id uuid, full_name text, profile_image_url text, home_city text,
  age integer, verified_gender text, heading_to text, heading_from date,
  heading_until date, online boolean, connection text, travelling_from text,
  in_city_now text, same_from boolean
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
           -- Near you: the city you're in now, else your home city.
           nullif(lower(btrim(split_part(coalesce(
             case when p.current_city_at > now() - interval '3 days' then p.current_city end,
             p.home_city, ''), ',', 1))), '') as near_key
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  wanted as (
    -- "Goa, India" looks for Goa; % and _ are letters here, not wildcards.
    select nullif(
             replace(replace(replace(lower(btrim(split_part(coalesce(p_place, ''), ',', 1))),
               '\', '\\'), '%', '\%'), '_', '\_'),
             '') as place,
           nullif(lower(btrim(split_part(coalesce(p_from, ''), ',', 1))), '') as from_key,
           coalesce(p_near, false) as near
  ),
  people as (
    select p.*,
           case when p.heading_to is not null
                 and coalesce(p.heading_until, p.heading_from, current_date) >= current_date
                then p.heading_to end as going,
           (p.last_seen_at > now() - interval '5 minutes') as is_online,
           coalesce(p.verified_gender, 'unspecified') as grp,
           nullif(btrim(coalesce(nullif(btrim(p.heading_origin), ''), p.home_city)), '') as origin,
           nullif(lower(btrim(split_part(coalesce(nullif(btrim(p.heading_origin), ''), p.home_city, ''), ',', 1))), '') as origin_key,
           case when p.current_city_at > now() - interval '3 days' then nullif(btrim(p.current_city), '') end as city_now,
           nullif(lower(btrim(split_part(coalesce(
             case when p.current_city_at > now() - interval '3 days' then p.current_city end,
             p.home_city, ''), ',', 1))), '') as near_key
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
         -- Where they start, only alongside where they're going.
         case when pe.going is not null then pe.origin end,
         -- Their city now, only when it's your city too.
         case when pe.city_now is not null and pe.near_key = me.near_key then pe.city_now end,
         (w.from_key is not null and pe.origin_key = w.from_key)
  from people pe, me, wanted w
  where (p_gender is null
         or (p_gender in ('woman', 'man') and pe.verified_gender = p_gender)
         or (p_gender = 'unspecified' and pe.verified_gender is null))
    and (not coalesce(p_online_only, false) or (me.verified and coalesce(pe.is_online, false)))
    and (
      -- From and To: everyone going there.
      (w.place is not null and lower(pe.going) like '%' || w.place || '%')
      -- From only: setting off from that city, to anywhere.
      or (w.place is null and w.from_key is not null
          and pe.going is not null and pe.origin_key = w.from_key)
      -- Near you: same city.
      or (w.place is null and w.from_key is null and w.near
          and me.near_key is not null and pe.near_key = me.near_key)
      -- As before: people going somewhere, or online now.
      or (w.place is null and w.from_key is null and not w.near
          and (pe.going is not null or (me.verified and coalesce(pe.is_online, false))))
    )
  order by (w.from_key is not null and pe.origin_key = w.from_key) desc,
           (me.verified and coalesce(pe.is_online, false)) desc,
           (pe.going is not null) desc,
           pe.heading_from asc nulls last,
           pe.last_seen_at desc nulls last
  limit least(greatest(coalesce(p_limit, 60), 1), 100);
$$;

-- my_connections gains a gender column, so it has to be made again.
drop function if exists public.my_connections();

create function public.my_connections()
returns table (
  id uuid, full_name text, profile_image_url text, home_city text,
  age integer, heading_to text, heading_from date, heading_until date,
  online boolean, connection text, since timestamp with time zone,
  gender text
)
language sql
stable
security definer
set search_path to ''
as $$
  with me as (
    select p.id,
           coalesce(p.is_verified, false) as verified,
           coalesce(p.verified_gender, 'unspecified') as grp
    from public.profiles p
    where p.id = (select auth.uid())
  )
  select o.id,
         nullif(btrim(o.full_name), ''),
         o.profile_image_url,
         nullif(btrim(o.home_city), ''),
         extract(year from age(o.date_of_birth))::int,
         case when o.heading_to is not null
               and coalesce(o.heading_until, o.heading_from, current_date) >= current_date
              then o.heading_to end,
         o.heading_from,
         o.heading_until,
         -- In their own group in Connect, only that group sees them online.
         me.verified
           and coalesce(o.last_seen_at > now() - interval '5 minutes', false)
           and (coalesce(o.connect_mode, 'all') = 'all'
                or coalesce(o.verified_gender, 'unspecified') = me.grp),
         case when c.status = 'accepted' then 'connected'
              when c.requester = me.id then 'sent'
              else 'received' end,
         coalesce(c.responded_at, c.created_at),
         -- Shown on every card (1.0.7).
         public.shown_gender(o.verified_gender, o.is_verified, o.gender)
  from public.connections c
  join me on me.id in (c.requester, c.addressee)
  join public.profiles o
    on o.id = case when c.requester = me.id then c.addressee else c.requester end
  where not public.is_blocked_between(me.id, o.id)
  order by coalesce(c.responded_at, c.created_at) desc;
$$;

revoke all on function public.my_connections() from public, anon;
grant execute on function public.my_connections() to authenticated;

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
    -- Shown on every profile card (1.0.7).
    'gender', public.shown_gender(p.verified_gender, p.is_verified, p.gender),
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

-- ---------------------------------------------------------------------
-- Item 2. The request pop-up, and "Not interested"
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-13: a waiting request (to connect, or to join a trip)
-- floats up as a card. Its menu has "Not interested": that request is
-- turned down, and for 30 days no requests of any kind from that person
-- reach you - quietly, so they aren't told. A connect request in those
-- days already looks "sent" to them and is dropped (connect_request).
-- A trip request in those days is kept but MUTED: it waits on their
-- side, the organiser never sees it or hears of it, and it doesn't use
-- up their 5 free waiting requests.

alter table public.connection_declines
  add column if not exists not_interested boolean not null default false;

comment on column public.connection_declines.not_interested is
  'Set by not_interested(): no requests of any kind from requester to '
  'addressee for 30 days from declined_at - connect requests are dropped, '
  'trip requests are muted.';

alter table public.companion_trip_requests
  add column if not exists muted boolean not null default false;

comment on column public.companion_trip_requests.muted is
  'The organiser chose Not interested in this requester in the 30 days '
  'before it was sent: hidden from the organiser and their notifications.';

create or replace function public.mute_not_interested_request()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  new.muted := exists (
    select 1
    from public.connection_declines d
    join public.companion_trips t on t.id = new.trip_id
    where d.requester = new.requester_id
      and d.addressee = t.creator_id
      and d.not_interested
      and d.declined_at > now() - interval '30 days'
  );
  return new;
end;
$$;

drop trigger if exists companion_request_quiet on public.companion_trip_requests;
create trigger companion_request_quiet
  before insert on public.companion_trip_requests
  for each row execute function public.mute_not_interested_request();

-- Organisers don't see muted requests; requesters still see their own.
drop policy if exists companion_trip_requests_select on public.companion_trip_requests;
create policy companion_trip_requests_select
  on public.companion_trip_requests
  for select
  to authenticated
  using (
    requester_id = (select auth.uid())
    or (not muted
        and trip_id in (select companion_trips.id
                          from public.companion_trips
                         where companion_trips.creator_id = (select auth.uid())))
  );

-- A muted request doesn't count against the 5 free waiting requests.
create or replace function public.enforce_free_request_limit()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  open_requests integer;
  tier text;
begin
  begin
    tier := public.user_tier(new.requester_id);
  exception when others then
    tier := 'free';
  end;

  if tier = 'premium' then
    return new;
  end if;

  select count(*) into open_requests
  from public.companion_trip_requests r
  where r.requester_id = new.requester_id
    and r.status = 'pending'
    and not r.muted;

  if open_requests >= 5 then
    raise exception 'You have 5 join requests waiting for an answer. Wait for one to be answered, or get Premium for unlimited requests.'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

create or replace function public.not_interested(
  p_other uuid,
  p_trip_request uuid default null
)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if p_other is null or p_other = me then
    raise exception 'Choose someone else.' using errcode = 'check_violation';
  end if;

  -- No requests of any kind from them for 30 days.
  insert into public.connection_declines (requester, addressee, declined_at, not_interested)
  values (p_other, me, now(), true)
  on conflict (requester, addressee)
  do update set declined_at = excluded.declined_at, not_interested = true;

  -- Their connect request: turned down quietly, as a decline is.
  delete from public.connections
   where requester = p_other
     and addressee = me
     and status = 'pending';

  -- The trip request on the card: declined, as Reject does.
  update public.companion_trip_requests r
     set status = 'declined', responded_at = now()
   where r.id = p_trip_request
     and r.requester_id = p_other
     and r.status = 'pending'
     and exists (select 1 from public.companion_trips t
                  where t.id = r.trip_id and t.creator_id = me);

  -- Anything else of theirs waiting on your trips: out of your sight.
  update public.companion_trip_requests r
     set muted = true
   where r.requester_id = p_other
     and r.status = 'pending'
     and exists (select 1 from public.companion_trips t
                  where t.id = r.trip_id and t.creator_id = me);

  return 'done';
end;
$$;

revoke all on function public.not_interested(uuid, uuid) from public, anon;
grant execute on function public.not_interested(uuid, uuid) to authenticated;

-- Everything waiting for the signed-in traveller's answer, newest
-- first, with what the card shows about the person. One call for the
-- pop-up.
create or replace function public.my_incoming_requests()
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  asks as (
    select 'connect'::text as kind, c.id as request_id, c.requester as user_id,
           c.created_at, null::uuid as trip_id, null::text as trip_what,
           null::date as trip_date, null::text as trip_category
    from public.connections c
    join me on c.addressee = me.id
    where c.status = 'pending'
    union all
    select 'trip', r.id, r.requester_id, r.created_at, t.id,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'Day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end,
           t.trip_date, t.category
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on t.creator_id = me.id
    where r.status = 'pending'
      and not r.muted
      and t.trip_date >= public.today_in_india()
  ),
  recent as (
    select a.*
    from asks a, me
    where not public.is_blocked_between(me.id, a.user_id)
      and not public.is_suspended(a.user_id)
    order by a.created_at desc
    limit 20
  )
  select coalesce(json_agg(json_build_object(
           'kind', a.kind,
           'request_id', a.request_id,
           'user_id', a.user_id,
           'at', a.created_at,
           'trip_id', a.trip_id,
           'trip', a.trip_what,
           'trip_date', a.trip_date,
           'trip_category', a.trip_category,
           'name', coalesce(nullif(btrim(o.full_name), ''), 'A traveller'),
           'photo', o.profile_image_url,
           'verified', coalesce(o.is_verified, false),
           'age', extract(year from age(o.date_of_birth))::int,
           'gender', public.shown_gender(o.verified_gender, o.is_verified, o.gender),
           'home_city', nullif(btrim(o.home_city), ''),
           'languages', nullif(btrim(o.languages), ''),
           'about', nullif(left(btrim(o.bio), 280), '')
         ) order by a.created_at desc), '[]'::json)
  from recent a
  join public.profiles o on o.id = a.user_id;
$$;

revoke all on function public.my_incoming_requests() from public, anon;
grant execute on function public.my_incoming_requests() to authenticated;

-- person_card shows gender too (every profile card, item 8).
create or replace function public.person_card(p_other uuid)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  linked as (
    select 1
    from me
    where me.id is not null
      and me.id <> p_other
      and not public.is_blocked_between(me.id, p_other)
      and (
        exists (
          select 1 from public.connections c
          where (c.requester = me.id and c.addressee = p_other)
             or (c.requester = p_other and c.addressee = me.id)
        )
        or exists (
          select 1
          from public.companion_trip_requests r
          join public.companion_trips t on t.id = r.trip_id
          where (t.creator_id = me.id and r.requester_id = p_other)
             or (t.creator_id = p_other and r.requester_id = me.id)
        )
        or exists (
          select 1
          from public.trip_group_members a
          join public.trip_group_members b on b.group_id = a.group_id
          where a.user_id = me.id and b.user_id = p_other
        )
      )
  )
  select json_build_object(
    'id', o.id,
    'name', coalesce(nullif(btrim(o.full_name), ''), 'A traveller'),
    'photo', o.profile_image_url,
    'verified', coalesce(o.is_verified, false),
    'age', extract(year from age(o.date_of_birth))::int,
    'gender', public.shown_gender(o.verified_gender, o.is_verified, o.gender),
    'home_city', nullif(btrim(o.home_city), ''),
    'languages', nullif(btrim(o.languages), ''),
    'about', nullif(left(btrim(o.bio), 280), ''),
    'interests', nullif(left(btrim(o.travel_interests), 160), ''),
    'heading_to', case when o.heading_to is not null
                        and coalesce(o.heading_until, o.heading_from, current_date) >= current_date
                       then o.heading_to end,
    'heading_from', o.heading_from,
    'heading_until', o.heading_until,
    'member_since', o.created_at,
    'trips', (select count(*) from public.companion_trips t where t.creator_id = o.id)
           + (select count(*) from public.companion_trip_requests r
              where r.requester_id = o.id and r.status = 'accepted')
  )
  from public.profiles o
  where o.id = p_other
    and exists (select 1 from linked);
$$;

-- A paused Verified tick (items 14 and 15, below) tells the traveller
-- here too, so its columns exist before my_updates reads them.
alter table public.profiles add column if not exists verified_paused_at timestamptz;
alter table public.profiles add column if not exists verified_pause_reason text;

-- Notifications: a muted request doesn't tell the organiser.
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
      ) x
    ), '[]'::json)
  );
$$;

-- ---------------------------------------------------------------------
-- Item 5B. Fun notifications, once a week
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-14: playful lines in the style of food-app nudges,
-- but ORIGINAL (never copied). At most one a week per person, to every
-- user who hasn't turned Fun reminders off in the app; English for
-- everyone plus Telugu-English or Hindi-English lines for people who
-- speak those (profiles.languages); a different line per person, never
-- the same line twice; built on real live trips (how many leave this
-- weekend, where people are heading). Only between 10 am and 8 pm India
-- time. The app asks with my_nudge() and shows the result.
--
-- Lines are data: edit, add or switch them off (active = false) here or
-- in the SQL Editor without an app update. Placeholders: {n} = open
-- trips leaving this coming weekend, {place} = where most upcoming trips
-- are going. A line that needs them is used only when they're real.

create table if not exists public.nudge_lines (
  id integer primary key,
  lang text not null check (lang in ('en', 'te', 'hi')),
  needs text not null default 'none' check (needs in ('none', 'trips', 'place')),
  title text not null check (char_length(title) <= 60),
  body text not null check (char_length(body) <= 140),
  active boolean not null default true
);

comment on table public.nudge_lines is
  'Fun weekly notifications (1.0.7 item 5). Original lines only. '
  '{n} = trips leaving this weekend, {place} = where most trips are going.';

create table if not exists public.nudge_sent (
  user_id uuid not null references public.profiles(id) on delete cascade,
  line_id integer not null references public.nudge_lines(id) on delete cascade,
  sent_at timestamptz not null default now(),
  primary key (user_id, line_id)
);

create index if not exists nudge_sent_recent on public.nudge_sent (user_id, sent_at desc);

alter table public.nudge_lines enable row level security;
alter table public.nudge_sent enable row level security;
-- No policies: only my_nudge() (security definer) reads and writes them.

insert into public.nudge_lines (id, lang, needs, title, body) values
  -- English
  (1,  'en', 'none',  'Your bag called', 'It says it has been in the cupboard too long. Find a weekend trip on Batasari.'),
  (2,  'en', 'none',  'Monday''s problem, Saturday''s fix', 'A short trip fixes most things. See who is heading out this weekend.'),
  (3,  'en', 'none',  'Plot twist: you, on a hill', 'Weekend trips leave every Friday. Yours could be one of them.'),
  (4,  'en', 'none',  'Swap the sofa for a sunrise', 'People near you are planning short trips. Take a look.'),
  (5,  'en', 'none',  'Less scrolling, more strolling', 'Find people going your way and go somewhere new.'),
  (6,  'en', 'none',  'Your camera roll needs a mountain', 'Or a waterfall. Or a fort. Weekend trips are waiting.'),
  (7,  'en', 'none',  'Chai tastes better at a view point', 'Plan a day out or a weekend away with people near you.'),
  (8,  'en', 'none',  'Weekend plans: loading...', 'Pick a place, see who is going, and ask to join.'),
  (9,  'en', 'none',  'The road is calling', 'Short trips, new people, shared costs. Open Batasari.'),
  (10, 'en', 'none',  'No passport needed', 'India has enough hills, beaches and temples for a lot of weekends.'),
  (11, 'en', 'none',  'Fun fact: weekends are 2 days long', 'That is enough for a trip. See what is leaving near you.'),
  (12, 'en', 'none',  'A plan, but no people?', 'Post your trip and let travellers going your way join you.'),
  (13, 'en', 'none',  'Split the bill, not the fun', 'Travel with others and share the cost per person.'),
  (14, 'en', 'none',  'Your city, but an adventure', 'Plan a day out: a food walk, a fort, a cafe hop.'),
  (15, 'en', 'trips', '{n} trips leave this weekend', 'One of them might have your name on it. Take a look.'),
  (16, 'en', 'trips', 'This weekend: {n} trips, 1 of you', 'See who is going and ask to join.'),
  (17, 'en', 'trips', '{n} groups are packing bags', 'Their trips leave this weekend. Want a seat?'),
  (18, 'en', 'trips', 'Weekend forecast: {n} trips', 'Chance of fun: very high. See them on Batasari.'),
  (19, 'en', 'trips', '{n} reasons not to stay home', 'That is how many trips leave this weekend.'),
  (20, 'en', 'place', 'Everyone is talking about {place}', 'More trips are heading there than anywhere else. See who is going.'),
  (21, 'en', 'place', '{place} is busy this month', 'Travellers are planning trips there. Join one, or post your own.'),
  (22, 'en', 'place', '{place} is on a lot of lists', 'See who is going and ask to join their trip.'),
  (23, 'en', 'place', '{place}, anyone?', 'People are planning trips there right now.'),
  -- Telugu in English letters
  (40, 'te', 'none',  'Weekend ki plan undha?', 'Lekapothe Batasari lo chudu, chala trips ready ga unnayi.'),
  (41, 'te', 'none',  'Intlo bore kodutundha?', 'Oka chinna trip veyyi. Daggara vallu plans chestunnaru.'),
  (42, 'te', 'none',  'Chalo, oka trip!', 'Kotha places, kotha friends, cost share. Batasari open chey.'),
  (43, 'te', 'none',  'Sofa ki rest ivvu', 'Ee weekend oka hill ki, oka waterfall ki vellu.'),
  (44, 'te', 'none',  'Gallery lo mountain miss ayyindi', 'Weekend trip plan chey, gallery fill chey.'),
  (45, 'te', 'none',  'Plan cheyyadam easy', 'Place choose chey, cost chudu, travellers tho vellu.'),
  (46, 'te', 'none',  'View point lo chai?', 'Day out plan chey. Mee city lone kotha spots unnayi.'),
  (47, 'te', 'none',  'Group lo trip, double fun', 'Cost share, ekkuva safety, inka manchi memories.'),
  (48, 'te', 'trips', '{n} trips ee weekend bayaluderutunnayi', 'Nuvvu kuda join avvochu. Okasari chudu.'),
  (49, 'te', 'trips', 'Ee Saturday free na?', '{n} trips ready ga unnayi. Oka seat teesuko.'),
  (50, 'te', 'place', 'Andaru {place} ki veltunnaru', 'Evaru veltunnaro chusi join avvu.'),
  (51, 'te', 'place', '{place} trending lo undhi', 'Ee month akkadiki chala trips unnayi.'),
  -- Hindi in English letters
  (70, 'hi', 'none',  'Weekend ka plan bana?', 'Nahi bana toh Batasari pe dekho, trips taiyaar hain.'),
  (71, 'hi', 'none',  'Ghar pe bore ho rahe ho?', 'Ek chhota sa trip karo. Aas-paas log plan kar rahe hain.'),
  (72, 'hi', 'none',  'Chalo, kahin chalte hain!', 'Nayi jagah, naye dost, kharcha share. Batasari kholo.'),
  (73, 'hi', 'none',  'Sofa ko chhutti do', 'Is weekend kisi pahaad ya jharne ki taraf chalo.'),
  (74, 'hi', 'none',  'Gallery mein pahaad ki kami hai', 'Weekend trip plan karo aur photos bharo.'),
  (75, 'hi', 'none',  'Plan banana aasaan hai', 'Jagah chuno, kharcha dekho, saathiyon ke saath jao.'),
  (76, 'hi', 'none',  'View point pe chai?', 'Day out plan karo. Apne shehar mein bhi nayi jagahein hain.'),
  (77, 'hi', 'none',  'Group mein trip, double mazaa', 'Kharcha share, safety zyada, yaadein behtar.'),
  (78, 'hi', 'trips', 'Is weekend {n} trips nikal rahe hain', 'Tum bhi join kar sakte ho. Ek baar dekho.'),
  (79, 'hi', 'trips', 'Is Saturday free ho?', '{n} trips taiyaar hain. Ek seat le lo.'),
  (80, 'hi', 'place', 'Sab {place} ja rahe hain', 'Kaun ja raha hai dekho aur join karo.'),
  (81, 'hi', 'place', '{place} ka craze chal raha hai', 'Is mahine wahan bahut trips ja rahe hain.')
on conflict (id) do update
  set lang = excluded.lang, needs = excluded.needs,
      title = excluded.title, body = excluded.body;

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
    and t.status = 'open';

  select t.destination into top_place
  from public.companion_trips t
  where t.trip_date between today and today + 21
    and t.status = 'open'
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

revoke all on function public.my_nudge() from public, anon;
grant execute on function public.my_nudge() to authenticated;

-- ---------------------------------------------------------------------
-- Item 17. "Going to <place>": locals
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-14: "Find people going" on a famous place opens who is
-- going there - posted trips, travellers heading there (connect_people)
-- and LOCALS: people whose home city is that city, or who said they are
-- in it now (in the last 3 days). Only what people chose to share -
-- never a live location. Same rules as Connect: verified, findable, not
-- blocked or suspended, and someone in their own group (Women, or Prefer
-- not to say) is shown only to that group.

create or replace function public.connect_locals(
  p_city text,
  p_limit integer default 40
)
returns table (
  id uuid, full_name text, profile_image_url text, home_city text,
  age integer, verified_gender text, heading_to text, heading_from date,
  heading_until date, online boolean, connection text
)
language sql
stable
security definer
set search_path to ''
as $$
  with me as (
    select p.id,
           coalesce(p.is_verified, false) as verified,
           coalesce(p.verified_gender, 'unspecified') as grp,
           p.connect_mode
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  wanted as (
    select nullif(lower(btrim(split_part(coalesce(p_city, ''), ',', 1))), '') as city
  ),
  people as (
    select p.*,
           case when p.heading_to is not null
                 and coalesce(p.heading_until, p.heading_from, current_date) >= current_date
                then p.heading_to end as going,
           (p.last_seen_at > now() - interval '5 minutes') as is_online
    from public.profiles p, me, wanted w
    where w.city is not null
      and p.id <> me.id
      and coalesce(p.is_verified, false)
      and p.searchable
      and not public.is_blocked_between(me.id, p.id)
      and not public.is_suspended(p.id)
      and (p.connect_mode = 'all'
           or (me.verified and coalesce(p.verified_gender, 'unspecified') = me.grp))
      and (me.connect_mode = 'all'
           or coalesce(p.verified_gender, 'unspecified') = me.grp)
      and (lower(btrim(split_part(coalesce(p.home_city, ''), ',', 1))) = w.city
           or (p.current_city_at > now() - interval '3 days'
               and lower(btrim(split_part(coalesce(p.current_city, ''), ',', 1))) = w.city))
  )
  select pe.id,
         nullif(btrim(pe.full_name), ''),
         pe.profile_image_url,
         nullif(btrim(pe.home_city), ''),
         extract(year from age(pe.date_of_birth))::int,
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
         ), 'none')
  from people pe, me
  order by (me.verified and coalesce(pe.is_online, false)) desc,
           pe.last_seen_at desc nulls last
  limit least(greatest(coalesce(p_limit, 40), 1), 100);
$$;

revoke all on function public.connect_locals(text, integer) from public, anon;
grant execute on function public.connect_locals(text, integer) to authenticated;

-- ---------------------------------------------------------------------
-- Item 19. More things to do on a day out
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-14: Plan a day out gets more activities - hangout
-- spots, parks and lakes, the gym, a morning ride or trek, go-karting,
-- an amusement or water park, bowling or gaming, local sightseeing, a
-- temple visit, a museum, a photo walk. The app shows them in groups
-- (Fun, Food, Chill, Active, Explore). The 8 old ones stay, so every
-- plan already posted is still allowed. Must match
-- CompanionTrip.activities in the app.
alter table public.companion_trips
  drop constraint if exists companion_trips_activity_check;

alter table public.companion_trips
  add constraint companion_trips_activity_check
  check (activity is null or activity = any (array[
    'Roam the city', 'Shopping', 'Movie', 'Food walk', 'Cafe hopping',
    'Sports', 'Event or concert',
    'Hangout spot', 'Park or lake', 'Gym', 'Morning ride or trek',
    'Go-karting', 'Amusement or water park', 'Bowling or gaming',
    'Local sightseeing', 'Temple visit', 'Museum', 'Photo walk',
    'Something else'
  ]));

-- ---------------------------------------------------------------------
-- Item 13. Dari: a Safety note on the third abusive message in a day
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-14: Dari answers abusive words with a sweet warning
-- (backend/dari-guard.js). On the third strong one in 24 hours, a
-- Safety note goes to the staff portal for a PERSON to decide - nothing
-- happens to the account automatically. Signed-in travellers only: the
-- backend checks the app's access token with Supabase before it counts
-- anything, so nobody can be counted in someone else's name.
--
-- safety_notes is the staff portal's Safety inbox (item 14 adds more
-- kinds). Staff read it and mark notes handled; nobody else sees it.
create table if not exists public.safety_notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null,
  detail text not null,
  status text not null default 'new',
  handled_by uuid references auth.users(id) on delete set null,
  handled_at timestamptz,
  staff_note text,
  created_at timestamptz not null default now()
);

alter table public.safety_notes drop constraint if exists safety_notes_kind_check;
alter table public.safety_notes add constraint safety_notes_kind_check
  check (kind = any (array['dari_abuse']));
alter table public.safety_notes drop constraint if exists safety_notes_status_check;
alter table public.safety_notes add constraint safety_notes_status_check
  check (status = any (array['new', 'handled']));
alter table public.safety_notes drop constraint if exists safety_notes_detail_check;
alter table public.safety_notes add constraint safety_notes_detail_check
  check (char_length(detail) <= 4000);
alter table public.safety_notes drop constraint if exists safety_notes_staff_note_check;
alter table public.safety_notes add constraint safety_notes_staff_note_check
  check (staff_note is null or char_length(staff_note) <= 1000);

create index if not exists safety_notes_new
  on public.safety_notes (created_at desc) where status = 'new';
create index if not exists safety_notes_user
  on public.safety_notes (user_id, created_at desc);

alter table public.safety_notes enable row level security;
revoke all on public.safety_notes from anon, authenticated;
grant select on public.safety_notes to authenticated;
grant update (status, handled_by, handled_at, staff_note)
  on public.safety_notes to authenticated;

drop policy if exists "Staff read safety notes" on public.safety_notes;
create policy "Staff read safety notes" on public.safety_notes
  for select to authenticated
  using ((select public.is_staff()));

-- Marked handled in their own name only.
drop policy if exists "Staff handle safety notes" on public.safety_notes;
create policy "Staff handle safety notes" on public.safety_notes
  for update to authenticated
  using ((select public.is_staff()))
  with check ((select public.is_staff())
              and (handled_by is null or handled_by = (select auth.uid())));

-- Each strong abusive message to Dari, kept two days: enough to count a
-- day and to show staff what was said. Only dari_abuse_seen() (and the
-- SQL Editor) touch it.
create table if not exists public.dari_abuse_log (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  excerpt text not null,
  created_at timestamptz not null default now()
);

create index if not exists dari_abuse_log_user
  on public.dari_abuse_log (user_id, created_at desc);

alter table public.dari_abuse_log enable row level security;
revoke all on public.dari_abuse_log from anon, authenticated;

-- Called by the backend (service role) for each strong abusive message
-- from a signed-in traveller. Returns how many in the last 24 hours.
create or replace function public.dari_abuse_seen(p_user uuid, p_excerpt text)
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare
  n integer;
begin
  if p_user is null then
    return 0;
  end if;

  delete from public.dari_abuse_log where created_at < now() - interval '2 days';

  select count(*) into n
  from public.dari_abuse_log
  where user_id = p_user and created_at > now() - interval '24 hours';

  -- Plenty to go on already, and a script can't grow the table.
  if n >= 20 then
    return n;
  end if;

  insert into public.dari_abuse_log (user_id, excerpt)
  values (p_user, left(coalesce(p_excerpt, ''), 300));
  n := n + 1;

  -- One note a day, from the third message.
  if n >= 3 and not exists (
    select 1 from public.safety_notes
    where user_id = p_user
      and kind = 'dari_abuse'
      and created_at > now() - interval '24 hours'
  ) then
    insert into public.safety_notes (user_id, kind, detail)
    select p_user, 'dari_abuse',
           'Abusive words to Dari, ' || n || ' times in 24 hours. Dari warned '
           || 'them each time. Nothing has been done to the account - a '
           || 'person decides.' || E'\n\n'
           || string_agg('- ' || l.excerpt, E'\n' order by l.created_at)
    from (
      select excerpt, created_at
      from public.dari_abuse_log
      where user_id = p_user and created_at > now() - interval '24 hours'
      order by created_at desc
      limit 5
    ) l;
  end if;

  return n;
end;
$function$;

revoke execute on function public.dari_abuse_seen(uuid, text) from public, anon, authenticated;
grant execute on function public.dari_abuse_seen(uuid, text) to service_role;

-- ---------------------------------------------------------------------
-- Items 14 and 15. The staff portal, and verification
-- ---------------------------------------------------------------------
-- Lokesh, 2026-10-14. The staff portal gets roles with limited access
-- (FIXED WORK: each person always does the same job), a staff agreement
-- signed with their typed name before they see anything, an activity
-- log, a Safety inbox, and counts for a dashboard and every tab. The
-- verification check is strict and by hand only.
--
-- Verification photos are now KEPT - the front and side photos from the
-- new face check - while the account exists, strongly protected: only
-- verifiers see them, through the backend, which logs every look;
-- women's photos only by women (the admin only while no woman on the
-- team can check them). A profile photo changed after verification is
-- checked against them. Three failed face checks in a day mean a 24-hour
-- wait and a Safety note.
--
-- Everything here is enforced by the database; the portal only asks.

-- ---- Roles: fixed work ------------------------------------------------
--   admin     everything
--   support   tickets (not Safety), website messages, feedback, partners
--   safety    the Safety inbox and Safety tickets, people (search and
--             suspend), reported chats, removing posts and places
--   verifier  verification photos and profile photo checks
alter table public.user_roles drop constraint if exists user_roles_role_check;
alter table public.user_roles add constraint user_roles_role_check
  check (role = any (array['admin', 'support', 'safety', 'verifier']));

-- ---- The staff agreement (item 15B) -------------------------------------
-- Before anything else, every staff member ticks each rule and types
-- their full name as their signature; the date and time are saved with
-- it. When the rules change, staff_agreement_version() goes up and
-- everyone signs again. The words are in admin/index.html (STAFF_RULES):
-- keep its rule ids the same as staff_agreement_rules().
create table if not exists public.staff_agreements (
  user_id uuid not null references auth.users(id) on delete cascade,
  version integer not null,
  full_name text not null,
  accepted text[] not null,
  signed_at timestamptz not null default now(),
  primary key (user_id, version)
);

alter table public.staff_agreements drop constraint if exists staff_agreements_full_name_check;
alter table public.staff_agreements add constraint staff_agreements_full_name_check
  check (char_length(btrim(full_name)) between 3 and 80);

alter table public.staff_agreements enable row level security;
revoke all on public.staff_agreements from anon, authenticated;
grant select on public.staff_agreements to authenticated;

create or replace function public.staff_agreement_version()
returns integer language sql immutable set search_path to '' as $$
  select 1;
$$;

create or replace function public.staff_agreement_rules()
returns text[] language sql immutable set search_path to '' as $$
  select array['secret', 'no-copies', 'need-to-know', 'official-channels',
               'women-photos', 'law', 'report-misuse'];
$$;

create or replace function public.staff_signed(p_user uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (
    select 1 from public.staff_agreements a
    where a.user_id = p_user and a.version = public.staff_agreement_version()
  );
$$;

-- Staff powers: on the team, signed in with their authenticator (aal2),
-- and the current agreement signed.
create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.user_roles ur where ur.user_id = (select auth.uid()))
     and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
     and public.staff_signed((select auth.uid()));
$$;

create or replace function public.admin_session()
returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin()
     and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
     and public.staff_signed((select auth.uid()));
$$;

drop policy if exists "Own agreement, or an admin" on public.staff_agreements;
create policy "Own agreement, or an admin" on public.staff_agreements
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.admin_session()));

-- The caller's role, while they have staff powers.
create or replace function public.staff_role()
returns text language sql stable security definer set search_path to '' as $$
  select ur.role from public.user_roles ur
  where ur.user_id = (select auth.uid()) and public.is_staff();
$$;

-- What each role may do (the list at the top of this section).
create or replace function public.staff_can(p_area text)
returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce(
    case public.staff_role()
      when 'admin' then true
      when 'support' then p_area in ('tickets', 'customers', 'website', 'feedback', 'partners')
      when 'safety' then p_area in ('safety', 'users', 'customers', 'moderation')
      when 'verifier' then p_area in ('verify')
      else false
    end, false);
$$;

-- Safety reports are the Safety team's tickets; the rest are support's.
create or replace function public.staff_can_ticket(p_category text)
returns boolean language sql stable security definer set search_path to '' as $$
  select case when lower(coalesce(p_category, '')) in ('safety', 'emergency')
              then public.staff_can('safety')
              else public.staff_can('tickets') end;
$$;

create or replace function public.staff_can_ticket_id(p_ticket uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce((select public.staff_can_ticket(t.category)
                   from public.support_tickets t where t.id = p_ticket), false);
$$;

-- A traveller's gender as staff confirmed it, else as they chose it.
create or replace function public.gender_of(p_user uuid)
returns text language sql stable security definer set search_path to '' as $$
  select coalesce(p.verified_gender, p.gender) from public.profiles p where p.id = p_user;
$$;

-- Lokesh, 2026-10-14: women's verification photos are checked only by
-- women - staff whose gender a teammate CONFIRMED (verified_gender), so
-- choosing "Female" at sign-up isn't enough. Until a woman who can check
-- them (a verifier or an admin, agreement signed) is on the team, the
-- admin checks them; every look is logged either way.
create or replace function public.woman_checks_photos()
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (
    select 1
    from public.user_roles ur
    join public.profiles p on p.id = ur.user_id
    where ur.role in ('verifier', 'admin')
      and p.verified_gender = 'woman'
      and public.staff_signed(ur.user_id)
  );
$$;

create or replace function public.staff_can_verify(p_gender text)
returns boolean language sql stable security definer set search_path to '' as $$
  select public.staff_can('verify')
     and (coalesce(p_gender, '') <> 'woman'
          or coalesce((select p.verified_gender from public.profiles p
                       where p.id = (select auth.uid())), '') = 'woman'
          or (public.staff_role() = 'admin' and not public.woman_checks_photos()));
$$;

-- The portal's first look, before the agreement is signed: am I on the
-- team, and what's missing. Null for anyone not on it.
create or replace function public.my_staff_status()
returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object(
    'role', ur.role,
    'available', ur.available,
    'aal', coalesce((select auth.jwt() ->> 'aal'), 'aal1'),
    'signed', public.staff_signed(ur.user_id),
    'version', public.staff_agreement_version(),
    'rules', to_jsonb(public.staff_agreement_rules())
  )
  from public.user_roles ur
  where ur.user_id = (select auth.uid());
$$;

create or replace function public.staff_sign_agreement(p_full_name text, p_accepted text[])
returns void language plpgsql security definer set search_path to '' as $$
declare
  v_me uuid := (select auth.uid());
begin
  if not exists (select 1 from public.user_roles where user_id = v_me) then
    raise exception 'Only people on the staff team sign this.' using errcode = '42501';
  end if;

  if coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2' then
    raise exception 'Sign in with your authenticator app first.' using errcode = '42501';
  end if;

  if char_length(btrim(coalesce(p_full_name, ''))) < 3 then
    raise exception 'Type your full name to sign.';
  end if;

  if not (public.staff_agreement_rules() <@ coalesce(p_accepted, '{}'::text[])) then
    raise exception 'Tick every rule to sign.';
  end if;

  insert into public.staff_agreements (user_id, version, full_name, accepted)
  values (v_me, public.staff_agreement_version(), left(btrim(p_full_name), 80),
          public.staff_agreement_rules())
  on conflict (user_id, version) do nothing;
end;
$$;

-- ---- The activity log (item 14.4) --------------------------------------
-- Who did what, and when: decisions, suspensions, ticket changes, looks
-- at photos and chats, team changes. Written only by the database and
-- the backend. Admins read everything; staff read their own.
create table if not exists public.staff_activity (
  id bigint generated always as identity primary key,
  staff_id uuid references auth.users(id) on delete set null,
  action text not null,
  target_user uuid references auth.users(id) on delete set null,
  target_id text,
  detail text,
  created_at timestamptz not null default now()
);

create index if not exists staff_activity_at on public.staff_activity (created_at desc);
create index if not exists staff_activity_staff on public.staff_activity (staff_id, created_at desc);

alter table public.staff_activity enable row level security;
revoke all on public.staff_activity from anon, authenticated;
grant select on public.staff_activity to authenticated;

drop policy if exists "Admins see all, staff their own" on public.staff_activity;
create policy "Admins see all, staff their own" on public.staff_activity
  for select to authenticated
  using ((select public.admin_session())
         or (staff_id = (select auth.uid()) and (select public.is_staff())));

-- People who no longer exist (an account being deleted) are left out
-- rather than breaking the action being logged.
create or replace function public.log_staff(
  p_staff uuid,
  p_action text,
  p_target_user uuid default null,
  p_target text default null,
  p_detail text default null
)
returns void language sql security definer set search_path to '' as $$
  insert into public.staff_activity (staff_id, action, target_user, target_id, detail)
  values (
    (select u.id from auth.users u where u.id = p_staff),
    left(p_action, 120),
    (select u.id from auth.users u where u.id = p_target_user),
    left(p_target, 80),
    left(p_detail, 500)
  );
$$;

revoke execute on function public.log_staff(uuid, text, uuid, text, text) from public, anon, authenticated;
grant execute on function public.log_staff(uuid, text, uuid, text, text) to service_role;

create or replace function public.activity_ticket_change()
returns trigger language plpgsql security definer set search_path to '' as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null or not exists (select 1 from public.user_roles where user_id = v_me) then
    return new;
  end if;

  if new.status is distinct from old.status then
    perform public.log_staff(v_me, 'ticket status: ' || new.status, new.user_id, new.id::text, new.subject);
  end if;

  if new.assigned_to is distinct from old.assigned_to then
    perform public.log_staff(v_me, 'ticket assigned', new.user_id, new.id::text,
      coalesce((select u.email from auth.users u where u.id = new.assigned_to), 'nobody'));
  end if;

  if new.priority is distinct from old.priority then
    perform public.log_staff(v_me, 'ticket priority: ' || new.priority, new.user_id, new.id::text, new.subject);
  end if;

  return new;
end;
$$;

drop trigger if exists activity_ticket_change on public.support_tickets;
create trigger activity_ticket_change
  after update on public.support_tickets
  for each row execute function public.activity_ticket_change();

create or replace function public.activity_ticket_message()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.from_staff and new.author_id is not null then
    perform public.log_staff(new.author_id,
      case when new.internal then 'ticket note' else 'ticket reply' end,
      (select t.user_id from public.support_tickets t where t.id = new.ticket_id),
      new.ticket_id::text, null);
  end if;
  return new;
end;
$$;

drop trigger if exists activity_ticket_message on public.ticket_messages;
create trigger activity_ticket_message
  after insert on public.ticket_messages
  for each row execute function public.activity_ticket_message();

create or replace function public.activity_verification()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.status is distinct from old.status and new.status in ('approved', 'rejected') then
    perform public.log_staff(coalesce(new.reviewed_by, (select auth.uid())),
      case when new.status = 'approved'
           then 'verified as ' || coalesce(new.gender, 'not stated')
           else 'verification rejected' end,
      new.user_id, new.id::text, new.note);
  end if;
  return new;
end;
$$;

drop trigger if exists activity_verification on public.verification_requests;
create trigger activity_verification
  after update on public.verification_requests
  for each row execute function public.activity_verification();

create or replace function public.activity_suspension()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if tg_op = 'INSERT' then
    perform public.log_staff(new.created_by, 'suspended', new.user_id, new.id::text,
      new.reason || case when new.ends_at is null then ' (until lifted)'
                         else ' (until ' || to_char(new.ends_at at time zone 'Asia/Kolkata', 'DD Mon YYYY HH24:MI') || ')' end);
  elsif new.lifted_at is not null and old.lifted_at is null then
    perform public.log_staff(new.lifted_by, 'suspension lifted', new.user_id, new.id::text, new.lift_note);
  end if;
  return new;
end;
$$;

drop trigger if exists activity_suspension on public.user_suspensions;
create trigger activity_suspension
  after insert or update on public.user_suspensions
  for each row execute function public.activity_suspension();

create or replace function public.activity_role()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if tg_op = 'INSERT' then
    perform public.log_staff((select auth.uid()), 'added to the team as ' || new.role, new.user_id);
  elsif tg_op = 'UPDATE' then
    if new.role is distinct from old.role then
      perform public.log_staff((select auth.uid()), 'role changed to ' || new.role, new.user_id);
    end if;
  else
    perform public.log_staff((select auth.uid()), 'removed from the team', old.user_id);
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists activity_role on public.user_roles;
create trigger activity_role
  after insert or update or delete on public.user_roles
  for each row execute function public.activity_role();

create or replace function public.activity_agreement()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  perform public.log_staff(new.user_id, 'signed the staff agreement (version ' || new.version || ')',
    new.user_id, null, new.full_name);
  return new;
end;
$$;

drop trigger if exists activity_agreement on public.staff_agreements;
create trigger activity_agreement
  after insert on public.staff_agreements
  for each row execute function public.activity_agreement();

create or replace function public.activity_chat_review()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  perform public.log_staff(new.staff_id, 'read a reported chat',
    (select t.user_id from public.support_tickets t where t.id = new.ticket_id),
    new.ticket_id::text, null);
  return new;
end;
$$;

drop trigger if exists activity_chat_review on public.chat_review_log;
create trigger activity_chat_review
  after insert on public.chat_review_log
  for each row execute function public.activity_chat_review();

create or replace function public.activity_safety_note()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.status is distinct from old.status then
    perform public.log_staff(coalesce(new.handled_by, (select auth.uid())),
      'safety note ' || new.status, new.user_id, new.id::text, new.staff_note);
  end if;
  return new;
end;
$$;

drop trigger if exists activity_safety_note on public.safety_notes;
create trigger activity_safety_note
  after update on public.safety_notes
  for each row execute function public.activity_safety_note();

-- ---- The Safety inbox (item 14.1) -------------------------------------
-- Safety reports (tickets), Dari's notes, failed face checks, and the
-- men's "I understand" records - for the Safety team.
alter table public.safety_notes drop constraint if exists safety_notes_kind_check;
alter table public.safety_notes add constraint safety_notes_kind_check
  check (kind = any (array['dari_abuse', 'face_check_fails']));

drop policy if exists "Staff read safety notes" on public.safety_notes;
create policy "Staff read safety notes" on public.safety_notes
  for select to authenticated
  using ((select public.staff_can('safety')));

drop policy if exists "Staff handle safety notes" on public.safety_notes;
create policy "Staff handle safety notes" on public.safety_notes
  for update to authenticated
  using ((select public.staff_can('safety')))
  with check ((select public.staff_can('safety'))
              and (handled_by is null or handled_by = (select auth.uid())));

drop policy if exists conduct_acks_select on public.conduct_acks;
create policy conduct_acks_select on public.conduct_acks
  for select to authenticated
  using (user_id = (select auth.uid()) or public.staff_can('safety'));

create or replace function public.staff_conduct_acks(p_limit integer default 50)
returns table (user_id uuid, full_name text, group_id uuid, group_name text, acked_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select a.user_id, p.full_name, a.group_id, g.name, a.acked_at
  from public.conduct_acks a
  left join public.profiles p on p.id = a.user_id
  left join public.trip_groups g on g.id = a.group_id
  where public.staff_can('safety')
  order by a.acked_at desc
  limit least(greatest(coalesce(p_limit, 50), 1), 200);
$$;

revoke execute on function public.staff_conduct_acks(integer) from public, anon;
grant execute on function public.staff_conduct_acks(integer) to authenticated;

-- ---- Pausing a Verified tick ---------------------------------------------
-- From a fake-profile report (Safety) or a profile photo that isn't the
-- verified person (verifiers). The traveller sees why, and a new face
-- check approved by staff gives the tick back.
alter table public.profiles add column if not exists verified_paused_at timestamptz;
alter table public.profiles add column if not exists verified_pause_reason text;
grant select (verified_paused_at, verified_pause_reason) on public.profiles to authenticated;

create or replace function public.staff_pause_verified(p_user uuid, p_reason text)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not (public.staff_can('safety') or public.staff_can('verify')) then
    raise exception 'Only the Safety team and verifiers can pause a Verified tick.' using errcode = '42501';
  end if;

  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'Say why - the traveller sees it.';
  end if;

  update public.profiles
     set is_verified = false,
         verified_paused_at = now(),
         verified_pause_reason = left(btrim(p_reason), 300)
   where id = p_user and coalesce(is_verified, false);

  if not found then
    raise exception 'This person isn''t verified.';
  end if;

  perform public.log_staff((select auth.uid()), 'paused the Verified tick', p_user, null,
    left(btrim(p_reason), 300));
end;
$$;

revoke execute on function public.staff_pause_verified(uuid, text) from public, anon;
grant execute on function public.staff_pause_verified(uuid, text) to authenticated;

-- An approval gives the tick back.
create or replace function public.apply_verification_decision()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.status is distinct from old.status then
    new.reviewed_at := now();

    if new.status = 'approved' then
      update public.profiles
      set is_verified = true,
          verified_gender = case
            when new.gender in ('woman', 'man') then new.gender
            else null
          end,
          verified_paused_at = null,
          verified_pause_reason = null
      where id = new.user_id;
    end if;
  end if;

  return new;
end;
$$;

-- ---- Verification photos: front and side, kept and protected ----------
-- The new face check sends a front photo (after a blink) and a side
-- photo (after a random turn left or right), with what the phone saw
-- (checks: blink, turn, depth). Staff tick a checklist to approve, saved
-- with the decision. Approved photos stay while the account exists, so a
-- new profile photo can be checked against them; rejected ones are
-- deleted at once (backend/verifications.js).
alter table public.verification_requests add column if not exists side_path text;
alter table public.verification_requests add column if not exists checks jsonb;
alter table public.verification_requests add column if not exists checklist jsonb;
grant select (side_path, checks, checklist) on public.verification_requests to authenticated;
grant insert (side_path, checks) on public.verification_requests to authenticated;

drop policy if exists verification_own_select on public.verification_requests;
create policy verification_own_select on public.verification_requests
  for select to authenticated
  using (user_id = (select auth.uid())
         or public.staff_can_verify(coalesce(gender, public.gender_of(user_id))));

drop policy if exists verification_staff_update on public.verification_requests;
create policy verification_staff_update on public.verification_requests
  for update to authenticated
  using (public.staff_can_verify(coalesce(gender, public.gender_of(user_id))));

-- Staff no longer read the photos straight from storage: the backend
-- hands a verifier links that last two minutes, and logs the look.
drop policy if exists verifications_read_own_or_staff on storage.objects;
drop policy if exists verifications_read_own on storage.objects;
create policy verifications_read_own on storage.objects
  for select to authenticated
  using (bucket_id = 'verifications'
         and (storage.foldername(name))[1] = ((select auth.uid()))::text);

-- ---- Failed face checks: three in a day mean a 24-hour wait -----------
create table if not exists public.face_check_failures (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  reason text,
  created_at timestamptz not null default now()
);

create index if not exists face_check_failures_user
  on public.face_check_failures (user_id, created_at desc);

alter table public.face_check_failures enable row level security;
revoke all on public.face_check_failures from anon, authenticated;

-- When the next face check is allowed: 24 hours after a failure that was
-- the third in 24 hours. Null means now.
create or replace function public.face_check_wait_until(p_user uuid)
returns timestamptz language sql stable security definer set search_path to '' as $$
  select max(f.created_at) + interval '24 hours'
  from public.face_check_failures f
  where f.user_id = p_user
    and f.created_at > now() - interval '24 hours'
    and (select count(*) from public.face_check_failures g
         where g.user_id = p_user
           and g.created_at > f.created_at - interval '24 hours'
           and g.created_at <= f.created_at) >= 3;
$$;

revoke execute on function public.face_check_wait_until(uuid) from public, anon, authenticated;
grant execute on function public.face_check_wait_until(uuid) to service_role;

create or replace function public.my_face_check_wait()
returns timestamptz language sql stable security definer set search_path to '' as $$
  select public.face_check_wait_until((select auth.uid()));
$$;

revoke execute on function public.my_face_check_wait() from public, anon;
grant execute on function public.my_face_check_wait() to authenticated;

-- The app reports a face check its fake-face checks failed (a photo, a
-- screen, no real depth). The third in 24 hours starts the wait and
-- sends one Safety note; nothing else happens to the account.
create or replace function public.face_check_failed(p_reason text default null)
returns timestamptz language plpgsql security definer set search_path to '' as $$
declare
  v_me uuid := (select auth.uid());
  v_wait timestamptz;
begin
  if v_me is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;

  v_wait := public.face_check_wait_until(v_me);
  if v_wait is not null then
    return v_wait;
  end if;

  insert into public.face_check_failures (user_id, reason)
  values (v_me, left(coalesce(p_reason, ''), 120));

  v_wait := public.face_check_wait_until(v_me);

  if v_wait is not null and not exists (
    select 1 from public.safety_notes n
    where n.user_id = v_me and n.kind = 'face_check_fails'
      and n.created_at > now() - interval '24 hours'
  ) then
    insert into public.safety_notes (user_id, kind, detail)
    select v_me, 'face_check_fails',
           'The face check failed 3 times in 24 hours - it looked like a photo, '
           || 'a screen or not a live face. They must wait 24 hours to try again. '
           || 'Nothing else has happened to the account - a person decides.'
           || E'\n\n'
           || string_agg('- ' || to_char(f.created_at at time zone 'Asia/Kolkata', 'DD Mon HH24:MI')
                         || ': ' || coalesce(nullif(f.reason, ''), 'failed'),
                         E'\n' order by f.created_at)
    from (
      select created_at, reason from public.face_check_failures
      where user_id = v_me and created_at > now() - interval '24 hours'
      order by created_at desc
      limit 5
    ) f;
  end if;

  return v_wait;
end;
$$;

revoke execute on function public.face_check_failed(text) from public, anon;
grant execute on function public.face_check_failed(text) to authenticated;

-- What a traveller can't set on their own request, and the wait.
create or replace function public.verification_insert_guard()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  -- The backend and the SQL Editor have no auth.uid() and are trusted.
  if (select auth.uid()) is null then
    return new;
  end if;

  new.status := 'pending';
  new.reviewed_by := null;
  new.reviewed_at := null;
  new.note := null;
  new.checklist := null;

  if split_part(coalesce(new.selfie_path, ''), '/', 1) <> new.user_id::text
     or (new.side_path is not null and split_part(new.side_path, '/', 1) <> new.user_id::text) then
    raise exception 'The photos must be your own.' using errcode = '42501';
  end if;

  if public.face_check_wait_until(new.user_id) is not null then
    raise exception 'face_check_wait'
      using hint = 'Three face checks failed in 24 hours. Try again later.';
  end if;

  return new;
end;
$$;

drop trigger if exists verification_insert_guard on public.verification_requests;
create trigger verification_insert_guard
  before insert on public.verification_requests
  for each row execute function public.verification_insert_guard();

-- ---- Profile photo checks (item 15A3) -----------------------------------
-- Any picture is fine as a profile photo (many women avoid face photos).
-- When a verified traveller changes theirs, a verifier checks it against
-- their verification photos: the same person, or no face at all, is
-- fine; someone else pauses the tick.
create table if not exists public.profile_photo_checks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  photo_url text not null,
  status text not null default 'pending',
  decided_by uuid references auth.users(id) on delete set null,
  decided_at timestamptz,
  note text,
  created_at timestamptz not null default now()
);

alter table public.profile_photo_checks drop constraint if exists profile_photo_checks_status_check;
alter table public.profile_photo_checks add constraint profile_photo_checks_status_check
  check (status = any (array['pending', 'same', 'not_same', 'replaced']));

create index if not exists profile_photo_checks_pending
  on public.profile_photo_checks (created_at) where status = 'pending';

alter table public.profile_photo_checks enable row level security;
revoke all on public.profile_photo_checks from anon, authenticated;
grant select on public.profile_photo_checks to authenticated;

drop policy if exists "Verifiers read photo checks" on public.profile_photo_checks;
create policy "Verifiers read photo checks" on public.profile_photo_checks
  for select to authenticated
  using (public.staff_can_verify(public.gender_of(user_id)));

create or replace function public.queue_profile_photo_check()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if coalesce(new.is_verified, false)
     and new.profile_image_url is distinct from old.profile_image_url
     and coalesce(new.profile_image_url, '') <> '' then
    update public.profile_photo_checks
       set status = 'replaced', decided_at = now()
     where user_id = new.id and status = 'pending';

    insert into public.profile_photo_checks (user_id, photo_url)
    values (new.id, new.profile_image_url);
  end if;

  return new;
end;
$$;

drop trigger if exists queue_profile_photo_check on public.profiles;
create trigger queue_profile_photo_check
  after update of profile_image_url on public.profiles
  for each row execute function public.queue_profile_photo_check();

create or replace function public.staff_photo_check_decide(p_check uuid, p_same boolean, p_note text default null)
returns text language plpgsql security definer set search_path to '' as $$
declare
  v_check public.profile_photo_checks%rowtype;
  v_note text := left(nullif(btrim(coalesce(p_note, '')), ''), 300);
begin
  select * into v_check from public.profile_photo_checks where id = p_check;

  if not found then
    raise exception 'That check no longer exists.';
  end if;

  if not public.staff_can_verify(public.gender_of(v_check.user_id)) then
    raise exception 'Only verifiers can decide this.' using errcode = '42501';
  end if;

  if v_check.status <> 'pending' then
    raise exception 'Someone has already decided this.';
  end if;

  update public.profile_photo_checks
     set status = case when p_same then 'same' else 'not_same' end,
         decided_by = (select auth.uid()),
         decided_at = now(),
         note = v_note
   where id = p_check;

  if not p_same then
    update public.profiles
       set is_verified = false,
           verified_paused_at = now(),
           verified_pause_reason = coalesce(v_note,
             'Your new profile photo doesn''t look like the person in your verification photos. '
             || 'Take a new face check to get the tick back.')
     where id = v_check.user_id and coalesce(is_verified, false);
  end if;

  perform public.log_staff((select auth.uid()),
    case when p_same then 'profile photo checked: fine'
         else 'profile photo checked: not the same person, tick paused' end,
    v_check.user_id, p_check::text, v_note);

  return case when p_same then 'same' else 'not_same' end;
end;
$$;

revoke execute on function public.staff_photo_check_decide(uuid, boolean, text) from public, anon;
grant execute on function public.staff_photo_check_decide(uuid, boolean, text) to authenticated;

-- ---- Limited access, by role (item 14.2) ------------------------------
drop policy if exists "read own or staff reads all" on public.support_tickets;
create policy "read own or staff reads all" on public.support_tickets
  for select to authenticated
  using ((select auth.uid()) = user_id or public.staff_can_ticket(category));

drop policy if exists "staff update tickets" on public.support_tickets;
create policy "staff update tickets" on public.support_tickets
  for update to authenticated
  using (public.staff_can_ticket(category))
  with check (public.staff_can_ticket(category));

drop policy if exists "read messages on visible tickets" on public.ticket_messages;
create policy "read messages on visible tickets" on public.ticket_messages
  for select to authenticated
  using (public.staff_can_ticket_id(ticket_id)
         or (internal = false and exists (
               select 1 from public.support_tickets t
               where t.id = ticket_messages.ticket_id
                 and t.user_id = (select auth.uid()))));

drop policy if exists "reply to own ticket or staff" on public.ticket_messages;
create policy "reply to own ticket or staff" on public.ticket_messages
  for insert to authenticated
  with check (author_id = (select auth.uid())
              and ((public.staff_can_ticket_id(ticket_id) and from_staff = true)
                   or (from_staff = false and internal = false and exists (
                         select 1 from public.support_tickets t
                         where t.id = ticket_messages.ticket_id
                           and t.user_id = (select auth.uid())))));

create or replace view public.ticket_customers as
  select id as user_id,
         full_name,
         email,
         public.user_tier(id) as tier
  from public.profiles p
  where public.staff_can('customers')
    and exists (select 1 from public.support_tickets t where t.user_id = p.id);

drop policy if exists contact_messages_staff_read on public.contact_messages;
create policy contact_messages_staff_read on public.contact_messages
  for select to authenticated
  using (public.staff_can('website'));

drop policy if exists contact_messages_staff_update on public.contact_messages;
create policy contact_messages_staff_update on public.contact_messages
  for update to authenticated
  using (public.staff_can('website'));

drop policy if exists app_feedback_staff_read on public.app_feedback;
create policy app_feedback_staff_read on public.app_feedback
  for select to authenticated
  using (public.staff_can('feedback'));

drop policy if exists app_feedback_staff_update on public.app_feedback;
create policy app_feedback_staff_update on public.app_feedback
  for update to authenticated
  using (public.staff_can('feedback'))
  with check (public.staff_can('feedback'));

create or replace function public.staff_feedback(p_limit integer default 100)
returns table (id uuid, user_id uuid, full_name text, email text, rating smallint,
               message text, platform text, handled boolean, created_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select f.id, f.user_id, p.full_name, coalesce(p.email, u.email),
         f.rating, f.message, f.platform, f.handled, f.created_at
  from public.app_feedback f
  left join public.profiles p on p.id = f.user_id
  left join auth.users u on u.id = f.user_id
  where public.staff_can('feedback')
  order by f.created_at desc
  limit least(greatest(coalesce(p_limit, 100), 1), 500);
$$;

drop policy if exists user_suspensions_staff_read on public.user_suspensions;
create policy user_suspensions_staff_read on public.user_suspensions
  for select to authenticated
  using (public.staff_can('users'));

drop policy if exists partners_select on public.partners;
create policy partners_select on public.partners
  for select to authenticated
  using (id = public.my_partner_id() or public.staff_can('partners'));

drop policy if exists partners_staff_all on public.partners;
create policy partners_staff_all on public.partners
  for all to authenticated
  using (public.staff_can('partners'))
  with check (public.staff_can('partners'));

drop policy if exists partner_documents_select on public.partner_documents;
create policy partner_documents_select on public.partner_documents
  for select to authenticated
  using (partner_id = public.my_partner_id() or public.staff_can('partners'));

drop policy if exists partner_documents_staff_all on public.partner_documents;
create policy partner_documents_staff_all on public.partner_documents
  for all to authenticated
  using (public.staff_can('partners'))
  with check (public.staff_can('partners'));

drop policy if exists partner_users_select on public.partner_users;
create policy partner_users_select on public.partner_users
  for select to authenticated
  using (partner_id = public.my_partner_id() or public.staff_can('partners'));

drop policy if exists partner_users_staff_all on public.partner_users;
create policy partner_users_staff_all on public.partner_users
  for all to authenticated
  using (public.staff_can('partners'))
  with check (public.staff_can('partners'));

drop policy if exists partner_invites_select on public.partner_invites;
create policy partner_invites_select on public.partner_invites
  for select to authenticated
  using (partner_id = public.my_partner_id()
         or public.staff_can('partners')
         or lower(email) = lower((select auth.jwt() ->> 'email')));

drop policy if exists partner_invites_staff_all on public.partner_invites;
create policy partner_invites_staff_all on public.partner_invites
  for all to authenticated
  using (public.staff_can('partners'))
  with check (public.staff_can('partners'));

create or replace function public.partner_set_status(p_partner_id uuid, p_status text, p_note text default null)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.staff_can('partners') then
    raise exception 'staff only';
  end if;

  if p_status not in ('pending', 'under_review', 'approved', 'rejected', 'suspended') then
    raise exception 'unknown status: %', p_status;
  end if;

  update public.partners
  set status      = p_status,
      status_note = p_note,
      approved_by = case when p_status = 'approved' then (select auth.uid()) else approved_by end,
      approved_at = case when p_status = 'approved' then now() else approved_at end,
      updated_at  = now()
  where id = p_partner_id;

  perform public.log_staff((select auth.uid()), 'partner ' || p_status, null, p_partner_id::text, p_note);
end;
$$;

create or replace function public.staff_find_users(p_query text default null)
returns table (user_id uuid, full_name text, email text, phone text,
               joined timestamptz, is_verified boolean, suspended boolean)
language sql stable security definer set search_path to '' as $$
  with q as (
    select
      coalesce(trim(p_query), '') as raw,
      replace(replace(coalesce(trim(p_query), ''), '%', ''), '_', '') as safe,
      regexp_replace(coalesce(p_query, ''), '\D', '', 'g') as digits
  )
  select u.id,
         p.full_name,
         coalesce(p.email, u.email),
         coalesce(p.phone, u.phone),
         u.created_at,
         coalesce(p.is_verified, false),
         exists (
           select 1 from public.user_suspensions s
           where s.user_id = u.id and s.lifted_at is null
             and (s.ends_at is null or s.ends_at > now())
         )
  from auth.users u
  left join public.profiles p on p.id = u.id
  cross join q
  where public.staff_can('users')
    and (
      q.raw = ''
      or u.id::text = q.raw
      or (length(q.safe) >= 2 and p.full_name ilike '%' || q.safe || '%')
      or (length(q.safe) >= 3 and coalesce(p.email, u.email) ilike '%' || q.safe || '%')
      or (length(q.digits) >= 4 and coalesce(p.phone, u.phone, '') like '%' || q.digits || '%')
    )
  order by u.created_at desc
  limit 30;
$$;

-- One person's page: what it showed before, plus their gender, a paused
-- tick, their "I understand" taps and Safety notes about them.
create or replace function public.staff_user_detail(p_user uuid)
returns jsonb language sql stable security definer set search_path to '' as $$
  select case when not public.staff_can('users') then null else jsonb_build_object(
    'user_id', u.id,
    'full_name', p.full_name,
    'email', coalesce(p.email, u.email),
    'phone', coalesce(p.phone, u.phone),
    'home_city', p.home_city,
    'age', case when p.date_of_birth is null then null
                else date_part('year', age(p.date_of_birth))::int end,
    'gender', coalesce(p.verified_gender, p.gender),
    'joined', u.created_at,
    'last_sign_in', u.last_sign_in_at,
    'is_verified', coalesce(p.is_verified, false),
    'verified_paused_at', p.verified_paused_at,
    'verified_pause_reason', p.verified_pause_reason,
    'tier', public.user_tier(u.id),
    'premium_until', (select max(s.expires_at) from public.subscriptions s where s.user_id = u.id),
    'staff_role', (select r.role from public.user_roles r where r.user_id = u.id),
    'suspended', exists (
      select 1 from public.user_suspensions s
      where s.user_id = u.id and s.lifted_at is null
        and (s.ends_at is null or s.ends_at > now())
    ),
    'counts', jsonb_build_object(
      'trips', (select count(*) from public.companion_trips t where t.creator_id = u.id),
      'requests', (select count(*) from public.companion_trip_requests r where r.requester_id = u.id),
      'posts', (select count(*) from public.travel_posts tp where tp.author_id = u.id),
      'squads', (select count(*) from public.trip_group_members m where m.user_id = u.id),
      'messages', (select count(*) from public.trip_group_messages gm where gm.user_id = u.id),
      'blocked_by', (select count(*) from public.user_blocks b where b.blocked_id = u.id),
      'reports', (select count(*) from public.support_tickets st
                  where st.category = 'Safety' and st.body ilike '%' || u.id::text || '%'),
      'tickets', (select count(*) from public.support_tickets st where st.user_id = u.id),
      'safety_notes', (select count(*) from public.safety_notes n where n.user_id = u.id)
    ),
    'understood', (
      select coalesce(jsonb_agg(jsonb_build_object('group', g.name, 'at', a.acked_at)
                                order by a.acked_at desc), '[]'::jsonb)
      from public.conduct_acks a
      left join public.trip_groups g on g.id = a.group_id
      where a.user_id = u.id
    ),
    'trips', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', t.id, 'city', t.city, 'destination', t.destination,
        'trip_date', t.trip_date, 'status', t.status,
        'spots_filled', t.spots_filled, 'spots_total', t.spots_total
      ) order by t.created_at desc), '[]'::jsonb)
      from (select * from public.companion_trips t0
            where t0.creator_id = u.id order by t0.created_at desc limit 10) t
    ),
    'payments', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'reference', b.reference, 'amount', b.amount, 'status', b.status,
        'created_at', b.created_at
      ) order by b.created_at desc), '[]'::jsonb)
      from (select * from public.bookings b0
            where b0.user_id = u.id order by b0.created_at desc limit 10) b
    ),
    'suspensions', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'reason', s.reason, 'ends_at', s.ends_at, 'created_at', s.created_at,
        'created_by', cb.email, 'lifted_at', s.lifted_at,
        'lifted_by', lb.email, 'lift_note', s.lift_note
      ) order by s.created_at desc), '[]'::jsonb)
      from public.user_suspensions s
      left join auth.users cb on cb.id = s.created_by
      left join auth.users lb on lb.id = s.lifted_by
      where s.user_id = u.id
    )
  ) end
  from auth.users u
  left join public.profiles p on p.id = u.id
  where u.id = p_user;
$$;

create or replace function public.staff_reported_chat(p_ticket uuid)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare
  v_chat uuid;
  v_result jsonb;
begin
  if not public.staff_can('safety') then
    raise exception 'Safety team only' using errcode = '42501';
  end if;

  v_chat := public.reported_chat_of(p_ticket);

  if v_chat is null then
    raise exception 'This report does not open a chat: it must be a Safety report sent from inside the chat by one of its members, in the last 90 days.'
      using errcode = '42501';
  end if;

  insert into public.chat_review_log (staff_id, group_id, ticket_id)
  values ((select auth.uid()), v_chat, p_ticket);

  select jsonb_build_object(
    'id', g.id,
    'name', g.name,
    'kind', g.kind,
    'messages', coalesce((
      select jsonb_agg(x order by at_ts)
        from (
          select m.created_at as at_ts,
                 jsonb_build_object(
                   'at', m.created_at,
                   'sender', coalesce(nullif(btrim(p.full_name), ''), 'Traveller'),
                   'sender_id', m.user_id,
                   'kind', m.kind,
                   'body', m.body,
                   'path', m.meta ->> 'path'
                 ) as x
            from public.trip_group_messages m
            left join public.profiles p on p.id = m.user_id
           where m.group_id = g.id
           order by m.created_at desc
           limit 300
        ) recent
    ), '[]'::jsonb)
  )
  into v_result
  from public.trip_groups g
  where g.id = v_chat;

  return v_result;
end;
$$;

-- Fixed work: Safety reports go to the Safety team, the rest to support;
-- the admin only when nobody in that team is on shift.
create or replace function public.pick_staff_for(p_category text, p_except uuid default null)
returns uuid language sql security definer set search_path to '' as $$
  select ur.user_id
  from public.user_roles ur
  where ur.available = true
    and ur.user_id is distinct from p_except
    and (ur.role = 'admin'
         or ur.role = case when lower(coalesce(p_category, '')) in ('safety', 'emergency')
                           then 'safety' else 'support' end)
  order by (ur.role = 'admin'),
           (select count(*) from public.support_tickets t
             where t.assigned_to = ur.user_id and t.status in ('open', 'in_progress')),
           random()
  limit 1;
$$;

revoke execute on function public.pick_staff_for(text, uuid) from public, anon, authenticated;

create or replace function public.auto_assign_ticket()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare
  chosen uuid;
begin
  -- Never override an assignment that was set deliberately.
  if new.assigned_to is not null then
    return new;
  end if;

  chosen := public.pick_staff_for(new.category);

  if chosen is not null then
    new.assigned_to := chosen;
    new.assigned_at := now();
  end if;

  return new;
end;
$$;

create or replace function public.admin_add_staff(p_email text, p_role text default 'support')
returns text language plpgsql security definer set search_path to '' as $$
declare
  v_email text := lower(btrim(p_email));
  v_user uuid;
begin
  if not public.admin_session() then
    raise exception 'Only an admin signed in with two-step can add staff.';
  end if;

  if p_role not in ('support', 'safety', 'verifier', 'admin') then
    raise exception 'Unknown role: %', p_role;
  end if;

  if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'That email address doesn''t look right.';
  end if;

  select id into v_user from auth.users where lower(email) = v_email limit 1;

  if v_user = (select auth.uid()) then
    raise exception 'You can''t change your own role.';
  end if;

  if v_user is not null then
    insert into public.user_roles (user_id, role, available)
    values (v_user, p_role, true)
    on conflict (user_id) do update set role = excluded.role;

    insert into public.staff_allowlist (email, role, added_at, claimed_at, claimed_by)
    values (v_email, p_role, now(), now(), v_user)
    on conflict (email) do update
      set role = excluded.role, claimed_at = now(), claimed_by = v_user;

    return 'added';
  end if;

  insert into public.staff_allowlist (email, role, added_at)
  values (v_email, p_role, now())
  on conflict (email) do update
    set role = excluded.role, claimed_at = null, claimed_by = null;

  return 'invited';
end;
$$;

create or replace function public.admin_remove_staff(p_user_id uuid)
returns void language plpgsql security definer set search_path to '' as $$
declare
  v_email text;
  v_ticket record;
begin
  if not public.admin_session() then
    raise exception 'Only an admin signed in with two-step can remove staff.';
  end if;

  if p_user_id = (select auth.uid()) then
    raise exception 'You can''t remove yourself.';
  end if;

  select lower(email) into v_email from auth.users where id = p_user_id;

  delete from public.user_roles where user_id = p_user_id;

  if v_email is not null then
    delete from public.staff_allowlist where email = v_email;
  end if;

  for v_ticket in
    select id, category from public.support_tickets
    where assigned_to = p_user_id and status in ('open', 'in_progress')
  loop
    update public.support_tickets
       set assigned_to = public.pick_staff_for(v_ticket.category, p_user_id),
           assigned_at = now()
     where id = v_ticket.id;
  end loop;
end;
$$;

-- The Team tab: who is on it, their job, and whether they've signed.
create or replace function public.staff_team()
returns table (user_id uuid, email text, full_name text, role text, available boolean,
               confirmed_gender text, signed_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select ur.user_id, u.email, p.full_name, ur.role, ur.available, p.verified_gender,
         (select a.signed_at from public.staff_agreements a
          where a.user_id = ur.user_id and a.version = public.staff_agreement_version())
  from public.user_roles ur
  join auth.users u on u.id = ur.user_id
  left join public.profiles p on p.id = ur.user_id
  where public.is_staff()
  order by ur.role, u.email;
$$;

revoke execute on function public.staff_team() from public, anon;
grant execute on function public.staff_team() to authenticated;

-- ---- Counts: the dashboard and the dots on every tab (items 14.3, 14a) --
-- Only what the caller's role may see. A man checking photos also hears
-- how many women's requests are waiting for a woman.
create or replace function public.staff_counts()
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  v_me uuid := (select auth.uid());
  v_role text := public.staff_role();
  v jsonb;
  v_today timestamptz := (date_trunc('day', now() at time zone 'Asia/Kolkata')) at time zone 'Asia/Kolkata';
begin
  if v_role is null then
    return null;
  end if;

  v := jsonb_build_object('role', v_role);

  if public.staff_can('tickets') or public.staff_can('safety') then
    v := v || jsonb_build_object(
      'tickets_open', (select count(*) from public.support_tickets t
                       where t.status in ('open', 'in_progress') and public.staff_can_ticket(t.category)),
      'tickets_mine', (select count(*) from public.support_tickets t
                       where t.assigned_to = v_me and t.status in ('open', 'in_progress')),
      'tickets_unassigned', (select count(*) from public.support_tickets t
                             where t.assigned_to is null and t.status in ('open', 'in_progress')
                               and public.staff_can_ticket(t.category)),
      'tickets_overdue', (select count(*) from public.support_tickets t
                          where t.status in ('open', 'in_progress')
                            and t.respond_by < now()
                            and public.staff_can_ticket(t.category)
                            and not exists (select 1 from public.ticket_messages m
                                            where m.ticket_id = t.id and m.from_staff and not m.internal)));
  end if;

  if public.staff_can('safety') then
    v := v || jsonb_build_object(
      'safety_reports', (select count(*) from public.support_tickets t
                         where lower(t.category) in ('safety', 'emergency')
                           and t.status in ('open', 'in_progress')),
      'safety_notes', (select count(*) from public.safety_notes n where n.status = 'new'));
  end if;

  if public.staff_can('verify') then
    v := v || jsonb_build_object(
      'verify_waiting', (select count(*) from public.verification_requests r
                         where r.status = 'pending'
                           and public.staff_can_verify(coalesce(r.gender, public.gender_of(r.user_id)))),
      'verify_for_women', (select count(*) from public.verification_requests r
                           where r.status = 'pending'
                             and not public.staff_can_verify(coalesce(r.gender, public.gender_of(r.user_id)))),
      'photo_checks', (select count(*) from public.profile_photo_checks c
                       where c.status = 'pending'
                         and public.staff_can_verify(public.gender_of(c.user_id))));
  end if;

  if public.staff_can('website') then
    v := v || jsonb_build_object('website_new',
      (select count(*) from public.contact_messages m where not coalesce(m.handled, false)));
  end if;

  if public.staff_can('feedback') then
    v := v || jsonb_build_object('feedback_new',
      (select count(*) from public.app_feedback f where not coalesce(f.handled, false)));
  end if;

  if public.staff_can('partners') then
    v := v || jsonb_build_object('partners_waiting',
      (select count(*) from public.partners p where p.status in ('pending', 'under_review')));
  end if;

  if v_role = 'admin' then
    v := v || jsonb_build_object(
      'problems_new', (select count(*) from public.bug_reports b where b.status = 'new'),
      'people_total', (select count(*) from auth.users),
      'people_today', (select count(*) from auth.users u where u.created_at >= v_today),
      'people_week', (select count(*) from auth.users u where u.created_at > now() - interval '7 days'),
      'verified_total', (select count(*) from public.profiles p where coalesce(p.is_verified, false)),
      'trips_open', (select count(*) from public.companion_trips t
                     where t.status = 'open' and t.trip_date >= (now() at time zone 'Asia/Kolkata')::date),
      'trips_week', (select count(*) from public.companion_trips t where t.created_at > now() - interval '7 days'),
      'premium_now', (select count(distinct s.user_id) from public.subscriptions s where s.expires_at > now()));
  end if;

  return v;
end;
$$;

revoke execute on function public.staff_counts() from public, anon;
grant execute on function public.staff_counts() to authenticated;

revoke execute on function public.my_staff_status() from public, anon;
grant execute on function public.my_staff_status() to authenticated;
revoke execute on function public.staff_sign_agreement(text, text[]) from public, anon;
grant execute on function public.staff_sign_agreement(text, text[]) to authenticated;
-- Whether someone signed is for the database and the backend only.
revoke execute on function public.staff_signed(uuid) from public, anon, authenticated;
grant execute on function public.staff_signed(uuid) to service_role;

-- ---- The portal's lists, with names (items 14 and 15) -----------------
-- Travellers' profiles are private to them (RLS), so a staff list that
-- needs a name or a profile photo comes from one of these, each limited
-- to the caller's job. (Reading profiles straight from the portal
-- returned nothing, so the Verifications tab couldn't show the profile
-- photo to compare with.)
create or replace function public.staff_verification_queue()
returns table (id uuid, user_id uuid, full_name text, profile_image_url text,
               gender text, code text, checks jsonb, has_side boolean, created_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select r.id, r.user_id, p.full_name, p.profile_image_url,
         coalesce(r.gender, public.gender_of(r.user_id)), r.code, r.checks,
         r.side_path is not null, r.created_at
  from public.verification_requests r
  left join public.profiles p on p.id = r.user_id
  where r.status = 'pending'
    and public.staff_can_verify(coalesce(r.gender, public.gender_of(r.user_id)))
  order by r.created_at
  limit 100;
$$;

create or replace function public.staff_photo_checks()
returns table (id uuid, user_id uuid, full_name text, photo_url text, created_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select c.id, c.user_id, p.full_name, c.photo_url, c.created_at
  from public.profile_photo_checks c
  left join public.profiles p on p.id = c.user_id
  where c.status = 'pending'
    and public.staff_can_verify(public.gender_of(c.user_id))
  order by c.created_at
  limit 100;
$$;

create or replace function public.staff_safety_notes(p_limit integer default 100)
returns table (id uuid, user_id uuid, full_name text, kind text, detail text, status text,
               handled_by uuid, handled_at timestamptz, staff_note text, created_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select n.id, n.user_id, p.full_name, n.kind, n.detail, n.status,
         n.handled_by, n.handled_at, n.staff_note, n.created_at
  from public.safety_notes n
  left join public.profiles p on p.id = n.user_id
  where public.staff_can('safety')
  order by (n.status = 'new') desc, n.created_at desc
  limit least(greatest(coalesce(p_limit, 100), 1), 300);
$$;

-- Admins see everyone's; staff their own.
create or replace function public.staff_activity_feed(p_limit integer default 200)
returns table (id bigint, staff_email text, action text, target_user uuid, target_name text,
               target_id text, detail text, created_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select a.id, su.email, a.action, a.target_user, tp.full_name, a.target_id, a.detail, a.created_at
  from public.staff_activity a
  left join auth.users su on su.id = a.staff_id
  left join public.profiles tp on tp.id = a.target_user
  where public.admin_session()
     or (a.staff_id = (select auth.uid()) and public.is_staff())
  order by a.created_at desc
  limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;

revoke execute on function public.staff_verification_queue() from public, anon;
grant execute on function public.staff_verification_queue() to authenticated;
revoke execute on function public.staff_photo_checks() from public, anon;
grant execute on function public.staff_photo_checks() to authenticated;
revoke execute on function public.staff_safety_notes(integer) from public, anon;
grant execute on function public.staff_safety_notes(integer) to authenticated;
revoke execute on function public.staff_activity_feed(integer) from public, anon;
grant execute on function public.staff_activity_feed(integer) to authenticated;


-- =====================================================================
-- Security review, 17 Oct 2026 (Lokesh chose: fix the medium and low
-- findings). Report: build/tmp/plans/security-report-2026-10-17.md.
-- =====================================================================

-- L1. A profile's email is always the account's own sign-in email. The
-- staff portal shows it and writes "reply by email" links with it, and
-- before this anyone could type any address there through the API -
-- someone else's included. Only a signed-in app user's own writes are
-- corrected; the backend and the SQL Editor (no auth.uid()) are left as
-- they are. Phone-only accounts get no email.
create or replace function public.profiles_email_from_auth()
returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if (select auth.uid()) is not null then
    new.email := (select u.email from auth.users u where u.id = new.id);
  end if;
  return new;
end;
$$;

revoke execute on function public.profiles_email_from_auth() from public, anon, authenticated;

drop trigger if exists profiles_email_from_auth on public.profiles;
create trigger profiles_email_from_auth
  before insert or update of email on public.profiles
  for each row execute function public.profiles_email_from_auth();

-- Every profile already matched its sign-in email on 17 Oct 2026; this
-- keeps it so if any changed before v11 runs.
update public.profiles p
set email = u.email
from auth.users u
where u.id = p.id and u.email is not null and p.email is distinct from u.email;

-- L5. "Is this person in that squad?" now answers only the squad's own
-- members and staff. It was a yes/no for anyone who knew both ids. The
-- expenses rule, its one user, always asks as a member; the backend and
-- the SQL Editor (no auth.uid()) still get the answer.
create or replace function public.is_user_in_group(p_group_id uuid, p_user_id uuid)
returns boolean
language sql stable security definer set search_path to '' as $$
  select ((select auth.uid()) is null
          or public.is_group_member(p_group_id)
          or public.is_staff())
     and exists (
       select 1 from public.trip_group_members m
       where m.group_id = p_group_id and m.user_id = p_user_id
     );
$$;
