-- ============================================================
-- v9b: the small profile card on a request
-- ============================================================
--
-- When someone asks to connect or to join your trip, the app shows a
-- small card about them with Accept and Decline: photo, name, the
-- Verified tick, age, home city, the languages they speak, a few lines
-- about them, their interests, where they're heading and how many
-- trips they've done on Batasari.
--
-- Profiles are readable only by their owner, so the card comes from
-- this function. It answers only when the two of you already have
-- something between you - a connection or connection request (either
-- way), a trip request (either way) or a shared squad - and neither has
-- blocked the other; otherwise it returns null. It is not a way to read
-- anyone's profile.
--
-- Shown, as Privacy says: what people add to their profile, and age
-- (never the date of birth). Not shown: gender (Privacy promises it is
-- used only for women-only and men-only trips and Connect's own-group
-- mode), phone, email, location, UPI ID.

create or replace function public.person_card(p_other uuid)
returns json
language sql
stable security definer
set search_path to ''
as $function$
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
$function$;

revoke all on function public.person_card(uuid) from public, anon;
grant execute on function public.person_card(uuid) to authenticated;
