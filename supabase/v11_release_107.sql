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
