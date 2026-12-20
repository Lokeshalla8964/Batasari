-- ============================================================
-- v20: the server can use its own tables again (20 Dec 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- In this project a new table gives the server (the service role) no
-- right to read or write it: tables made from 13 Dec on worked for the
-- app only. The server's error log showed it:
--   * "[notify] notice failed: permission denied for table agent_notices"
--     (4 times since 14 Dec): staff alerts never reached Lokesh's phone
--     or email. They also read the admins' phones from push_tokens.
--   * "[daily-report] documents agent failed: permission denied for table
--     partner_document_checks" (every night since 14 Dec).
-- The same gap would have stopped a traveller reporting a problem with a
-- private package (package_problems) and the server queuing a profile
-- photo check (profile_photo_checks). As in v14b, only what the server's
-- code does is granted: no deletes.

grant select, insert, update on public.agent_notices to service_role;
grant select on public.push_tokens to service_role;
grant select, insert, update on public.partner_document_checks to service_role;
grant select, insert, update on public.package_problems to service_role;
grant select, insert on public.profile_photo_checks to service_role;

-- Confirm. Expect five trues.
select
  has_table_privilege('service_role', 'public.agent_notices', 'select')
    and has_table_privilege('service_role', 'public.agent_notices', 'insert')
    and has_table_privilege('service_role', 'public.agent_notices', 'update') as staff_alerts,
  has_table_privilege('service_role', 'public.push_tokens', 'select') as alert_phones,
  has_table_privilege('service_role', 'public.partner_document_checks', 'select')
    and has_table_privilege('service_role', 'public.partner_document_checks', 'insert')
    and has_table_privilege('service_role', 'public.partner_document_checks', 'update') as document_checks,
  has_table_privilege('service_role', 'public.package_problems', 'select')
    and has_table_privilege('service_role', 'public.package_problems', 'insert')
    and has_table_privilege('service_role', 'public.package_problems', 'update') as package_problems,
  has_table_privilege('service_role', 'public.profile_photo_checks', 'select')
    and has_table_privilege('service_role', 'public.profile_photo_checks', 'insert') as photo_checks;
