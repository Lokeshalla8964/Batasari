-- Turns on the emails of user_emails.sql: run it only after that file
-- and after backend/user-emails.js is live.
--
--  - user-emails-welcome: every hour at :20, the welcome to new sign-ups.
--  - user-emails-renew: every day at 10:55 AM in India (05:25 UTC),
--    "your Premium ends on ..." to whoever's ends within a week. Before
--    the Premium email, so it comes first under the daily cap.
--  - user-emails-premium: every day at 11 AM in India (05:30 UTC), the
--    Premium email to whoever is due (each person every 2 weeks).
--
-- To stop them:  select cron.unschedule('user-emails-welcome');
--                select cron.unschedule('user-emails-renew');
--                select cron.unschedule('user-emails-premium');

-- assistant_call only calls the backend paths it lists (v22), so the
-- secret can't be pointed anywhere else. Same function, three more paths.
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
                    '/api/emails/welcome', '/api/emails/premium', '/api/emails/renew') then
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

select cron.schedule(
  'user-emails-welcome',
  '20 * * * *',
  $$ select public.assistant_call('/api/emails/welcome') $$
);

-- 10:55 AM in India is 05:25 UTC.
select cron.schedule(
  'user-emails-renew',
  '25 5 * * *',
  $$ select public.assistant_call('/api/emails/renew') $$
);

-- 11 AM in India is 05:30 UTC.
select cron.schedule(
  'user-emails-premium',
  '30 5 * * *',
  $$ select public.assistant_call('/api/emails/premium') $$
);

-- Check: the three new jobs.
select jobname, schedule, active from cron.job where jobname like 'user-emails-%';
