-- ============================================================
-- PRIVATE PACKAGES
-- ============================================================
--
-- What an approved package operator sells, what a traveller books, and
-- how the money is divided.
--
-- Until now Explore's Private packages section could only list
-- operators - a name, a city, and the destinations they claimed when
-- they applied. Nothing buyable. This is the inventory behind it.
--
-- THE MONEY
-- ---------
-- The traveller pays the full package price in the app. Batasari keeps
-- a commission and the operator receives the rest.
--
-- That split must happen at settlement, through Razorpay Route, not by
-- money landing in Batasari's account and being paid out afterwards.
-- Collecting funds on someone else's behalf and remitting them is
-- payment-aggregator activity and RBI licenses it; Batasari is not
-- licensed and does not need to be, because Razorpay is. With Route,
-- the operator's share goes to the operator's own linked account and
-- Batasari never holds it.
--
-- Which is why partners carries razorpay_account_id below. An operator
-- with no linked account cannot be paid, so their packages cannot go
-- live - enforced in the database rather than left as an instruction
-- someone remembers.
--
-- WHY CONTACT IS GATED ON PAYMENT
-- -------------------------------
-- Batasari's value here is being the place the introduction happens.
-- A phone number shown for free is an introduction Batasari is not
-- part of, and nothing would stop every booking going off-platform.
-- Same shape companion trips already use, where a number appears only
-- after a request is accepted - get_accepted_companion_contact().
--
-- Contact is never a column a client can read. It comes back only
-- through package_booking_contact(), which requires a paid booking by
-- that caller for that package.

-- ============================================================
-- OPERATOR PAYOUT ACCOUNT
-- ============================================================

-- The operator's Razorpay Route linked account (acc_...).
--
-- Set by staff once the operator has completed Razorpay's own
-- onboarding, which is where their KYC and bank details are verified -
-- by Razorpay, not by Batasari, and deliberately so. Storing an
-- account reference is very different from storing bank details, and
-- only the first belongs here.
alter table public.partners
  add column if not exists razorpay_account_id text;

-- ============================================================
-- PACKAGES
-- ============================================================

