-- ============================================================
-- VERIFIED TO CONNECT
-- ============================================================
--
-- Decided by Lokesh: anyone can browse, but only people with the
-- Verified tick (a live selfie with a code, approved by staff) can
-- connect with other people. That means:
--   * asking to join a trip            (companion_trip_requests)
--   * posting a trip, ride or day plan (companion_trips)
--   * being in any squad, club or chat (trip_group_members) - this
--     covers creating one (the owner is added as a member), joining
--     a public one, joining with an invite code, accepted trip
--     requests and starting a direct message (the other person must
--     be verified too)
--   * sending a message                (trip_group_messages, not the
--     automatic 'system' lines)
--
-- Women-only and men-only trips use the gender staff confirmed when
-- they approved the tick (profiles.verified_gender). People can state
-- their gender when they ask for the tick (verification_requests.
-- gender); staff check it against the selfie and approve. Users cannot
-- write verified_gender themselves: profiles updates are granted per
-- column and this column is not granted, so only the approval (or
-- staff/service role) changes it.
--
-- Every refusal carries a stable hint the app can switch on:
--   verification_required  - you need the Verified tick
--   other_not_verified     - the other person has no tick yet
--   women_only / men_only  - the trip's rule and your verified gender
--
-- Checks run as BEFORE INSERT triggers, so they also cover the
-- SECURITY DEFINER functions (join_group_by_code, open_direct_squad,
-- squad_from_accepted_request), which bypass row-level security.
-- Sessions without a signed-in user (service role, SQL editor) are
-- not checked. Rows that already exist are untouched.
-- ============================================================

alter table public.profiles
  add column if not exists verified_gender text
  check (verified_gender in ('woman', 'man'));

comment on column public.profiles.verified_gender is
  'Gender staff confirmed when approving the Verified tick (woman/man; null = not stated). Not writable by users. Used for women-only and men-only trips.';

alter table public.verification_requests
  add column if not exists gender text
  check (gender in ('woman', 'man', 'unspecified'));

comment on column public.verification_requests.gender is
  'Gender the person states when asking for the tick; staff confirm or correct it before approving.';

-- Approving a request now also records the confirmed gender.
create or replace function public.apply_verification_decision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status is distinct from old.status then
    new.reviewed_at := now();

    if new.status = 'approved' then
      update public.profiles
      set is_verified = true,
          verified_gender = case
            when new.gender in ('woman', 'man') then new.gender
            else null
          end
      where id = new.user_id;
    end if;
  end if;

  return new;
end;
$$;

-- Asking to join a trip.
create or replace function public.guard_trip_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  me_verified boolean;
  me_gender text;
  rule text;
begin
  if (select auth.uid()) is null then
    return new;
  end if;

  select p.is_verified, p.verified_gender
  into me_verified, me_gender
  from public.profiles p
  where p.id = new.requester_id;

  if not coalesce(me_verified, false) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  select t.who_can_join into rule
  from public.companion_trips t
  where t.id = new.trip_id;

  if rule = 'women_only' and me_gender is distinct from 'woman' then
    raise exception 'This trip is for verified women only.'
      using errcode = 'insufficient_privilege', hint = 'women_only';
  elsif rule = 'men_only' and me_gender is distinct from 'man' then
    raise exception 'This trip is for verified men only.'
      using errcode = 'insufficient_privilege', hint = 'men_only';
  end if;

  return new;
end;
$$;

-- Posting a trip, ride or day plan.
create or replace function public.guard_trip_post()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    return new;
  end if;

  if not coalesce((select p.is_verified from public.profiles p where p.id = new.creator_id), false) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  return new;
end;
$$;

-- Being added to any squad, club or chat.
create or replace function public.guard_group_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    return new;
  end if;

  if not coalesce((select p.is_verified from public.profiles p where p.id = new.user_id), false) then
    if new.user_id = (select auth.uid()) then
      raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
        using errcode = 'insufficient_privilege', hint = 'verification_required';
    else
      raise exception 'This traveller hasn''t got the Verified tick yet, so you can''t connect with them.'
        using errcode = 'insufficient_privilege', hint = 'other_not_verified';
    end if;
  end if;

  return new;
end;
$$;

-- Sending a message (the automatic 'system' lines are not people talking).
create or replace function public.guard_group_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null or new.kind = 'system' then
    return new;
  end if;

  if not coalesce((select p.is_verified from public.profiles p where p.id = new.user_id), false) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  return new;
end;
$$;

-- Trigger functions are not for calling directly.
revoke all on function public.guard_trip_request() from public, anon, authenticated;
revoke all on function public.guard_trip_post() from public, anon, authenticated;
revoke all on function public.guard_group_member() from public, anon, authenticated;
revoke all on function public.guard_group_message() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from pg_trigger where tgname = 'guard_trip_request'
                 and tgrelid = 'public.companion_trip_requests'::regclass) then
    create trigger guard_trip_request
      before insert on public.companion_trip_requests
      for each row execute function public.guard_trip_request();
  end if;

  if not exists (select 1 from pg_trigger where tgname = 'guard_trip_post'
                 and tgrelid = 'public.companion_trips'::regclass) then
    create trigger guard_trip_post
      before insert on public.companion_trips
      for each row execute function public.guard_trip_post();
  end if;

  if not exists (select 1 from pg_trigger where tgname = 'guard_group_member'
                 and tgrelid = 'public.trip_group_members'::regclass) then
    create trigger guard_group_member
      before insert on public.trip_group_members
      for each row execute function public.guard_group_member();
  end if;

  if not exists (select 1 from pg_trigger where tgname = 'guard_group_message'
                 and tgrelid = 'public.trip_group_messages'::regclass) then
    create trigger guard_group_message
      before insert on public.trip_group_messages
      for each row execute function public.guard_group_message();
  end if;
end;
$$;
