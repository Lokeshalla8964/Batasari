-- Emails to travellers (Lokesh, 11 Dec 2026):
--  - a welcome email to every new sign-up: get verified, get 1 month of
--    Premium free (verified_free_month.sql). Only people who join from
--    now on: "already sent persons no need, only new one".
--  - every 2 weeks, Premium "only Rs 9 for 1 month" to everyone without
--    Premium.
--  - (12 Dec 2026) once, a week before someone's Premium ends: what
--    pauses, that nothing is deleted, and how to renew.
-- backend/user-emails.js writes them and sends them through Resend.
-- Every email has an unsubscribe link; anyone who uses it gets neither
-- again. Resend's free plan sends 100 a day, and sign-in codes go
-- through it too, so the backend sends at most 40 of these a day.
--
-- This file only makes the tables and the lists. Nothing is sent until
-- user_emails_schedule.sql runs.

begin;

-- What was sent, so nobody gets the welcome twice or Premium more
-- often than every 14 days.
create table if not exists public.user_emails (
  id bigserial primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('welcome', 'premium', 'renew')),
  sent_at timestamptz not null default now()
);

create index if not exists user_emails_user_kind
  on public.user_emails (user_id, kind, sent_at desc);
create unique index if not exists user_emails_one_welcome
  on public.user_emails (user_id) where kind = 'welcome';

-- People who used an email's unsubscribe link.
create table if not exists public.email_opt_outs (
  user_id uuid primary key references auth.users (id) on delete cascade,
  opted_out_at timestamptz not null default now()
);

-- The backend only (service role): no app user reads or writes these.
alter table public.user_emails enable row level security;
alter table public.email_opt_outs enable row level security;
revoke all on public.user_emails from anon, authenticated;
revoke all on public.email_opt_outs from anon, authenticated;
revoke all on sequence public.user_emails_id_seq from anon, authenticated;
-- New tables here aren't given to service_role by default: without these
-- the backend got 403 (found turning this on, 12 Dec 2026).
grant select, insert, delete on public.user_emails to service_role;
grant usage, select on sequence public.user_emails_id_seq to service_role;
grant select, insert, update on public.email_opt_outs to service_role;

-- Who gets the welcome now: joined since p_since (the day this went
-- live) and in the last 3 days, signed in at least 10 minutes ago so
-- the sign-in code comes first, not verified, not suspended, didn't
-- unsubscribe, not welcomed yet.
create or replace function public.email_welcome_due(p_since timestamptz, p_limit integer)
returns table (user_id uuid, email text, first_name text)
language sql
stable
security definer
set search_path = ''
as $$
  select u.id, u.email::text, nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), '')
  from auth.users u
  join public.profiles p on p.id = u.id
  where u.created_at >= p_since
    and u.created_at > now() - interval '3 days'
    and u.created_at < now() - interval '10 minutes'
    and coalesce(u.email, '') <> ''
    and not coalesce(p.is_verified, false)
    and not public.is_suspended(u.id)
    and not exists (select 1 from public.email_opt_outs o where o.user_id = u.id)
    and not exists (select 1 from public.user_emails e where e.user_id = u.id and e.kind = 'welcome')
  order by u.created_at
  limit greatest(p_limit, 0);
$$;

-- Who gets the Premium email now: no Premium (including the 2 days to
-- renew), joined at least 3 days ago, not suspended, didn't
-- unsubscribe, no Premium email in the last 14 days. Never emailed
-- first, then the longest ago - so the first round spreads over a few
-- days and each person comes round every 2 weeks.
create or replace function public.email_premium_due(p_limit integer)
returns table (user_id uuid, email text, first_name text, is_verified boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select u.id, u.email::text, nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), ''),
         coalesce(p.is_verified, false)
  from auth.users u
  join public.profiles p on p.id = u.id
  where u.created_at < now() - interval '3 days'
    and coalesce(u.email, '') <> ''
    and not public.is_suspended(u.id)
    and not exists (select 1 from public.email_opt_outs o where o.user_id = u.id)
    and not exists (
      select 1 from public.subscriptions s
      where s.user_id = u.id and s.tier = 'premium' and s.status = 'active'
        and (s.expires_at is null or s.expires_at + interval '2 days' > now()))
    and not exists (
      select 1 from public.user_emails e
      where e.user_id = u.id and e.kind = 'premium' and e.sent_at > now() - interval '14 days')
  order by (select max(e.sent_at) from public.user_emails e
            where e.user_id = u.id and e.kind = 'premium') nulls first,
           u.created_at
  limit greatest(p_limit, 0);
$$;

-- Who gets the "your Premium ends on ..." email now: their Premium
-- (the latest end of their Premium rows) ends in the next 7 days, not
-- suspended, didn't unsubscribe, and no such email in the last 20 days -
-- once per ending, even if the job runs every day of that week.
create or replace function public.email_renew_due(p_limit integer)
returns table (user_id uuid, email text, first_name text, expires_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select u.id, u.email::text, nullif(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), ''), x.ends
  from auth.users u
  join public.profiles p on p.id = u.id
  join lateral (
    select max(s.expires_at) as ends,
           bool_or(s.expires_at is null) as forever
    from public.subscriptions s
    where s.user_id = u.id and s.tier = 'premium' and s.status = 'active'
  ) x on true
  where not coalesce(x.forever, false)
    and x.ends > now()
    and x.ends <= now() + interval '7 days'
    and coalesce(u.email, '') <> ''
    and not public.is_suspended(u.id)
    and not exists (select 1 from public.email_opt_outs o where o.user_id = u.id)
    and not exists (
      select 1 from public.user_emails e
      where e.user_id = u.id and e.kind = 'renew' and e.sent_at > now() - interval '20 days')
  order by x.ends
  limit greatest(p_limit, 0);
$$;

revoke all on function public.email_welcome_due(timestamptz, integer) from public, anon, authenticated;
revoke all on function public.email_premium_due(integer) from public, anon, authenticated;
revoke all on function public.email_renew_due(integer) from public, anon, authenticated;
grant execute on function public.email_welcome_due(timestamptz, integer) to service_role;
grant execute on function public.email_premium_due(integer) to service_role;
grant execute on function public.email_renew_due(integer) to service_role;

commit;

-- Check: both tables, the three lists.
select
  (select count(*) from information_schema.tables
   where table_schema = 'public' and table_name in ('user_emails', 'email_opt_outs')) as tables,
  (select count(*) from pg_proc where proname in ('email_welcome_due', 'email_premium_due', 'email_renew_due')) as lists;
