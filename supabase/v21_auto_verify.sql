-- ============================================================
-- v21: AUTOMATIC VERIFICATION (Lokesh, 14 Nov 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor, after v20. It is
-- safe to run again.
--
-- "Do the automatic checks - why again manual?" A Get verified request
-- now checks itself the moment the face check is sent: the database
-- calls the backend (backend/auto-verify.js), which asks Claude about
-- the two photos and then approves, rejects with the reason, or leaves
-- the request for staff. Staff look over every automatic result in the
-- portal and can pause a tick.
--
--   * verification_auto_checks: one row per request the check looked
--     at - the outcome, the reasons, Claude's answers. Only verifiers
--     can read it (women's only for women, as their photos are); the
--     traveller never sees it.
--   * claim_auto_check / finish_auto_check: the backend's two steps, so
--     one request is never checked twice at once, at most p_daily_limit
--     checks per person a day, and the decision and its record are
--     saved together. A rejection because it looked like a photo or a
--     screen counts as a failed face check (face_check_failures), as on
--     the phone: three in a day and the app waits 24 hours.
--   * Trigger verification_auto_check: after a request is sent, calls
--     the backend through pg_net with a secret made here and kept in the
--     vault. Nobody types or sees it; the backend reads it back with
--     auto_verify_secret(), which only the service key may call. If
--     anything fails, the request simply waits for staff, as before.
--   * staff_verification_queue also returns the automatic result, and
--     staff_auto_checks() lists the latest 50 for the portal.
--   * The activity log says "(automatic check)" on automatic decisions.
--
-- To stop the calls: drop trigger verification_auto_check on
-- public.verification_requests; - or set AUTO_VERIFY=off on the backend.

create extension if not exists pg_net with schema extensions;

-- The secret the database sends and the backend checks. Made once.
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'auto_verify_secret') then
    perform vault.create_secret(
      replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''),
      'auto_verify_secret',
      'Batasari: the database starting an automatic verification check (v21)');
  end if;
end;
$$;

-- ============================================================
-- THE RESULTS
-- ============================================================

create table if not exists public.verification_auto_checks (
  request_id uuid primary key references public.verification_requests(id) on delete cascade,
  user_id uuid not null,
  -- checking | approved | rejected | waiting | not needed
  outcome text not null,
  why text[] not null default '{}',
  verdict jsonb,
  model text,
  -- A check that couldn't finish (no credit, a timeout): the staff run
  -- may try it again.
  retry boolean not null default false,
  created_at timestamptz not null default now(),
  checked_at timestamptz not null default now()
);

create index if not exists verification_auto_checks_user
  on public.verification_auto_checks (user_id, created_at desc);

alter table public.verification_auto_checks enable row level security;

drop policy if exists "Verifiers read automatic checks" on public.verification_auto_checks;
create policy "Verifiers read automatic checks" on public.verification_auto_checks
  for select to authenticated
  using (public.staff_can_verify(public.gender_of(user_id)));

-- Written only by the functions below.
revoke insert, update, delete, truncate on public.verification_auto_checks from anon, authenticated;

-- ============================================================
-- THE BACKEND'S STEPS (service key only)
-- ============================================================

create or replace function public.auto_verify_secret()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select s.decrypted_secret from vault.decrypted_secrets s
  where s.name = 'auto_verify_secret'
  limit 1;
$$;

-- Starts a check: 'ok', or 'decided' (not waiting any more), 'busy'
-- (being checked, or checked already) or 'limit' (too many today; it
-- waits for staff, and the reason is saved).
create or replace function public.claim_auto_check(p_request uuid, p_daily_limit int default 3)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
  v_today int;
  v_limit int := greatest(coalesce(p_daily_limit, 3), 1);
  v_rows int;
begin
  select r.user_id into v_user
  from public.verification_requests r
  where r.id = p_request and r.status = 'pending';

  if v_user is null then
    return 'decided';
  end if;

  -- Checks that asked Claude (or are asking now) in the last 24 hours.
  select count(*) into v_today
  from public.verification_auto_checks a
  where a.user_id = v_user
    and a.request_id <> p_request
    and a.created_at > now() - interval '24 hours'
    and (a.verdict is not null or a.retry or a.outcome = 'checking');

  if v_today >= v_limit then
    insert into public.verification_auto_checks as a (request_id, user_id, outcome, why)
    values (p_request, v_user, 'waiting',
            array['more than ' || v_limit || ' automatic checks in a day'])
    on conflict (request_id) do update
       set outcome = 'waiting', why = excluded.why, retry = false, checked_at = now()
     where a.outcome <> 'checking';
    return 'limit';
  end if;

  insert into public.verification_auto_checks as a (request_id, user_id, outcome)
  values (p_request, v_user, 'checking')
  on conflict (request_id) do update
     set outcome = 'checking', why = '{}', verdict = null, retry = false, checked_at = now()
   where a.retry
      or (a.outcome = 'checking' and a.checked_at < now() - interval '2 minutes');

  get diagnostics v_rows = row_count;
  return case when v_rows > 0 then 'ok' else 'busy' end;
