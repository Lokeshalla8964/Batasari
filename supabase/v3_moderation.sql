-- ============================================================
-- SUSPENDING ACCOUNTS AND FINDING USERS (release 3)
-- ============================================================
--
-- The Terms say Batasari can suspend people who break the rules, and
-- until now the only tool was deleting the account - after which a
-- scammer simply signs up again. This adds:
--
--   * user_suspensions - every suspension, why, how long, who did it,
--     and who lifted it. Written only by the backend after its own
--     staff check (it also bans the account from signing in, which
--     needs the service key). Staff can read it.
--   * am_i_suspended() and restrictive policies - while suspended,
--     the database refuses a person's new trips, requests, posts,
--     likes, squads, messages, expenses and profile edits, even in
--     the hour before their last sign-in token runs out.
--   * staff_find_users() / staff_user_detail() - the portal's Users
--     tab: search by name, email or phone, and one page per person.
--
-- Run once in the Supabase SQL Editor.

create table if not exists public.user_suspensions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  reason text not null check (char_length(reason) between 3 and 500),
  -- Null: until a staff member lifts it.
  ends_at timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  lifted_at timestamptz,
  lifted_by uuid references auth.users (id) on delete set null,
  lift_note text check (lift_note is null or char_length(lift_note) <= 500)
);

create index if not exists user_suspensions_user_idx
  on public.user_suspensions (user_id, created_at desc);

alter table public.user_suspensions enable row level security;

drop policy if exists user_suspensions_staff_read on public.user_suspensions;
create policy user_suspensions_staff_read on public.user_suspensions
  for select to authenticated
  using (public.is_staff());

revoke all on table public.user_suspensions from anon, authenticated;
grant select on table public.user_suspensions to authenticated;
grant select, insert, update, delete on table public.user_suspensions to service_role;

-- Whether the signed-in person is suspended right now. Only ever about
-- yourself, so it can't be used to check other people.
create or replace function public.am_i_suspended()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_suspensions s
    where s.user_id = (select auth.uid())
      and s.lifted_at is null
      and (s.ends_at is null or s.ends_at > now())
  );
$$;

revoke execute on function public.am_i_suspended() from public, anon;
grant execute on function public.am_i_suspended() to authenticated;

-- Restrictive policies are ANDed with the existing ones, so these add
-- "and not suspended" to every write path without touching them.
-- Blocking someone, support tickets and feedback stay open: a
-- suspended person can still protect themselves and appeal.
do $$
declare
  t text;
begin
  foreach t in array array[
    'companion_trips', 'companion_trip_requests', 'travel_posts',
    'travel_post_likes', 'trip_groups', 'trip_group_members',
    'trip_group_messages', 'trip_group_expenses', 'trip_feedback',
    'verification_requests'
  ] loop
    execute format('drop policy if exists not_suspended_insert on public.%I', t);
    execute format(
      'create policy not_suspended_insert on public.%I as restrictive '
      'for insert to authenticated with check (not public.am_i_suspended())', t);
  end loop;

  foreach t in array array[
    'companion_trips', 'travel_posts', 'trip_groups', 'trip_feedback', 'profiles'
  ] loop
    execute format('drop policy if exists not_suspended_update on public.%I', t);
    execute format(
      'create policy not_suspended_update on public.%I as restrictive '
      'for update to authenticated using (not public.am_i_suspended()) '
      'with check (not public.am_i_suspended())', t);
  end loop;
end $$;

-- ------------------------------------------------------------
-- The portal's Users tab
-- ------------------------------------------------------------

-- Search by name, email, phone (4+ digits) or user id. With no search,
-- the newest accounts. Staff only - anyone else gets no rows.
create or replace function public.staff_find_users(p_query text default null)
returns table (
  user_id uuid,
  full_name text,
  email text,
  phone text,
  joined timestamptz,
  is_verified boolean,
  suspended boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select
      coalesce(trim(p_query), '') as raw,
      replace(replace(coalesce(trim(p_query), ''), '%', ''), '_', '') as safe,
      regexp_replace(coalesce(p_query, ''), '\D', '', 'g') as digits
  )
  select u.id,
         p.full_name,
         coalesce(p.email, u.email),
         coalesce(p.phone, u.phone),
         u.created_at,
         coalesce(p.is_verified, false),
         exists (
           select 1 from public.user_suspensions s
           where s.user_id = u.id and s.lifted_at is null
             and (s.ends_at is null or s.ends_at > now())
         )
  from auth.users u
  left join public.profiles p on p.id = u.id
  cross join q
  where public.is_staff()
    and (
      q.raw = ''
      or u.id::text = q.raw
      or (length(q.safe) >= 2 and p.full_name ilike '%' || q.safe || '%')
      or (length(q.safe) >= 3 and coalesce(p.email, u.email) ilike '%' || q.safe || '%')
      or (length(q.digits) >= 4 and coalesce(p.phone, u.phone, '') like '%' || q.digits || '%')
    )
  order by u.created_at desc
  limit 30;
