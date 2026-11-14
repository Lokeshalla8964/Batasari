-- ============================================================
-- v22: THE ASSISTANT'S TIMERS (Lokesh, 14 Nov 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor, after v21. It is
-- safe to run again.
--
-- "Who will manage my user messages at any time ... and what it has
-- done it will note it down." Five things (the fifth from the security
-- check: the database's web calls are for the database only):
--
--   * A traveller writing back on a resolved or closed ticket reopens
--     it. The app already promises this ("Write below and it reopens
--     for the team") but supabase/ticket_reopen.sql was never run, so
--     until now such a reply sat unseen. The ticket assistant must not
--     run without it.
--   * One open ticket per person: a new ticket takes in the traveller's
--     other open ones, and today's duplicates are merged once.
--   * Every 15 minutes, if a ticket is waiting that the assistant may
--     answer, the database asks the backend to look
--     (/api/support/auto-resolve-cron, backend/support-auto.js).
--   * Every day at 9 PM IST the backend emails the admins what was done
--     automatically and what waits for a person
--     (/api/assistant/daily-report, backend/assistant-report.js).
--
-- Both calls carry the secret v21 made (vault: auto_verify_secret). To
-- stop them: select cron.unschedule('assistant-tickets');
--            select cron.unschedule('assistant-daily-report');

-- ============================================================
-- 1. REOPEN A TICKET WHEN THE TRAVELLER WRITES BACK
-- ============================================================

create or replace function public.reopen_ticket_on_user_reply()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  -- Staff replies and internal notes do not reopen anything: an agent
  -- adding a note to a closed ticket is filing, not reopening.
  if new.from_staff = true or new.internal = true then
    return new;
  end if;

  update public.support_tickets
  set status = 'open',
      updated_at = now()
  where id = new.ticket_id
    and status in ('resolved', 'closed');

  -- Reopened while another ticket of theirs is open: one ticket again.
  if found then
    perform public.merge_open_tickets(new.ticket_id);
  end if;

  return new;
end;
$$;

-- ============================================================
-- 1b. ONE OPEN TICKET PER PERSON (Lokesh, 14 Nov 2026)
-- ============================================================
--
-- "Don't create more tickets on one account - if issues are more, also
-- in one account only." A traveller who opens a new ticket while another
-- of theirs is open (or being worked on) gets one ticket: the new one,
-- with the earlier problem and its whole conversation moved in. The app
-- opens the ticket it just made, so they see everything there; staff see
-- one ticket per person. The older ticket is closed with a note saying
-- where it went. Staff and the server can still open more.

create or replace function public.merge_open_tickets(p_keep uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_keep public.support_tickets%rowtype;
  v_old public.support_tickets%rowtype;
  v_moved int := 0;
begin
  select * into v_keep from public.support_tickets where id = p_keep;
  if not found or v_keep.user_id is null then
    return 0;
  end if;

  for v_old in
    select * from public.support_tickets t
    where t.user_id = v_keep.user_id
      and t.id <> v_keep.id
      and t.status in ('open', 'in_progress')
    order by t.created_at
  loop
    -- The earlier problem, as the traveller's own message, at its time.
    insert into public.ticket_messages (ticket_id, author_id, body, from_staff, internal, created_at)
    values (v_keep.id, v_old.user_id,
            'Earlier ticket - ' || coalesce(v_old.subject, '') || E':\n' || coalesce(v_old.body, ''),
            false, false, v_old.created_at);

    -- Its conversation comes across.
    update public.ticket_messages set ticket_id = v_keep.id where ticket_id = v_old.id;

    -- Who was looking after it, the more urgent priority, a Safety
    -- category, "in progress" and the earliest reply-by time all stay.
    update public.support_tickets k
       set assigned_to = coalesce(v_old.assigned_to, k.assigned_to),
           priority = case
             when 'urgent' in (k.priority, v_old.priority) then 'urgent'
             when 'normal' in (k.priority, v_old.priority) then 'normal'
             else k.priority end,
           category = case
             when v_old.category in ('Safety', 'Emergency') then v_old.category
             else k.category end,
           status = case when v_old.status = 'in_progress' then 'in_progress' else k.status end,
           respond_by = least(k.respond_by, v_old.respond_by),
           updated_at = now()
     where k.id = v_keep.id;

    update public.support_tickets
       set status = 'closed', updated_at = now()
     where id = v_old.id;

    insert into public.ticket_messages (ticket_id, author_id, body, from_staff, internal)
    values (v_old.id, null,
            'Merged into this traveller''s newer ticket (' || v_keep.id || ') - one open ticket per person.',
            true, true);

    v_moved := v_moved + 1;
  end loop;

  return v_moved;
end;
$$;

create or replace function public.one_open_ticket_per_person()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Only a traveller's own ticket from the app: staff and the server
  -- (no signed-in traveller) may open more.
  if new.user_id is null or (select auth.uid()) is distinct from new.user_id then
    return new;
  end if;

  perform public.merge_open_tickets(new.id);
  return new;
end;
$$;

revoke all on function public.merge_open_tickets(uuid) from public, anon, authenticated;
revoke all on function public.one_open_ticket_per_person() from public, anon, authenticated;

drop trigger if exists one_open_ticket_per_person on public.support_tickets;
create trigger one_open_ticket_per_person
  after insert on public.support_tickets
  for each row execute function public.one_open_ticket_per_person();

drop trigger if exists reopen_ticket_on_user_reply_trg on public.ticket_messages;
create trigger reopen_ticket_on_user_reply_trg
  after insert on public.ticket_messages
  for each row execute function public.reopen_ticket_on_user_reply();

-- The duplicates already open today, once: each person keeps their
-- newest open ticket, with the others merged in.
select public.merge_open_tickets(t.id)
from (
  select distinct on (user_id) id, user_id
  from public.support_tickets
  where status in ('open', 'in_progress') and user_id is not null
  order by user_id, created_at desc
) t
where (select count(*) from public.support_tickets s
       where s.user_id = t.user_id and s.status in ('open', 'in_progress')) > 1;

-- ============================================================
-- 2. THE DATABASE CALLS THE BACKEND
-- ============================================================

create or replace function public.assistant_call(p_path text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  -- Only these two: nobody can point the secret anywhere else.
  if p_path not in ('/api/support/auto-resolve-cron', '/api/assistant/daily-report') then
    raise exception 'Unknown assistant path: %', p_path;
  end if;

  select s.decrypted_secret into v_secret
  from vault.decrypted_secrets s
  where s.name = 'auto_verify_secret'
  limit 1;

  if v_secret is null then
    return;
  end if;

  perform net.http_post(
    url := 'https://backend-nine-eta-47.vercel.app' || p_path,
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-auto-verify-secret', v_secret),
    timeout_milliseconds := 30000);
end;
$$;

-- A ticket the assistant may look at: open, not urgent, in a category it
-- answers, and nobody (not even the assistant) has written on it yet.
-- Keep the categories the same as ANSWERABLE in backend/support-auto.js.
create or replace function public.assistant_tickets_due()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.support_tickets t
    where t.status = 'open'
      and coalesce(t.priority, 'normal') <> 'urgent'
      and t.category in ('Other', 'Trips & squads')
      and not exists (select 1 from public.ticket_messages m where m.ticket_id = t.id)
  );
$$;

revoke all on function public.assistant_call(text) from public, anon, authenticated;
revoke all on function public.assistant_tickets_due() from public, anon, authenticated;

-- ============================================================
-- 3. THE TIMERS
-- ============================================================

create extension if not exists pg_cron with schema pg_catalog;
grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;

-- Every 15 minutes, only when a ticket is waiting for it.
select cron.schedule(
  'assistant-tickets',
  '*/15 * * * *',
  $$ select public.assistant_call('/api/support/auto-resolve-cron') where public.assistant_tickets_due() $$
);

-- 9 PM in India is 15:30 UTC.
select cron.schedule(
  'assistant-daily-report',
  '30 15 * * *',
  $$ select public.assistant_call('/api/assistant/daily-report') $$
);

-- ============================================================
-- 4. WEB CALLS ARE FOR THE DATABASE ONLY (security check, 14 Nov 2026)
-- ============================================================
--
-- pg_net came with rights for every visitor and signed-in user: to run
-- net.http_post and read its call log. The API doesn't expose the net
-- schema today, so nobody could reach them - but if it ever did, anyone
-- could make the database call any address, or read the secret header
-- for the second it's queued. Only the database's own functions (which
-- run as its owner) need them.

revoke all on all tables in schema net from anon, authenticated;
revoke all on all functions in schema net from anon, authenticated;
revoke usage on schema net from anon, authenticated;

-- Check: both jobs, and the reopen trigger.
select jobname, schedule, active from cron.job where jobname like 'assistant-%';
