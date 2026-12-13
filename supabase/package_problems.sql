-- ============================================================
-- PACKAGE PROBLEMS (Lokesh, 13 Dec 2026)
-- ============================================================
--
-- "If the private do like fraud what if someone complains in the app"
-- ... "hold the operator's share until 2 days after the trip ends ...
-- yes this is exactly checking them both of the issues of the either
-- sides".
--
-- The operator's share of a package payment is held by Razorpay until
-- 2 days after the trip (backend/packages.js). A traveller who reports
-- a problem keeps it held; the operator gives their side; an admin
-- reads both and decides (backend/package-problems.js). This file has
-- the case records and what each side may see:
--   traveller  my_package_problems()        their own cases, no operator reply
--   operator   partner_package_problems()   cases on their bookings, and
--              partner_package_problem_side() to give their side
--   staff      staff_package_problems()     everything, for the decision
-- Only the backend writes the case and the decision (service role).

create table if not exists public.package_problems (
  id uuid primary key default gen_random_uuid(),

  -- One case per booking.
  booking_id uuid not null unique references public.package_bookings (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  partner_id uuid references public.partners (id) on delete set null,

  reason  text not null check (reason in ('no_response', 'not_run', 'different', 'safety', 'other')),
  details text not null check (char_length(details) between 10 and 2000),

  -- True when the report kept the operator's share held (it hadn't been
  -- paid out yet).
  payout_held boolean not null default false,

  operator_side    text check (operator_side is null or char_length(operator_side) between 10 and 2000),
  operator_side_at timestamptz,

  status text not null default 'open'
    check (status in ('open', 'paid_operator', 'refunded_full', 'refunded_part')),
  refund_amount numeric(10, 2) check (refund_amount is null or refund_amount >= 0),
  refund_id     text,
  decision_note text,
  decided_by    uuid references auth.users (id),
  decided_at    timestamptz,

  created_at timestamptz not null default now()
);

create index if not exists package_problems_open_idx
  on public.package_problems (status, created_at);
create index if not exists package_problems_partner_idx
  on public.package_problems (partner_id);

alter table public.package_problems enable row level security;

-- Staff read the table directly as well (the functions below are what
-- the portals use). No insert or update policies: only the backend writes.
drop policy if exists package_problems_staff_read on public.package_problems;
create policy package_problems_staff_read on public.package_problems
  for select to authenticated using (public.staff_can('partners'));

revoke all on public.package_problems from anon;
grant select on public.package_problems to authenticated;

-- ------------------------------------------------------------
-- The traveller: their own cases. Not the operator's reply: the team
-- reads both sides and answers the traveller itself.
-- ------------------------------------------------------------

