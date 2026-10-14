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
  -- Lines built on live trips come up more often.
  order by case when l.needs = 'none' then random() else random() * 0.6 end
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