end;
$$;

-- Saves the result, and the decision with it, while the request is still
-- waiting. True when saved; false when someone on the team decided first.
create or replace function public.finish_auto_check(
  p_request uuid,
  p_outcome text,
  p_why text[],
  p_verdict jsonb,
  p_model text,
  p_retry boolean default false,
  p_note text default null,
  p_checklist jsonb default null,
  p_failed_face_check boolean default false)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req public.verification_requests%rowtype;
  v_wait timestamptz;
begin
  if p_outcome not in ('approved', 'rejected', 'waiting') then
    raise exception 'Unknown outcome: %', p_outcome;
  end if;

  select * into v_req from public.verification_requests where id = p_request for update;
  if not found then
    return false;
  end if;

  -- Decided by a person while Claude was looking: theirs stands.
  if v_req.status <> 'pending' then
    update public.verification_auto_checks
       set outcome = 'not needed', why = array['decided by staff first'],
           verdict = p_verdict, model = p_model, retry = false, checked_at = now()
     where request_id = p_request;
    return false;
  end if;

  update public.verification_auto_checks
     set outcome = p_outcome,
         why = coalesce(p_why, '{}'),
         verdict = p_verdict,
         model = p_model,
         retry = coalesce(p_retry, false) and p_outcome = 'waiting',
         checked_at = now()
   where request_id = p_request;

  if p_outcome = 'approved' then
    if p_checklist is null then
      raise exception 'An approval needs the checklist.';
    end if;

    -- The gender they chose; apply_verification_decision makes it the
    -- verified gender (women-only and men-only trips) with the tick.
    update public.verification_requests
       set status = 'approved',
           note = null,
           gender = case when v_req.gender in ('woman', 'man') then v_req.gender else 'unspecified' end,
           reviewed_by = null,
           checklist = p_checklist || jsonb_build_object('by', 'auto', 'model', p_model, 'at', now())
     where id = p_request;

  elsif p_outcome = 'rejected' then
    -- Rejected photos aren't kept; the backend deletes the files.
    update public.verification_requests
       set status = 'rejected',
           note = left(coalesce(nullif(btrim(p_note), ''),
             'Please take the face check again in good light, facing the camera.'), 300),
           reviewed_by = null,
           selfie_path = null,
           side_path = null
     where id = p_request;

    -- Looked like a photo or a screen: a failed face check, exactly as
    -- face_check_failed() records one from the phone.
    if coalesce(p_failed_face_check, false) then
      v_wait := public.face_check_wait_until(v_req.user_id);

      if v_wait is null then
        insert into public.face_check_failures (user_id, reason)
        values (v_req.user_id, 'automatic check: looked like a photo or a screen');

        v_wait := public.face_check_wait_until(v_req.user_id);

        if v_wait is not null and not exists (
          select 1 from public.safety_notes n
          where n.user_id = v_req.user_id and n.kind = 'face_check_fails'
            and n.created_at > now() - interval '24 hours'
        ) then
          insert into public.safety_notes (user_id, kind, detail)
          select v_req.user_id, 'face_check_fails',
                 'The face check failed 3 times in 24 hours - it looked like a photo, '
                 || 'a screen or not a live face. They must wait 24 hours to try again. '
                 || 'Nothing else has happened to the account - a person decides.'
                 || E'\n\n'
                 || string_agg('- ' || to_char(f.created_at at time zone 'Asia/Kolkata', 'DD Mon HH24:MI')
                               || ': ' || coalesce(nullif(f.reason, ''), 'failed'),
                               E'\n' order by f.created_at)
          from (
            select created_at, reason from public.face_check_failures
            where user_id = v_req.user_id and created_at > now() - interval '24 hours'
            order by created_at desc
            limit 5
          ) f;
        end if;
      end if;
    end if;
  end if;

  return true;
end;
$$;