create or replace function public.my_package_problems()
returns table (
  booking_id uuid, reason text, status text, reported_at timestamptz,
  refund_amount numeric, decision_note text, decided_at timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select p.booking_id, p.reason, p.status, p.created_at,
         p.refund_amount, case when p.status <> 'open' then p.decision_note end,
         case when p.status <> 'open' then p.decided_at end
  from public.package_problems p
  where p.user_id = (select auth.uid())
  order by p.created_at desc
  limit 100;
$$;

-- ------------------------------------------------------------
-- The operator: cases on their own bookings, and their side.
-- ------------------------------------------------------------
-- my_partner_id(), not my_package_partner_id(): an operator suspended
-- over a case can still give their side.

create or replace function public.partner_package_problems()
returns table (
  id uuid, booking_id uuid, package_title text, travel_date date, travellers integer,
  reason text, details text, reported_at timestamptz, payout_held boolean,
  operator_side text, operator_side_at timestamptz,
  status text, refund_amount numeric, decision_note text, decided_at timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select p.id, p.booking_id, b.package_title, b.travel_date, b.travellers,
         p.reason, p.details, p.created_at, p.payout_held,
         p.operator_side, p.operator_side_at,
         p.status, p.refund_amount,
         case when p.status <> 'open' then p.decision_note end,
         case when p.status <> 'open' then p.decided_at end
  from public.package_problems p
  join public.package_bookings b on b.id = p.booking_id
  join public.packages pk on pk.id = b.package_id
  where pk.partner_id = public.my_partner_id()
  order by p.created_at desc
  limit 100;
$$;

create or replace function public.partner_package_problem_side(p_problem uuid, p_side text)
returns void
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner uuid := public.my_partner_id();
  v_side text := btrim(coalesce(p_side, ''));
begin
  if v_partner is null then
    raise exception 'Sign in to your partner account first.';
  end if;

  if char_length(v_side) < 10 or char_length(v_side) > 2000 then
    raise exception 'Write between a sentence and 2,000 characters.';
  end if;

  update public.package_problems p
  set operator_side = v_side,
      operator_side_at = now()
  from public.package_bookings b
  join public.packages pk on pk.id = b.package_id
  where p.id = p_problem
    and b.id = p.booking_id
    and pk.partner_id = v_partner
    and p.status = 'open';

  if not found then
    raise exception 'This problem is closed or isn''t on one of your bookings.';
  end if;
end;
$$;

-- ------------------------------------------------------------
-- Staff: everything about each case, for the decision.
-- ------------------------------------------------------------

create or replace function public.staff_package_problems()
returns table (
  id uuid, booking_id uuid, reference text, package_title text, travel_date date,
  days integer, travellers integer,
  total_amount numeric, commission_amount numeric, operator_amount numeric,
  reason text, details text, reported_at timestamptz, payout_held boolean,
  operator_side text, operator_side_at timestamptz,
  status text, refund_amount numeric, decision_note text, decided_at timestamptz,
  traveller_name text, traveller_email text, traveller_phone text,
  operator_name text, operator_email text, operator_phone text
)
language plpgsql
stable
security definer
set search_path to ''
as $$
begin
  if not public.staff_can('partners') then
    raise exception 'Not allowed.';
  end if;

  return query
  select p.id, p.booking_id, bk.reference, b.package_title, b.travel_date,
         pk.days, b.travellers,
         b.total_amount, b.commission_amount, b.operator_amount,
         p.reason, p.details, p.created_at, p.payout_held,
         p.operator_side, p.operator_side_at,
         p.status, p.refund_amount, p.decision_note, p.decided_at,
         coalesce(nullif(btrim(pr.full_name), ''), 'Traveller'),
         coalesce(nullif(btrim(pr.email), ''), u.email::text),
         coalesce(nullif(btrim(pr.phone), ''), nullif(btrim(u.phone), '')),
         coalesce(nullif(btrim(pa.display_name), ''), pa.legal_name),
         pa.contact_email, pa.contact_phone
  from public.package_problems p
  join public.package_bookings b on b.id = p.booking_id
  join public.packages pk on pk.id = b.package_id
  left join public.partners pa on pa.id = pk.partner_id
  left join public.bookings bk on bk.id = b.booking_id
  left join public.profiles pr on pr.id = p.user_id
  left join auth.users u on u.id = p.user_id
  order by (p.status = 'open') desc, p.created_at desc
  limit 200;
end;
$$;

revoke all on function public.my_package_problems() from public, anon;
revoke all on function public.partner_package_problems() from public, anon;
revoke all on function public.partner_package_problem_side(uuid, text) from public, anon;
revoke all on function public.staff_package_problems() from public, anon;
grant execute on function public.my_package_problems() to authenticated;
grant execute on function public.partner_package_problems() to authenticated;
grant execute on function public.partner_package_problem_side(uuid, text) to authenticated;
grant execute on function public.staff_package_problems() to authenticated;

-- Check.
select 'table package_problems' as what, to_regclass('public.package_problems')::text as result
union all
select 'functions', count(*)::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('my_package_problems', 'partner_package_problems',
                    'partner_package_problem_side', 'staff_package_problems');
