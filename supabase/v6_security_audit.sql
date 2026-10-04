-- ============================================================
-- SECURITY AUDIT FIXES (release 6, October 2026)
-- ============================================================
--
-- From the security audit ("Batasari security audit" doc):
--
--   * C2  Starting a 1:1 chat needs Premium. open_direct_squad() never
--         checked, so a free account could call it directly and skip
--         the app's Premium screen. Reopening a chat that already
--         exists, and replying in it, stay free.
--   * C3  Verification selfies: images only, up to 8 MB, like every
--         other photo bucket. The bucket took any file of any size.
--   * C4  A traveller creating a ticket can no longer choose who it is
--         assigned to, its status or its date. They send subject,
--         body, category and whether it came from the chat; the
--         triggers set the rest.
--   * P1  Every staff power needs two-step sign-in. is_staff() let a
--         staff member without an authenticator in on an email code
--         alone. The staff portal enrols the authenticator before it
--         loads anything, so new staff are not locked out.
--   * P4  The profile insert permission no longer covers is_verified.
--   * P5  user_tier() answers only for the caller. It runs with the
--         caller's own rights, so the "read own subscription" rule
--         applies: asking about someone else returns 'free'. Functions
--         that need another person's tier (squad sizes, ticket
--         priority, squad_members, staff screens) run with raised
--         rights and still see it. Staff can read subscriptions, which
--         keeps the tier column of ticket_customers working.
--   * P5  The signed-out trip list (guest_open_trips) no longer hands
--         out each organiser's account ID. The first 8 characters are
--         their Batasari ID.
--   * P7  Signed-out visitors can no longer call helper functions they
--         never need. Signed-in access is unchanged.
--   * P8  The leftover tables of the old resume app (all empty) are
--         closed to the app. They are kept, not deleted.

begin;

-- ------------------------------------------------------------
-- C2: Premium to start a 1:1 chat
-- ------------------------------------------------------------

create or replace function public.open_direct_squad(p_other uuid)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  me uuid := (select auth.uid());
  existing uuid;
  created uuid;
begin
  if me is null then
    raise exception 'Sign in to send a message.' using errcode = 'insufficient_privilege';
  end if;

  if p_other is null or p_other = me then
    raise exception 'Choose someone else to message.' using errcode = 'check_violation';
  end if;

  if not exists (select 1 from auth.users u where u.id = p_other) then
    raise exception 'That traveller does not exist.' using errcode = 'no_data_found';
  end if;

  if public.is_blocked_between(me, p_other) then
    raise exception 'You can''t message this person.' using errcode = 'check_violation';
  end if;

  select g.id into existing
  from public.trip_groups g
  where g.kind = 'direct'
    and exists (select 1 from public.trip_group_members a where a.group_id = g.id and a.user_id = me)
    and exists (select 1 from public.trip_group_members b where b.group_id = g.id and b.user_id = p_other)
  limit 1;

  -- A chat that already exists opens for either person, whatever their
  -- plan: replying to someone who messaged you is always free.
  if existing is not null then
    return existing;
  end if;

  -- Starting a new one is Premium, the same rule the app's screens show.
  if public.user_tier(me) <> 'premium' then
    raise exception 'Starting a private chat is a Premium feature.' using errcode = 'insufficient_privilege';
  end if;

  insert into public.trip_groups (name, kind, is_public, join_method, max_members, owner_id)
  values ('Direct message', 'direct', false, 'request', 2, me)
  returning id into created;

  insert into public.trip_group_members (group_id, user_id, role)
  values (created, p_other, 'member')
  on conflict (group_id, user_id) do nothing;

  return created;
end;
$function$;

-- ------------------------------------------------------------
-- C3: verification selfies are images, up to 8 MB
-- ------------------------------------------------------------

update storage.buckets
set file_size_limit = 8388608,
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
where id = 'verifications';

-- ------------------------------------------------------------
-- C4: what a traveller may set on a new ticket
-- ------------------------------------------------------------