create table if not exists public.packages (
  id uuid primary key default gen_random_uuid(),

  partner_id uuid not null references public.partners (id) on delete cascade,

  title       text not null,
  destination text not null,
  from_city   text,

  summary     text,
  description text,

  days   integer not null check (days > 0),
  nights integer check (nights is null or nights >= 0),

  -- Per person, in rupees. The whole price, paid in the app.
  price numeric(10, 2) not null check (price > 0),

  -- Batasari's cut, as agreed with this operator for this package.
  --
  -- Per package rather than a platform-wide rate: commission on a
  -- packaged trip is negotiated, and a single hardcoded number would
  -- be wrong for somebody the day it is set. Capped at 30 not as a
  -- business rule but as a typo guard - 90 where 9 was meant is the
  -- kind of mistake that only surfaces once money has moved.
  commission_percent numeric(5, 2) not null default 10
    check (commission_percent >= 0 and commission_percent <= 30),

  inclusions text[] not null default '{}',
  exclusions text[] not null default '{}',

  -- Null means run on request rather than fixed dates.
  available_from date,
  available_to   date,

  max_travellers integer check (max_travellers is null or max_travellers > 0),

  status text not null default 'draft'
    check (status in ('draft', 'live', 'paused')),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists packages_partner_idx on public.packages (partner_id);

create index if not exists packages_live_idx
  on public.packages (destination, price)
  where status = 'live';

-- A package cannot go live unless its operator can actually be paid.
--
-- A trigger rather than a check constraint, because the condition
-- lives on another table. Without it the first sale to an
-- unonboarded operator leaves Batasari holding money it has no
-- compliant way to pass on.
create or replace function public.packages_require_payout_account()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_account text;
begin
  if new.status <> 'live' then
    return new;
  end if;

  select razorpay_account_id into v_account
  from public.partners
  where id = new.partner_id;

  if v_account is null or length(trim(v_account)) = 0 then
    raise exception
      'this operator has no payout account yet, so a package cannot go live';
  end if;

  return new;
end;
$$;

drop trigger if exists packages_require_payout_account_trg on public.packages;

create trigger packages_require_payout_account_trg
  before insert or update on public.packages
  for each row execute function public.packages_require_payout_account();

-- ============================================================
-- BOOKINGS
-- ============================================================

create table if not exists public.package_bookings (
  id uuid primary key default gen_random_uuid(),

  package_id uuid not null references public.packages (id) on delete restrict,
  user_id    uuid not null references auth.users (id) on delete cascade,

  travellers integer not null check (travellers > 0),

  -- Snapshots, not joins. A booking records an agreement made on a
  -- particular day; an operator editing the price afterwards must not
  -- rewrite what somebody already agreed to.
  package_title      text not null,
  price_at_booking   numeric(10, 2) not null,

  -- The division, as calculated server-side at payment time from the
  -- verified amount. Stored rather than recomputed, so a later change
  -- to commission_percent cannot retroactively alter what an operator
  -- was owed for a trip that already happened.
  total_amount      numeric(10, 2) not null check (total_amount >= 0),
  commission_amount numeric(10, 2) not null check (commission_amount >= 0),
  operator_amount   numeric(10, 2) not null check (operator_amount >= 0),

  constraint package_bookings_split_adds_up
    check (commission_amount + operator_amount = total_amount),

  status text not null default 'pending'
    check (status in ('pending', 'paid', 'cancelled', 'completed', 'refunded')),

  -- The Route transfer to the operator, once Razorpay reports one.
  -- Null until then, which is also how "paid but not yet settled"
  -- is told apart from "settled".
  transfer_id     text,
  transferred_at  timestamptz,

  -- Links to the payment record, so a booking and its money are one
  -- story rather than two.
  booking_id uuid references public.bookings (id),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists package_bookings_user_idx
  on public.package_bookings (user_id, created_at desc);

create index if not exists package_bookings_package_idx
  on public.package_bookings (package_id);

-- ============================================================
-- RLS
-- ============================================================

alter table public.packages         enable row level security;
alter table public.package_bookings enable row level security;

-- --- packages ---

-- Travellers see live packages from approved operators only, so
-- suspending a partner removes their packages from Explore
-- immediately rather than leaving them sellable.
drop policy if exists packages_public_read on public.packages;
create policy packages_public_read on public.packages
  for select to authenticated, anon
  using (
    status = 'live'
    and exists (
      select 1 from public.partners p
      where p.id = packages.partner_id
        and p.status = 'approved'
    )
  );

drop policy if exists packages_owner_all on public.packages;
create policy packages_owner_all on public.packages
  for all to authenticated
  using (partner_id = public.my_partner_id())
  with check (partner_id = public.my_partner_id());

drop policy if exists packages_staff_all on public.packages;
create policy packages_staff_all on public.packages
  for all to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- --- package bookings ---

drop policy if exists package_bookings_own on public.package_bookings;
create policy package_bookings_own on public.package_bookings
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_staff()
    or exists (
      select 1 from public.packages pk
      where pk.id = package_bookings.package_id
        and pk.partner_id = public.my_partner_id()
    )
  );

-- Deliberately no insert or update for travellers or operators.
--
-- The backend writes these after verifying payment, with service_role.
-- A client that could insert here could mark itself paid and unlock an
-- operator's number without paying; an operator that could update here
-- could rewrite what it was owed.
drop policy if exists package_bookings_staff_write on public.package_bookings;
create policy package_bookings_staff_write on public.package_bookings
  for update to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- ============================================================
-- WHAT TRAVELLERS SEE
-- ============================================================

-- Live packages with the operator's name.
--
-- Returns no contact details and no commission. The traveller pays one
-- price; how it is divided is between Batasari and the operator, and
-- putting it in a traveller-facing payload would be both irrelevant to
-- them and commercially careless.
create or replace function public.browse_packages(
  p_destination text default null,
  p_limit       integer default 50
)
returns table (
  id             uuid,
  title          text,
  destination    text,
  from_city      text,
  summary        text,
  days           integer,
  nights         integer,
  price          numeric,
  inclusions     text[],
  exclusions     text[],
  available_from date,
  available_to   date,
  operator_name  text,
  operator_city  text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    pk.id, pk.title, pk.destination, pk.from_city, pk.summary,
    pk.days, pk.nights, pk.price,
    pk.inclusions, pk.exclusions,
    pk.available_from, pk.available_to,
    coalesce(p.display_name, p.legal_name),
    p.city
  from public.packages pk
  join public.partners p on p.id = pk.partner_id
  where pk.status = 'live'
    and p.status = 'approved'
    and (
      p_destination is null
      or pk.destination ilike '%' || p_destination || '%'
    )
  order by pk.price
  limit greatest(1, least(coalesce(p_limit, 50), 200));
$$;

grant execute on function public.browse_packages(text, integer) to authenticated, anon;

-- ============================================================
-- CONTACT, AFTER PAYMENT
-- ============================================================

-- The operator's contact details, for a traveller who has paid.
--
-- The only path to them. No policy anywhere exposes
-- partners.contact_phone or contact_email to a traveller and
-- browse_packages returns neither, so this check is not one of several
-- defences - it is the defence.
--
-- A pending booking is somebody who started and did not finish, and
-- gets nothing.
create or replace function public.package_booking_contact(p_package_id uuid)
returns table (
  operator_name text,
  contact_phone text,
  contact_email text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    coalesce(p.display_name, p.legal_name),
    p.contact_phone,
    p.contact_email
  from public.packages pk
  join public.partners p on p.id = pk.partner_id
  where pk.id = p_package_id
    and exists (
      select 1
      from public.package_bookings b
      where b.package_id = p_package_id
        and b.user_id = (select auth.uid())
        and b.status in ('paid', 'completed')
    );
$$;

grant execute on function public.package_booking_contact(uuid) to authenticated;

-- Confirm.
select
  (select count(*) from public.packages)         as packages,
  (select count(*) from public.package_bookings) as package_bookings,
  (select count(*) from information_schema.columns
     where table_schema='public' and table_name='partners'
       and column_name='razorpay_account_id')    as payout_account_column;
