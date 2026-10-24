-- ============================================================
-- v14b: the server can read profile photo checks (24 Oct 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- The staff portal's "Show their verification photos" on a profile
-- photo check said "Something went wrong": the server asks for the
-- check as the service role, and v11 made the table with access for
-- the app only ("permission denied for table profile_photo_checks").
-- The same gap stopped the server clearing old rate-limit windows.

grant select on public.profile_photo_checks to service_role;
grant select, delete on public.rate_limit_hits to service_role;