$$;

revoke execute on function public.staff_find_users(text) from public, anon;
grant execute on function public.staff_find_users(text) to authenticated;

-- One person, everything staff need to act on a report: who they are
-- (age, never the date of birth), what they've posted and joined, how
-- many people blocked them, how many safety reports name them, their
-- Premium payments, and every suspension. Staff only.
create or replace function public.staff_user_detail(p_user uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when not public.is_staff() then null else jsonb_build_object(
    'user_id', u.id,
    'full_name', p.full_name,
    'email', coalesce(p.email, u.email),
    'phone', coalesce(p.phone, u.phone),
    'home_city', p.home_city,
    'age', case when p.date_of_birth is null then null
                else date_part('year', age(p.date_of_birth))::int end,
    'joined', u.created_at,
    'last_sign_in', u.last_sign_in_at,
    'is_verified', coalesce(p.is_verified, false),
    'tier', public.user_tier(u.id),
    'premium_until', (select max(s.expires_at) from public.subscriptions s where s.user_id = u.id),
    'staff_role', (select r.role from public.user_roles r where r.user_id = u.id),
    'suspended', exists (
      select 1 from public.user_suspensions s
      where s.user_id = u.id and s.lifted_at is null
        and (s.ends_at is null or s.ends_at > now())
    ),
    'counts', jsonb_build_object(
      'trips', (select count(*) from public.companion_trips t where t.creator_id = u.id),
      'requests', (select count(*) from public.companion_trip_requests r where r.requester_id = u.id),
      'posts', (select count(*) from public.travel_posts tp where tp.author_id = u.id),
      'squads', (select count(*) from public.trip_group_members m where m.user_id = u.id),
      'messages', (select count(*) from public.trip_group_messages gm where gm.user_id = u.id),
      'blocked_by', (select count(*) from public.user_blocks b where b.blocked_id = u.id),
      'reports', (select count(*) from public.support_tickets st
                  where st.category = 'Safety' and st.body ilike '%' || u.id::text || '%'),
      'tickets', (select count(*) from public.support_tickets st where st.user_id = u.id)
    ),
    'trips', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', t.id, 'city', t.city, 'destination', t.destination,
        'trip_date', t.trip_date, 'status', t.status,
        'spots_filled', t.spots_filled, 'spots_total', t.spots_total
      ) order by t.created_at desc), '[]'::jsonb)
      from (select * from public.companion_trips t0
            where t0.creator_id = u.id order by t0.created_at desc limit 10) t
    ),
    'payments', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'reference', b.reference, 'amount', b.amount, 'status', b.status,
        'created_at', b.created_at
      ) order by b.created_at desc), '[]'::jsonb)
      from (select * from public.bookings b0
            where b0.user_id = u.id order by b0.created_at desc limit 10) b
    ),
    'suspensions', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'reason', s.reason, 'ends_at', s.ends_at, 'created_at', s.created_at,
        'created_by', cb.email, 'lifted_at', s.lifted_at,
        'lifted_by', lb.email, 'lift_note', s.lift_note
      ) order by s.created_at desc), '[]'::jsonb)
      from public.user_suspensions s
      left join auth.users cb on cb.id = s.created_by
      left join auth.users lb on lb.id = s.lifted_by
      where s.user_id = u.id
    )
  ) end
  from auth.users u
  left join public.profiles p on p.id = u.id
  where u.id = p_user;
$$;

revoke execute on function public.staff_user_detail(uuid) from public, anon;
grant execute on function public.staff_user_detail(uuid) to authenticated;

select 'Batasari v3 moderation ready' as done;
