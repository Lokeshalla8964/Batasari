-- ============================================================
-- v14: SECURITY REVIEW FIXES (Lokesh, 24 Oct 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- From the third security review (security-report-2026-10-24.md):
--
--   * L1: someone signed out could ask any member's gender by their ID.
--     Now only signed-in people can; staff checks are what need it.
--   * L4: ticking a stop off and on again said "reached ..." in the
--     squad chat every time. Now once per person per stop.
--   * L5: three throwaway accounts could hide any comment by reporting
--     it. Now only Verified members' reports count towards hiding it;
--     everyone's reports are still kept for the safety team.
--   * L6: someone who had asked by the link and was then invited could
--     join a plan that was already full.

-- ------------------------------------------------------------
-- L1: gender_of only for the signed in
-- ------------------------------------------------------------

-- Used by the staff verification rules; signed-out visitors never need
-- it. Signed-in travellers see gender on profiles anyway (privacy policy).
revoke all on function public.gender_of(uuid) from public, anon;
grant execute on function public.gender_of(uuid) to authenticated, service_role;

-- ------------------------------------------------------------
-- L4: "reached ..." once per person per stop
-- ------------------------------------------------------------

-- Whose arrival at a stop the squad has been told about. A tick can be
-- taken back and given again; the squad hears it once.
create table if not exists public.companion_trip_stop_told (
  stop_id uuid not null references public.companion_trip_stops (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  told_at timestamptz not null default now(),
  primary key (stop_id, user_id)
);

create index if not exists companion_trip_stop_told_user_idx
  on public.companion_trip_stop_told (user_id);

alter table public.companion_trip_stop_told enable row level security;
revoke all on public.companion_trip_stop_told from anon, authenticated;

-- As v13, with the squad told only the first time.
create or replace function public.set_stop_tick(p_stop uuid, p_on boolean, p_by_hand boolean default false)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_stop record;
  v_squad uuid;
  v_added integer;
begin
  select s.id, s.trip_id, s.activity, s.place_name, t.creator_id into v_stop
  from public.companion_trip_stops s
  join public.companion_trips t on t.id = s.trip_id
  where s.id = p_stop;

  if v_me is null or v_stop.id is null or not (
    v_stop.creator_id = v_me
    or exists (
      select 1 from public.companion_trip_requests r
      where r.trip_id = v_stop.trip_id and r.requester_id = v_me and r.status = 'accepted'
    )
  ) then
    raise exception 'Only people on this day out can tick its stops' using errcode = '42501';
  end if;

  if not p_on then
    delete from public.companion_trip_stop_ticks where stop_id = p_stop and user_id = v_me;
    return false;
  end if;

  insert into public.companion_trip_stop_ticks (stop_id, user_id, by_hand)
  values (p_stop, v_me, coalesce(p_by_hand, false))
  on conflict do nothing;

  get diagnostics v_added = row_count;

  -- Told before (the tick was taken back and given again): not again.
  if v_added > 0 then
    insert into public.companion_trip_stop_told (stop_id, user_id)
    values (p_stop, v_me)
    on conflict do nothing;

    get diagnostics v_added = row_count;
  end if;

  if v_added > 0 then
    select g.id into v_squad from public.trip_groups g where g.companion_trip_id = v_stop.trip_id;

    if v_squad is not null then
      insert into public.trip_group_messages (group_id, user_id, kind, body)
      values (v_squad, v_me, 'system', 'reached ' || coalesce(v_stop.place_name, v_stop.activity));
    end if;
  end if;

  return true;
end;
$$;

-- ------------------------------------------------------------
-- L5: only Verified members' reports hide a comment
-- ------------------------------------------------------------

-- As v12, but the three reports that hide a comment until staff look
-- must come from Verified members. Anyone's report is still kept, and
-- the app still opens a Safety ticket naming the comment.
create or replace function public.report_post_comment(p_comment uuid, p_reason text default null)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in to report' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.travel_post_comments
    where id = p_comment and user_id <> v_me
  ) then
    return false;
  end if;

  insert into public.travel_post_comment_reports (comment_id, user_id, reason)
  values (p_comment, v_me, nullif(left(btrim(coalesce(p_reason, '')), 500), ''))
  on conflict do nothing;

  if (
    select count(*)
    from public.travel_post_comment_reports r
    join public.profiles p on p.id = r.user_id
    where r.comment_id = p_comment and coalesce(p.is_verified, false)
  ) >= 3 then
    update public.travel_post_comments set hidden = true where id = p_comment;
  end if;

  return true;
end;
$$;

-- ------------------------------------------------------------
-- L6: a full plan is full, for an earlier request too
-- ------------------------------------------------------------

-- As v13, with the "full" check before an earlier, pending request is
-- accepted as well as before a new one.
create or replace function public.join_invited_plan(p_trip uuid, p_stops uuid[] default null)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_request uuid;
  v_total integer;
  v_filled integer;
begin
  if v_me is null or not exists (
    select 1 from public.companion_trip_invites i where i.trip_id = p_trip and i.invitee_id = v_me
  ) then
    raise exception 'Only someone invited can join this way' using errcode = '42501';
  end if;

  select spots_total, spots_filled into v_total, v_filled
  from public.companion_trips where id = p_trip
  for update;

  select r.id into v_request
  from public.companion_trip_requests r
  where r.trip_id = p_trip and r.requester_id = v_me and r.status in ('pending', 'accepted');

  if v_request is not null and exists (
    select 1 from public.companion_trip_requests where id = v_request and status = 'accepted'
  ) then
    return v_request;
  end if;

  if v_filled >= v_total then
    raise exception 'This plan is already full' using errcode = 'P0001';
  end if;

  if v_request is null then
    insert into public.companion_trip_requests (trip_id, requester_id, stop_ids)
    values (p_trip, v_me, p_stops)
    returning id into v_request;
  end if;

  update public.companion_trip_requests
  set status = 'accepted', responded_at = now()
  where id = v_request;

  update public.companion_trips
  set spots_filled = spots_filled + 1,
      status = case when spots_filled + 1 >= spots_total then 'full' else status end
  where id = p_trip;

  return v_request;
end;
$$;

revoke all on function public.set_stop_tick(uuid, boolean, boolean) from public, anon;
revoke all on function public.report_post_comment(uuid, text) from public, anon;
revoke all on function public.join_invited_plan(uuid, uuid[]) from public, anon;

grant execute on function public.set_stop_tick(uuid, boolean, boolean) to authenticated;
grant execute on function public.report_post_comment(uuid, text) to authenticated;
grant execute on function public.join_invited_plan(uuid, uuid[]) to authenticated;
