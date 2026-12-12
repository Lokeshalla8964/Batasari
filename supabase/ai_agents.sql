-- ============================================================
-- AI AGENTS (Lokesh, 12 Dec 2026)
-- ============================================================
--
-- "To handle these i need agent ... Doing everything and i only see for
-- the document verification only."
--
--  1. Messages agent (backend/messages-agent.js): website contact
--     messages and partner call-back requests. Replies by email itself;
--     only money, safety, legal, complaints and account deletion wait
--     for a person (they get "our team will reply within 24 hours").
--  2. Documents agent (backend/documents-agent.js): looks at each
--     partner document once and leaves a note for the person who
--     verifies it. It never verifies or rejects anything itself.
--  3. "If any that I want to check, notify me": whatever the agents
--     leave for a person is emailed to the admins at once, with a push
--     to their phones (backend/owner-notify.js), and told only once.
--
-- Run it after backend/messages-agent.js and documents-agent.js are
-- live. To stop them:
--   select cron.unschedule('agent-messages');
--   select cron.unschedule('agent-documents');

-- ------------------------------------------------------------
-- 1. What the messages agent did with each website message
-- ------------------------------------------------------------
-- contact_messages is staff-read only already (staff_can('website')).

alter table public.contact_messages
  add column if not exists agent_kind text,
  add column if not exists agent_note text,
  add column if not exists agent_reply text,
  add column if not exists agent_at timestamptz;

alter table public.contact_messages
  drop constraint if exists contact_messages_agent_kind_check;
alter table public.contact_messages
  add constraint contact_messages_agent_kind_check
  check (agent_kind is null or agent_kind in
    ('question', 'partner', 'offer', 'spam', 'person', 'deletion'));

-- Messages that came before the agent were answered by hand (Nils at
-- travellego.com, 12 Dec: Lokesh said yes and sent a note), so the
-- agent never writes to them.
update public.contact_messages
set agent_kind = 'person',
    agent_note = 'Came before the messages agent: answered by hand.',
    agent_at = now(),
    handled = true
where agent_kind is null;

-- ------------------------------------------------------------
-- 2. The documents agent's notes
-- ------------------------------------------------------------
-- A table of its own, not columns on partner_documents: partners can
-- read their own partner_documents rows, and the agent's notes are for
-- staff only.

create table if not exists public.partner_document_checks (
  document_id uuid primary key references public.partner_documents(id) on delete cascade,
  result text not null check (result in ('ok', 'check', 'problem')),
  note text not null,
  checked_at timestamptz not null default now()
);

alter table public.partner_document_checks enable row level security;

drop policy if exists partner_document_checks_staff_read on public.partner_document_checks;
create policy partner_document_checks_staff_read on public.partner_document_checks
  for select to authenticated using (public.staff_can('partners'));

revoke all on public.partner_document_checks from anon;
grant select on public.partner_document_checks to authenticated;

-- ------------------------------------------------------------
-- 2b. What Lokesh was already told about
-- ------------------------------------------------------------
-- One row per thing a notice went out for ('message:<id>',
-- 'callback:<ticket id>', 'doc:<document id>', 'limit:messages:<day>'),
-- so nothing is told twice. Only the backend reads it: no policies.

create table if not exists public.agent_notices (
  key text primary key,
  sent_at timestamptz not null default now()
);

alter table public.agent_notices enable row level security;
revoke all on public.agent_notices from anon, authenticated;

-- ------------------------------------------------------------
-- 3. Run only when there is work (so an idle 15 minutes costs nothing)
-- ------------------------------------------------------------
-- Work includes a notice that didn't go out yet.

create or replace function public.agent_messages_due()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
      select 1 from public.contact_messages c
      where c.handled = false
        and c.agent_kind is null
        and (c.agent_at is null or c.agent_at < now() - interval '10 minutes')
    )
    or exists (
      select 1 from public.support_tickets t
      where t.category = 'partner'
        and t.status = 'open'
        and not exists (select 1 from public.ticket_messages m where m.ticket_id = t.id)
    )
    or exists (
      select 1 from public.contact_messages c
      where c.handled = false
        and c.agent_kind in ('person', 'deletion')
        and not exists (select 1 from public.agent_notices n where n.key = 'message:' || c.id::text)
    )
    or exists (
      select 1 from public.support_tickets t
      where t.category = 'partner'
        and t.status = 'open'
        and t.created_at > now() - interval '14 days'
        and not exists (select 1 from public.agent_notices n where n.key = 'callback:' || t.id::text)
    );
$$;

create or replace function public.agent_documents_due()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
      select 1 from public.partner_documents d
      where d.status = 'pending'
        and not exists (select 1 from public.partner_document_checks k where k.document_id = d.id)
    )
    or exists (
      select 1 from public.partner_documents d
      join public.partner_document_checks k on k.document_id = d.id
      where d.status = 'pending'
        and not exists (select 1 from public.agent_notices n where n.key = 'doc:' || d.id::text)
    );
$$;

revoke all on function public.agent_messages_due() from public, anon, authenticated;
revoke all on function public.agent_documents_due() from public, anon, authenticated;

-- ------------------------------------------------------------
-- 4. assistant_call: the same function, two more paths
-- ------------------------------------------------------------
-- It only calls the backend paths it lists (v22), so the secret can't
-- be pointed anywhere else.

create or replace function public.assistant_call(p_path text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  -- Only these: nobody can point the secret anywhere else.
  if p_path not in ('/api/support/auto-resolve-cron', '/api/assistant/daily-report',
                    '/api/emails/welcome', '/api/emails/premium', '/api/emails/renew',
                    '/api/agents/messages', '/api/agents/documents') then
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

revoke all on function public.assistant_call(text) from public, anon, authenticated;

-- ------------------------------------------------------------
-- 5. Every 15 minutes, only when something is waiting
-- ------------------------------------------------------------

select cron.unschedule(jobid) from cron.job where jobname in ('agent-messages', 'agent-documents');

select cron.schedule(
  'agent-messages',
  '5,20,35,50 * * * *',
  $$ select public.assistant_call('/api/agents/messages') where public.agent_messages_due() $$
);

select cron.schedule(
  'agent-documents',
  '10,25,40,55 * * * *',
  $$ select public.assistant_call('/api/agents/documents') where public.agent_documents_due() $$
);

-- Check: the two new jobs and the new table.
select jobname, schedule, active from cron.job where jobname like 'agent-%'
union all
select 'table partner_document_checks', to_regclass('public.partner_document_checks')::text, true
union all
select 'table agent_notices', to_regclass('public.agent_notices')::text, true;