revoke insert on public.support_tickets from anon, authenticated;
grant insert (user_id, subject, body, category, escalated_from_chat)
  on public.support_tickets to authenticated;

-- ------------------------------------------------------------
-- P1: two-step sign-in for every staff power
-- ------------------------------------------------------------

create or replace function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  -- On the team AND this session has cleared the second factor. A
  -- staff member without an authenticator gets nothing until they
  -- enrol: the staff portal enrols them first, using only their own
  -- user_roles row, which "read own role" lets them see.
  select exists (
    select 1
    from public.user_roles ur
    where ur.user_id = (select auth.uid())
  )
  and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2';
$function$;

-- ------------------------------------------------------------
-- P4: nobody inserts their own profile already verified
-- ------------------------------------------------------------

revoke insert on public.profiles from anon, authenticated;
grant insert (
  id, full_name, email, phone, gender, date_of_birth, bio, occupation,
  home_city, destination, favourite_destination, languages,
  travel_budget, travel_interests, travel_pace, profile_image_url,
  upi_id, searchable, share_location, last_lat, last_lng,
  location_updated_at, created_at, updated_at
) on public.profiles to authenticated;

-- ------------------------------------------------------------
-- P5: user_tier answers only for the caller
-- ------------------------------------------------------------

alter function public.user_tier(uuid) security invoker;

do $policy$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'subscriptions'
      and policyname = 'staff read subscriptions'
  ) then
    create policy "staff read subscriptions"
      on public.subscriptions
      for select
      to authenticated
      using ((select public.is_staff()));
  end if;
end
$policy$;

-- ------------------------------------------------------------
-- P5: no account IDs in the signed-out trip list
-- ------------------------------------------------------------

create or replace function public.guest_open_trips(p_limit integer default 50)
returns json
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(json_agg(x order by x.trip_date), '[]'::json)
  from (
    select t.id, t.category, t.city, t.destination,
           t.trip_date, t.return_date, t.transport_cost, t.hotel_cost,
           t.spots_total, t.spots_filled, t.status, t.created_at,
           t.who_can_join, t.activity, t.start_time,
           nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), '') as creator_name,
           p.profile_image_url as creator_avatar,
           coalesce(p.is_verified, false) as creator_verified
    from public.companion_trips t
    left join public.profiles p on p.id = t.creator_id
    where t.status = 'open'
      and coalesce(t.return_date, t.trip_date) >= current_date
    order by t.trip_date
    limit greatest(1, least(p_limit, 100))
  ) x;
$function$;

-- ------------------------------------------------------------
-- P7: helpers signed-out visitors never need
-- ------------------------------------------------------------
-- Functions are executable by PUBLIC unless revoked, so access is
-- taken from PUBLIC and given back to signed-in users and the server.

revoke execute on function
  public.is_group_member(uuid),
  public.is_group_owner(uuid),
  public.is_user_in_group(uuid, uuid),
  public.my_partner_id(),
  public.my_partner_role()
from public, anon;

grant execute on function
  public.is_group_member(uuid),
  public.is_group_owner(uuid),
  public.is_user_in_group(uuid, uuid),
  public.my_partner_id(),
  public.my_partner_role()
to authenticated, service_role;

-- Trigger functions are never called directly; triggers still fire.
revoke execute on function
  public.travel_posts_guard(),
  public.chat_safety_notice(),
  public.secret_places_guard(),
  public.secret_place_reported()
from public, anon;

grant execute on function
  public.travel_posts_guard(),
  public.chat_safety_notice(),
  public.secret_places_guard(),
  public.secret_place_reported()
to authenticated, service_role;

-- ------------------------------------------------------------
-- P8: the old resume app's tables (empty) are closed to the app
-- ------------------------------------------------------------

revoke all on
  public.resumes,
  public.resume_bullets,
  public.job_descriptions,
  public.jd_requirements,
  public.tailoring_sessions,
  public.tailored_bullets
from anon, authenticated;

commit;
