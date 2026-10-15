-- ============================================================
-- REMOVE THE RESUME-TAILORING TABLES
-- ============================================================
--
-- Six tables in this database belong to a different product - a
-- resume/job-description tailoring tool that once shared the Supabase
-- project:
--
--   resumes, resume_bullets, job_descriptions,
--   jd_requirements, tailoring_sessions, tailored_bullets
--
-- They have nothing to do with travel. Leaving them costs nothing in
-- money and a good deal in clarity: anyone reading this schema to
-- understand Batasari has to work out that a third of its tables are
-- not Batasari, and every future "what is our data model" conversation
-- starts by explaining them away.
--
-- Checked before writing this file, on 2026-09-11:
--
--   * all six contain 0 rows
--   * no foreign key from any other table points into them
--   * no view references them
--   * nothing in lib/, backend/, admin/ or partner/ mentions them
--
-- Each carries exactly one RLS policy ("own resumes", "own bullets"
-- and so on), which drops with its table.
--
-- ------------------------------------------------------------
-- THIS IS DESTRUCTIVE AND NOT REVERSIBLE.
--
-- Dropping a table is not an undo-able action in Postgres, and
-- Supabase's point-in-time recovery is the only way back. The tables
-- are empty, so there is nothing to lose - but confirm that for
-- yourself before running it:
--
--   select 'resumes' as t, count(*) from public.resumes
--   union all select 'resume_bullets', count(*) from public.resume_bullets
--   union all select 'job_descriptions', count(*) from public.job_descriptions
--   union all select 'jd_requirements', count(*) from public.jd_requirements
--   union all select 'tailoring_sessions', count(*) from public.tailoring_sessions
--   union all select 'tailored_bullets', count(*) from public.tailored_bullets;
--
-- Every count must be 0. If any is not, stop - that is someone's data,
-- and this file is the wrong tool.
-- ------------------------------------------------------------

-- Children before parents, so the drops succeed without cascade.
--
-- `cascade` is deliberately not used anywhere here. It would also
-- remove anything else that happened to depend on these tables, which
-- is precisely the outcome nobody could review in advance. If a drop
-- fails with a dependency error, that dependency is news - read it
-- rather than forcing past it.

drop table if exists public.tailored_bullets;
drop table if exists public.tailoring_sessions;
drop table if exists public.jd_requirements;
drop table if exists public.job_descriptions;
drop table if exists public.resume_bullets;
drop table if exists public.resumes;

-- Confirm. Expect zero rows back.
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name in ('resumes', 'resume_bullets', 'job_descriptions',
                     'jd_requirements', 'tailoring_sessions', 'tailored_bullets');
