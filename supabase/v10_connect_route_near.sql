-- ============================================================
-- v10: Connect works two ways - Near you, and From -> To
-- ============================================================
--
-- Lokesh: Connect should work in two ways.
--   1. Near you: verified travellers in the same city as you.
--   2. From -> To (e.g. Hyderabad -> Araku): everyone going to Araku,
--      the ones also starting from Hyderabad first.
--
-- NEAR YOU IS BY CITY, NOT BY DISTANCE
-- Strangers are never shown how many km away someone is, or where they
-- are: that is how a stalker finds a woman travelling alone. "Near you"
-- matches the city: the city you are in now (the app sends only the
-- city's name, worked out on the phone, and only with location
-- permission) or, without it, your home city. A city you were in more
-- than 3 days ago no longer counts. Someone's current city is shown to
-- you only when it is your city too ("In Hyderabad now").
--
-- FROM -> TO
-- Where you start from is kept with where you're heading
-- (profiles.heading_origin; empty means your home city). With a
-- destination, everyone going there is listed, those starting from your
-- From city first ("Also from Hyderabad"), then soonest dates. With only
-- a From city, people setting off from it to anywhere.
--
-- Everything else stays: only Verified travellers, "Let others find
-- me", blocks, suspensions, All / own group, and the gender filter.
--
-- NEW NAMES, OLD ONES KEPT
-- The new search is connect_find() and the new heading setter is
-- set_heading_route(). connect_people() and set_heading() stay exactly
-- as they are for the app already on testers' phones (set_heading now
-- also clears the From city, so an old app never leaves a stale one).
-- connect_find() with no new arguments returns the same people in the
-- same order as connect_people(), plus three columns.

alter table public.profiles
  add column if not exists heading_origin text,
  add column if not exists current_city text,
  add column if not exists current_city_at timestamptz;

comment on column public.profiles.heading_origin is
  'Where this person starts the trip in heading_to; null = their home city. Set through set_heading_route().';
comment on column public.profiles.current_city is
  'Name of the city they are in now (city only, worked out on the phone, with location permission). Set through set_current_city(); counts for 3 days.';

-- ------------------------------------------------------------
-- Where you're heading, now with where you start from
-- ------------------------------------------------------------

create or replace function public.set_heading_route(
  p_place text,
  p_from date default null,
  p_until date default null,
  p_origin text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  me uuid := (select auth.uid());
  place text := nullif(btrim(regexp_replace(coalesce(p_place, ''), '\s+', ' ', 'g')), '');
  origin text := nullif(btrim(regexp_replace(coalesce(p_origin, ''), '\s+', ' ', 'g')), '');
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if public.am_i_suspended() then
    raise exception 'Your account is suspended.' using errcode = 'insufficient_privilege';
  end if;

  if place is not null then
    if char_length(place) < 2 or char_length(place) > 80 then
      raise exception 'Choose a place from the list.' using errcode = 'check_violation';
    end if;

    -- A place, not a phone number or a link.
    if place ~ '[0-9@/:]' then
      raise exception 'Choose a place from the list.' using errcode = 'check_violation';
    end if;

    if origin is not null and (char_length(origin) < 2 or char_length(origin) > 80 or origin ~ '[0-9@/:]') then
      raise exception 'Choose where you start from the list.' using errcode = 'check_violation';
    end if;

    if p_from is not null and p_until is not null and p_until < p_from then
      raise exception 'The trip ends before it starts.' using errcode = 'check_violation';
    end if;

    if coalesce(p_until, p_from) is not null and coalesce(p_until, p_from) < current_date then
      raise exception 'Those dates have passed.' using errcode = 'check_violation';
    end if;
  end if;

  update public.profiles
     set heading_to = place,
         heading_from = case when place is null then null else p_from end,
         heading_until = case when place is null then null else p_until end,
         heading_origin = case when place is null then null else origin end
   where id = me;
end;
$function$;

revoke all on function public.set_heading_route(text, date, date, text) from public, anon;
grant execute on function public.set_heading_route(text, date, date, text) to authenticated;

-- The installed app's setter: unchanged, except that it clears the From
-- city (empty = home city), since it can't set one.
create or replace function public.set_heading(p_place text, p_from date default null, p_until date default null)
returns void
language sql
security definer
set search_path to ''
as $function$
  select public.set_heading_route(p_place, p_from, p_until, null);
$function$;

-- ------------------------------------------------------------
-- The city you're in now (name only)
-- ------------------------------------------------------------

create or replace function public.set_current_city(p_city text)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  me uuid := (select auth.uid());
  city text := nullif(btrim(regexp_replace(coalesce(p_city, ''), '\s+', ' ', 'g')), '');
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if city is not null and (char_length(city) < 2 or char_length(city) > 80 or city ~ '[0-9@/:]') then
    raise exception 'That is not a city name.' using errcode = 'check_violation';
  end if;

  update public.profiles
     set current_city = city,
         current_city_at = case when city is null then null else now() end
   where id = me;
end;
$function$;

revoke all on function public.set_current_city(text) from public, anon;
grant execute on function public.set_current_city(text) to authenticated;

-- ------------------------------------------------------------
-- Connect: Near you, From -> To, or as before (connect_find)
-- ------------------------------------------------------------

create or replace function public.connect_find(
  p_place text default null,
  p_gender text default null,
  p_online_only boolean default false,
  p_limit integer default 60,
  p_from text default null,
  p_near boolean default false
)
returns table(
  id uuid, full_name text, profile_image_url text, home_city text, age integer,
  verified_gender text, heading_to text, heading_from date, heading_until date,
  online boolean, connection text,
  travelling_from text, in_city_now text, same_from boolean
)
language sql
stable security definer
set search_path to ''
as $function$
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
         -- Not sent: the app only filters by it.
         null::text,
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
      -- From -> To: everyone going there.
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
$function$;

revoke all on function public.connect_find(text, text, boolean, integer, text, boolean) from public, anon;
grant execute on function public.connect_find(text, text, boolean, integer, text, boolean) to authenticated;