-- Requests the staff run may check: never checked, or a check that
-- couldn't finish. Oldest first.
create or replace function public.auto_check_due(p_limit int default 3)
returns table(id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id
  from public.verification_requests r
  left join public.verification_auto_checks a on a.request_id = r.id
  where r.status = 'pending'
    and (a.request_id is null
         or a.retry
         or (a.outcome = 'checking' and a.checked_at < now() - interval '2 minutes'))
  order by r.created_at
  limit greatest(1, least(coalesce(p_limit, 3), 10));
$$;

revoke all on function public.auto_verify_secret() from public, anon, authenticated;
revoke all on function public.claim_auto_check(uuid, int) from public, anon, authenticated;
revoke all on function public.finish_auto_check(uuid, text, text[], jsonb, text, boolean, text, jsonb, boolean)
  from public, anon, authenticated;
revoke all on function public.auto_check_due(int) from public, anon, authenticated;

grant execute on function public.auto_verify_secret() to service_role;
grant execute on function public.claim_auto_check(uuid, int) to service_role;
grant execute on function public.finish_auto_check(uuid, text, text[], jsonb, text, boolean, text, jsonb, boolean)
  to service_role;
grant execute on function public.auto_check_due(int) to service_role;

-- ============================================================
-- THE DATABASE STARTS IT
-- ============================================================

create or replace function public.auto_verify_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  if new.status <> 'pending' then
    return new;
  end if;

  select s.decrypted_secret into v_secret
  from vault.decrypted_secrets s
  where s.name = 'auto_verify_secret'
  limit 1;

  if v_secret is null then
    return new;
  end if;

  -- Sent once this transaction is saved, so the backend finds the row.
  perform net.http_post(
    url := 'https://backend-nine-eta-47.vercel.app/api/verification/auto-check',
    body := jsonb_build_object('requestId', new.id),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-auto-verify-secret', v_secret),
    timeout_milliseconds := 30000);

  return new;
exception when others then
  -- Never stop a face check from being sent: staff see it as before.
  raise warning 'auto_verify_request: %', sqlerrm;
  return new;
end;
$$;

revoke all on function public.auto_verify_request() from public, anon, authenticated;

drop trigger if exists verification_auto_check on public.verification_requests;
create trigger verification_auto_check
  after insert on public.verification_requests
  for each row execute function public.auto_verify_request();

-- ============================================================
-- WHAT STAFF SEE
-- ============================================================

-- The queue, with the automatic result (null: not checked yet).
drop function if exists public.staff_verification_queue();
create function public.staff_verification_queue()
returns table(id uuid, user_id uuid, full_name text, profile_image_url text, gender text,
              code text, checks jsonb, has_side boolean, created_at timestamptz, auto_check jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.user_id, p.full_name, p.profile_image_url,
         coalesce(r.gender, public.gender_of(r.user_id)), r.code, r.checks,
         r.side_path is not null, r.created_at,
         (select jsonb_build_object('outcome', a.outcome, 'why', a.why, 'verdict', a.verdict,
                                    'retry', a.retry, 'at', a.checked_at)
          from public.verification_auto_checks a
          where a.request_id = r.id)
  from public.verification_requests r
  left join public.profiles p on p.id = r.user_id
  where r.status = 'pending'
    and public.staff_can_verify(coalesce(r.gender, public.gender_of(r.user_id)))
  order by r.created_at
  limit 100;
$$;

revoke all on function public.staff_verification_queue() from public, anon;
grant execute on function public.staff_verification_queue() to authenticated;

-- The latest automatic results, for staff to look over.
create or replace function public.staff_auto_checks()
returns table(id uuid, user_id uuid, full_name text, gender text, status text, note text,
              outcome text, why text[], verdict jsonb, checked_at timestamptz,
              created_at timestamptz, reviewed_at timestamptz, is_verified boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.user_id, p.full_name, coalesce(r.gender, public.gender_of(r.user_id)),
         r.status, r.note, a.outcome, a.why, a.verdict, a.checked_at,
         r.created_at, r.reviewed_at, coalesce(p.is_verified, false)
  from public.verification_auto_checks a
  join public.verification_requests r on r.id = a.request_id
  left join public.profiles p on p.id = r.user_id
  where public.staff_can_verify(coalesce(r.gender, public.gender_of(r.user_id)))
  order by a.created_at desc
  limit 50;
$$;

revoke all on function public.staff_auto_checks() from public, anon;
grant execute on function public.staff_auto_checks() to authenticated;

-- The activity log says when a decision was the automatic check's.
create or replace function public.activity_verification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_auto boolean;
begin
  if new.status is distinct from old.status and new.status in ('approved', 'rejected') then
    v_auto := new.reviewed_by is null and exists (
      select 1 from public.verification_auto_checks a
      where a.request_id = new.id and a.outcome = new.status);

    perform public.log_staff(coalesce(new.reviewed_by, (select auth.uid())),
      case when new.status = 'approved'
           then 'verified as ' || coalesce(new.gender, 'not stated')
           else 'verification rejected' end
      || case when v_auto then ' (automatic check)' else '' end,
      new.user_id, new.id::text, new.note);
  end if;
  return new;
end;
$$;

notify pgrst, 'reload schema';
