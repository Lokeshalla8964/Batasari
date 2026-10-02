-- ============================================================
-- APP FEEDBACK (release 3)
-- ============================================================
--
-- What travellers think of the app, sent from Profile -> Send feedback.
-- Kept apart from support tickets on purpose: feedback has no
-- deadline, and mixing it into the ticket queue would bury real
-- problems under "love the app".
--
-- Travellers can only add their own; staff read it in the portal's
-- Feedback tab and mark it handled. Deleting an account deletes its
-- feedback with it.
--
-- Run once in the Supabase SQL Editor.

create table if not exists public.app_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  rating smallint check (rating between 1 and 5),
  message text not null check (char_length(message) between 3 and 2000),
  platform text check (platform in ('android', 'ios', 'web')),
  handled boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.app_feedback enable row level security;

drop policy if exists app_feedback_insert_own on public.app_feedback;
create policy app_feedback_insert_own on public.app_feedback
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists app_feedback_staff_read on public.app_feedback;
create policy app_feedback_staff_read on public.app_feedback
  for select to authenticated
  using (public.is_staff());

drop policy if exists app_feedback_staff_update on public.app_feedback;
create policy app_feedback_staff_update on public.app_feedback
  for update to authenticated
  using (public.is_staff())
  with check (public.is_staff());

revoke all on table public.app_feedback from anon;
revoke all on table public.app_feedback from authenticated;
grant insert (user_id, rating, message, platform) on table public.app_feedback to authenticated;
grant select, update (handled) on table public.app_feedback to authenticated;
grant select, insert, update, delete on table public.app_feedback to service_role;

-- The portal's list: each piece of feedback with who sent it, so staff
-- can reply by email. Staff only - anyone else gets no rows.
create or replace function public.staff_feedback(p_limit int default 100)
returns table (
  id uuid,
  user_id uuid,
  full_name text,
  email text,
  rating smallint,
  message text,
  platform text,
  handled boolean,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select f.id, f.user_id, p.full_name, coalesce(p.email, u.email),
         f.rating, f.message, f.platform, f.handled, f.created_at
  from public.app_feedback f
  left join public.profiles p on p.id = f.user_id
  left join auth.users u on u.id = f.user_id
  where public.is_staff()
  order by f.created_at desc
  limit least(greatest(coalesce(p_limit, 100), 1), 500);
$$;

revoke execute on function public.staff_feedback(int) from public, anon;
grant execute on function public.staff_feedback(int) to authenticated;

select 'Batasari v3 feedback ready' as done;
