-- ============================================================
-- v17: PRIVATE PACKAGES (Lokesh, 1 Nov 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again. It takes the place of packages.sql, which was never run -
-- do not run that one.
--
-- Tour operators (approved partners in the "Private packages"
-- category) list finished trips with a price. A traveller books one
-- and pays the whole price in the app. Lokesh's rules (1 Nov 2026):
--
--   * Batasari takes a small commission on each booking. It comes out
--     of the operator's price - 10% unless staff agree another rate for
--     that package - and the traveller pays the listed price, nothing
--     on top. Razorpay Route splits each payment when it is captured,
--     so the operator's share lands in the operator's own Razorpay
--     account and Batasari never holds it (holding and paying out
--     someone else's money is RBI-licensed aggregator work).
--   * Premium members pay 2% less - out of Batasari's commission, never
--     the operator's share, and never more than that commission - and
--     see a new package 24 hours before everyone else.
--   * "We should not expose the phone numbers or any details" before
--     payment. After payment the traveller gets the operator's name,
--     phone and email, and the operator gets the traveller's - each
--     needs the other to run the trip.
--
-- The tables are closed to the app, the website, the partner portal
-- and the staff console. Everything goes through the functions below,
-- so the rules above live in one place:
--
--   travellers  browse_packages, package_booking_contact,
--               my_package_bookings
--   operators   partner_packages, partner_package_save,
--               partner_package_set_status, partner_package_bookings,
--               partner_payout_ready
--   staff       staff_partner_set_payout_account, staff_partner_packages,
--               staff_package_set_commission, staff_package_set_status
--
-- Bookings are written only by the server (backend/packages.js), after
-- Razorpay has confirmed the payment.

-- ============================================================
-- WHERE AN OPERATOR'S MONEY GOES
-- ============================================================

-- The operator's Razorpay Route linked account (acc_...). Set by staff
-- once the operator has finished Razorpay's own onboarding, where
-- Razorpay checks their KYC and bank account. An account reference,
-- never bank details.
alter table public.partners
  add column if not exists razorpay_account_id text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.partners'::regclass
      and conname = 'partners_razorpay_account_format'
  ) then
    alter table public.partners
      add constraint partners_razorpay_account_format
      check (razorpay_account_id is null
             or razorpay_account_id ~ '^acc_[A-Za-z0-9]{10,20}$');
  end if;
end $$;

-- A partner owner may edit its own partners row (partners_update_own),
-- so without this an operator could point its payouts anywhere. The
-- status part is unchanged from partner_portal.sql.
create or replace function public.partners_guard_status()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if new.status is distinct from old.status
     or new.approved_by is distinct from old.approved_by
     or new.approved_at is distinct from old.approved_at
  then
    if not public.is_staff() then
      raise exception 'status is set by Batasari staff, not by the partner';
    end if;
  end if;

  if new.razorpay_account_id is distinct from old.razorpay_account_id
     and not public.is_staff()
  then
    raise exception 'the payout account is set by Batasari staff';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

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

  -- Batasari's cut of this package, out of the price. Staff-only (see
  -- packages_guard). Capped at 30 as a typo guard.
  commission_percent numeric(5, 2) not null default 10
    check (commission_percent >= 0 and commission_percent <= 30),

  inclusions text[] not null default '{}',
  exclusions text[] not null default '{}',

  -- Null means "runs on request" rather than within these dates.
  available_from date,
  available_to   date,

  max_travellers integer check (max_travellers is null or max_travellers > 0),

  status text not null default 'draft'
    check (status in ('draft', 'live', 'paused')),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- When everyone can see the package: 24 hours after it first goes live.
-- Until then only Premium members can (browse_packages, and the server
-- refuses anyone else's order).
alter table public.packages
  add column if not exists public_at timestamptz;

-- What happens if the traveller cancels. Shown before they pay, and
-- required before a package can go live.
alter table public.packages
  add column if not exists cancellation_policy text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.packages'::regclass
      and conname = 'packages_sane'
  ) then
    alter table public.packages
      add constraint packages_sane check (
        char_length(title) between 3 and 120
        and char_length(destination) between 2 and 80
        and (from_city is null or char_length(from_city) <= 80)
        and (summary is null or char_length(summary) <= 200)
        and (description is null or char_length(description) <= 4000)
        and (cancellation_policy is null or char_length(cancellation_policy) <= 2000)
        and days <= 60
        and (nights is null or nights <= 60)
        and price <= 500000
        and (max_travellers is null or max_travellers <= 100)
        and (available_from is null or available_to is null
             or available_to >= available_from)
        and cardinality(inclusions) <= 30
        and cardinality(exclusions) <= 30
      );
  end if;
end $$;

create index if not exists packages_partner_idx on public.packages (partner_id);

create index if not exists packages_live_idx
  on public.packages (destination, price)
  where status = 'live';

-- Operators never set their own commission or move a package to
-- another operator; a new package always starts as a draft.
create or replace function public.packages_guard()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if not public.is_staff() then
    if tg_op = 'INSERT' then
      new.commission_percent := 10;
      new.status := 'draft';
      new.public_at := null;
    else
      new.commission_percent := old.commission_percent;
      new.partner_id := old.partner_id;
      new.public_at := old.public_at;
    end if;
  end if;

  -- The first time it goes live, members get a day's head start.
  if new.status = 'live' and new.public_at is null then
    new.public_at := now() + interval '24 hours';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists packages_guard_trg on public.packages;
create trigger packages_guard_trg
  before insert or update on public.packages
  for each row execute function public.packages_guard();

-- A package goes live only when it can really be sold: an approved
-- package operator with a payout account (or the first sale would
-- leave Batasari holding the operator's share), and a cancellation
-- policy the traveller can read first.
create or replace function public.packages_require_payout_account()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_account  text;
  v_status   text;
  v_category text;
begin
  if new.status <> 'live' then
    return new;
  end if;

  select razorpay_account_id, status, category
    into v_account, v_status, v_category
  from public.partners
  where id = new.partner_id;

  if v_status is distinct from 'approved' or v_category is distinct from 'package' then
    raise exception 'only an approved package operator can put a package live';
  end if;

  if v_account is null or length(trim(v_account)) = 0 then
    raise exception
      'this operator has no payout account yet, so a package cannot go live';
  end if;

  if new.cancellation_policy is null or length(trim(new.cancellation_policy)) < 10 then
    raise exception 'add a cancellation policy before putting the package live';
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

  -- Snapshots, not joins: a later price change must not rewrite what
  -- somebody already agreed to.
  package_title    text not null,
  price_at_booking numeric(10, 2) not null,

  -- The division, worked out by the server at payment time.
  total_amount      numeric(10, 2) not null check (total_amount >= 0),
  commission_amount numeric(10, 2) not null check (commission_amount >= 0),
  operator_amount   numeric(10, 2) not null check (operator_amount >= 0),

  constraint package_bookings_split_adds_up
    check (commission_amount + operator_amount = total_amount),

  status text not null default 'pending'
    check (status in ('pending', 'paid', 'cancelled', 'completed', 'refunded')),

  transfer_id    text,
  transferred_at timestamptz,

  -- The payment record this booking came from.
  booking_id uuid references public.bookings (id),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- What a Premium member saved (already taken off total_amount and out
-- of commission_amount; operator_amount is untouched).
alter table public.package_bookings
  add column if not exists discount_amount numeric(10, 2) not null default 0
    check (discount_amount >= 0);

-- The day the traveller wants to start.
alter table public.package_bookings
  add column if not exists travel_date date;

create index if not exists package_bookings_user_idx
  on public.package_bookings (user_id, created_at desc);

create index if not exists package_bookings_package_idx
  on public.package_bookings (package_id);

-- One package booking per payment, even if Razorpay's callback and its
-- webhook both arrive.
create unique index if not exists package_bookings_booking_uidx
  on public.package_bookings (booking_id)
  where booking_id is not null;

-- ============================================================
-- ACCESS
-- ============================================================

alter table public.packages         enable row level security;
alter table public.package_bookings enable row level security;

-- Policies from packages.sql, in case anyone ran it.
drop policy if exists packages_public_read on public.packages;
drop policy if exists packages_owner_all on public.packages;
drop policy if exists packages_staff_all on public.packages;
drop policy if exists package_bookings_own on public.package_bookings;
drop policy if exists package_bookings_staff_write on public.package_bookings;

revoke all on public.packages, public.package_bookings from anon, authenticated;

-- The server reads packages to price an order and writes the booking
-- after payment (new tables don't get the service role by default -
-- see v14b).
grant select on public.packages to service_role;
grant select, insert, update on public.package_bookings to service_role;
grant select on public.partners to service_role;

-- ============================================================
-- HELPERS
-- ============================================================

-- The caller's partner id, if they are on an approved package
-- operator's team and past their second factor (is_approved_partner).
create or replace function public.my_package_partner_id()
returns uuid
language sql
stable
security definer
set search_path to ''
as $$
  select p.id
  from public.partners p
  where p.id = public.my_partner_id()
    and p.status = 'approved'
    and p.category = 'package'
    and public.is_approved_partner();
$$;

-- Whether the signed-in caller is a Premium member right now.
create or replace function public.package_member()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select (select auth.uid()) is not null
     and public.user_tier((select auth.uid())) = 'premium';
$$;

-- Lines typed one per line in a form, tidied: blanks dropped, each
-- trimmed and cut to 120 characters, at most 30.
create or replace function public.package_lines(p_lines text[])
returns text[]
language sql
immutable
set search_path to ''
as $$
  select coalesce(array_agg(left(trim(l), 120) order by n), '{}')
  from (
    select l, n
    from unnest(coalesce(p_lines, '{}')) with ordinality as u(l, n)
    where length(trim(coalesce(l, ''))) > 0
    order by n
    limit 30
  ) kept;
$$;

-- ============================================================
-- TRAVELLERS
-- ============================================================

-- Live packages from approved operators, cheapest first. No contact
-- details and no commission: the traveller pays one price.
drop function if exists public.browse_packages(text, integer);

create or replace function public.browse_packages(
  p_destination text default null,
  p_limit       integer default 50
)
returns table (
  id                  uuid,
  title               text,
  destination         text,
  from_city           text,
  summary             text,
  description         text,
  days                integer,
  nights              integer,
  price               numeric,
  inclusions          text[],
  exclusions          text[],
  cancellation_policy text,
  available_from      date,
  available_to        date,
  max_travellers      integer,
  operator_name       text,
  operator_city       text,
  -- What Premium members get off: 2%, or Batasari's whole commission
  -- on this package if that is less.
  member_discount_percent numeric,
  -- Set while the package is still members-only.
  members_first_until timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    pk.id, pk.title, pk.destination, pk.from_city, pk.summary,
    pk.description, pk.days, pk.nights, pk.price,
    pk.inclusions, pk.exclusions, pk.cancellation_policy,
    pk.available_from, pk.available_to, pk.max_travellers,
    coalesce(nullif(trim(p.display_name), ''), p.legal_name),
    p.city,
    least(2, pk.commission_percent),
    case when pk.public_at > now() then pk.public_at end
  from public.packages pk
  join public.partners p on p.id = pk.partner_id
  where pk.status = 'live'
    and p.status = 'approved'
    and p.category = 'package'
    and p.razorpay_account_id is not null
    -- New packages: members first, everyone 24 hours later.
    and (pk.public_at is null or pk.public_at <= now() or public.package_member())
    -- A package whose dates have all passed can't be booked.
    and (pk.available_to is null
         or pk.available_to >= (now() at time zone 'Asia/Kolkata')::date)
    and (
      p_destination is null
      or length(trim(p_destination)) = 0
      or pk.destination ilike '%' || trim(p_destination) || '%'
    )
  order by pk.price, pk.title
  limit greatest(1, least(coalesce(p_limit, 50), 200));
$$;

-- The operator's contact details, for a traveller who has paid for
-- this package. The only way a traveller ever sees them: no other
-- function or policy returns partners.contact_phone or contact_email.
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
    coalesce(nullif(trim(p.display_name), ''), p.legal_name),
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

-- The traveller's own bookings, newest first, with the operator's
-- contact on the paid ones. No commission.
drop function if exists public.my_package_bookings();

create or replace function public.my_package_bookings()
returns table (
  id            uuid,
  package_id    uuid,
  package_title text,
  destination   text,
  days          integer,
  nights        integer,
  travellers    integer,
  total_amount  numeric,
  discount_amount numeric,
  travel_date   date,
  status        text,
  booked_at     timestamptz,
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
    b.id, b.package_id, b.package_title, pk.destination, pk.days, pk.nights,
    b.travellers, b.total_amount, b.discount_amount, b.travel_date, b.status, b.created_at,
    coalesce(nullif(trim(p.display_name), ''), p.legal_name),
    case when b.status in ('paid', 'completed') then p.contact_phone end,
    case when b.status in ('paid', 'completed') then p.contact_email end
  from public.package_bookings b
  join public.packages pk on pk.id = b.package_id
  join public.partners p on p.id = pk.partner_id
  where b.user_id = (select auth.uid())
  order by b.created_at desc
  limit 100;
$$;

-- ============================================================
-- OPERATORS (the partner portal)
-- ============================================================

-- Whether staff have linked the operator's payout account yet. The
-- portal shows "drafts only until then".
create or replace function public.partner_payout_ready()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce((
    select p.razorpay_account_id is not null
    from public.partners p
    where p.id = public.my_package_partner_id()
  ), false);
$$;

-- The operator's own packages, with their commission rate and how many
-- paid bookings each has.
create or replace function public.partner_packages()
returns table (
  id                  uuid,
  title               text,
  destination         text,
  from_city           text,
  summary             text,
  description         text,
  days                integer,
  nights              integer,
  price               numeric,
  commission_percent  numeric,
  inclusions          text[],
  exclusions          text[],
  cancellation_policy text,
  available_from      date,
  available_to        date,
  max_travellers      integer,
  status              text,
  paid_bookings       bigint,
  updated_at          timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    pk.id, pk.title, pk.destination, pk.from_city, pk.summary, pk.description,
    pk.days, pk.nights, pk.price, pk.commission_percent,
    pk.inclusions, pk.exclusions, pk.cancellation_policy,
    pk.available_from, pk.available_to, pk.max_travellers, pk.status,
    (select count(*) from public.package_bookings b
      where b.package_id = pk.id and b.status in ('paid', 'completed')),
    pk.updated_at
  from public.packages pk
  where pk.partner_id = public.my_package_partner_id()
  order by pk.updated_at desc;
$$;

-- Add (p_id null) or edit one of the operator's packages. A new one is
-- a draft; partner_package_set_status puts it live. Owners and
-- managers only - the "staff" role on an operator's team can look but
-- not change prices.
create or replace function public.partner_package_save(
  p_id                  uuid,
  p_title               text,
  p_destination         text,
  p_from_city           text,
  p_summary             text,
  p_description         text,
  p_days                integer,
  p_nights              integer,
  p_price               numeric,
  p_inclusions          text[],
  p_exclusions          text[],
  p_cancellation_policy text,
  p_available_from      date,
  p_available_to        date,
  p_max_travellers      integer
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner uuid := public.my_package_partner_id();
  v_id      uuid;
begin
  if v_partner is null then
    raise exception 'only an approved package operator can do this';
  end if;

  if coalesce(public.my_partner_role(), '') not in ('owner', 'manager') then
    raise exception 'only the owner or a manager can change packages';
  end if;

  if length(trim(coalesce(p_title, ''))) < 3 then
    raise exception 'give the package a title';
  end if;

  if length(trim(coalesce(p_destination, ''))) < 2 then
    raise exception 'say where the package goes';
  end if;

  if p_days is null or p_days < 1 or p_days > 60 then
    raise exception 'days must be between 1 and 60';
  end if;

  if p_nights is not null and (p_nights < 0 or p_nights > 60) then
    raise exception 'nights must be between 0 and 60';
  end if;

  if p_price is null or p_price < 1 or p_price > 500000 then
    raise exception 'the price per person must be between 1 and 5,00,000 rupees';
  end if;

  if p_max_travellers is not null and (p_max_travellers < 1 or p_max_travellers > 100) then
    raise exception 'the most travellers must be between 1 and 100';
  end if;

  if p_available_from is not null and p_available_to is not null
     and p_available_to < p_available_from then
    raise exception 'the last date is before the first date';
  end if;

  if p_id is null then
    insert into public.packages (
      partner_id, title, destination, from_city, summary, description,
      days, nights, price, inclusions, exclusions, cancellation_policy,
      available_from, available_to, max_travellers
    ) values (
      v_partner,
      left(trim(p_title), 120),
      left(trim(p_destination), 80),
      nullif(left(trim(coalesce(p_from_city, '')), 80), ''),
      nullif(left(trim(coalesce(p_summary, '')), 200), ''),
      nullif(left(trim(coalesce(p_description, '')), 4000), ''),
      p_days, p_nights, round(p_price, 2),
      public.package_lines(p_inclusions),
      public.package_lines(p_exclusions),
      nullif(left(trim(coalesce(p_cancellation_policy, '')), 2000), ''),
      p_available_from, p_available_to, p_max_travellers
    )
    returning id into v_id;
  else
    update public.packages set
      title               = left(trim(p_title), 120),
      destination         = left(trim(p_destination), 80),
      from_city           = nullif(left(trim(coalesce(p_from_city, '')), 80), ''),
      summary             = nullif(left(trim(coalesce(p_summary, '')), 200), ''),
      description         = nullif(left(trim(coalesce(p_description, '')), 4000), ''),
      days                = p_days,
      nights              = p_nights,
      price               = round(p_price, 2),
      inclusions          = public.package_lines(p_inclusions),
      exclusions          = public.package_lines(p_exclusions),
      cancellation_policy = nullif(left(trim(coalesce(p_cancellation_policy, '')), 2000), ''),
      available_from      = p_available_from,
      available_to        = p_available_to,
      max_travellers      = p_max_travellers
    where id = p_id
      and partner_id = v_partner
    returning id into v_id;

    if v_id is null then
      raise exception 'package not found';
    end if;
  end if;

  return v_id;
end;
$$;

-- Draft, live or paused. Going live is checked by
-- packages_require_payout_account.
create or replace function public.partner_package_set_status(
  p_id     uuid,
  p_status text
)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner uuid := public.my_package_partner_id();
  v_id      uuid;
begin
  if v_partner is null then
    raise exception 'only an approved package operator can do this';
  end if;

  if coalesce(public.my_partner_role(), '') not in ('owner', 'manager') then
    raise exception 'only the owner or a manager can change packages';
  end if;

  if coalesce(p_status, '') not in ('draft', 'live', 'paused') then
    raise exception 'unknown status';
  end if;

  update public.packages
  set status = p_status
  where id = p_id
    and partner_id = v_partner
  returning id into v_id;

  if v_id is null then
    raise exception 'package not found';
  end if;

  return p_status;
end;
$$;

-- Paid bookings of the operator's packages, with the traveller's name,
-- phone and email - what the operator needs to run the trip.
create or replace function public.partner_package_bookings()
returns table (
  id                uuid,
  package_id        uuid,
  package_title     text,
  travellers        integer,
  travel_date       date,
  total_amount      numeric,
  commission_amount numeric,
  operator_amount   numeric,
  status            text,
  booked_at         timestamptz,
  traveller_name    text,
  traveller_phone   text,
  traveller_email   text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    b.id, b.package_id, b.package_title, b.travellers, b.travel_date,
    b.total_amount, b.commission_amount, b.operator_amount, b.status,
    b.created_at,
    coalesce(nullif(trim(pr.full_name), ''), 'Traveller'),
    coalesce(nullif(trim(pr.phone), ''), nullif(trim(u.phone), '')),
    coalesce(nullif(trim(pr.email), ''), u.email)
  from public.package_bookings b
  join public.packages pk on pk.id = b.package_id
  left join public.profiles pr on pr.id = b.user_id
  left join auth.users u on u.id = b.user_id
  where pk.partner_id = public.my_package_partner_id()
    and b.status in ('paid', 'completed', 'cancelled', 'refunded')
  order by b.created_at desc
  limit 300;
$$;

-- ============================================================
-- STAFF (the staff console)
-- ============================================================

-- Links an operator's Razorpay Route account, after Razorpay has
-- checked them. Null clears it (and their live packages stop selling:
-- browse_packages and the server both need it).
create or replace function public.staff_partner_set_payout_account(
  p_partner_id uuid,
  p_account    text
)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_account text := nullif(trim(coalesce(p_account, '')), '');
begin
  if not public.is_staff() then
    raise exception 'staff only';
  end if;

  if v_account is not null and v_account !~ '^acc_[A-Za-z0-9]{10,20}$' then
    raise exception 'a Razorpay linked account id looks like acc_ followed by letters and numbers';
  end if;

  update public.partners
  set razorpay_account_id = v_account
  where id = p_partner_id;

  if not found then
    raise exception 'partner not found';
  end if;

  return v_account;
end;
$$;

-- One operator's packages, for review.
create or replace function public.staff_partner_packages(p_partner_id uuid)
returns table (
  id                 uuid,
  title              text,
  destination        text,
  days               integer,
  price              numeric,
  commission_percent numeric,
  status             text,
  paid_bookings      bigint,
  updated_at         timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    pk.id, pk.title, pk.destination, pk.days, pk.price, pk.commission_percent,
    pk.status,
    (select count(*) from public.package_bookings b
      where b.package_id = pk.id and b.status in ('paid', 'completed')),
    pk.updated_at
  from public.packages pk
  where public.is_staff()
    and pk.partner_id = p_partner_id
  order by pk.updated_at desc;
$$;

-- Batasari's cut of one package, as agreed with the operator.
create or replace function public.staff_package_set_commission(
  p_package_id uuid,
  p_percent    numeric
)
returns numeric
language plpgsql
security definer
set search_path to ''
as $$
begin
  if not public.is_staff() then
    raise exception 'staff only';
  end if;

  if p_percent is null or p_percent < 0 or p_percent > 30 then
    raise exception 'commission must be between 0 and 30 percent';
  end if;

  update public.packages
  set commission_percent = round(p_percent, 2)
  where id = p_package_id;

  if not found then
    raise exception 'package not found';
  end if;

  return round(p_percent, 2);
end;
$$;

-- Staff can pause a package that should not be selling (or put it
-- back); going live is still checked by the trigger.
create or replace function public.staff_package_set_status(
  p_package_id uuid,
  p_status     text
)
returns text
language plpgsql
security definer
set search_path to ''
as $$
begin
  if not public.is_staff() then
    raise exception 'staff only';
  end if;

  if coalesce(p_status, '') not in ('draft', 'live', 'paused') then
    raise exception 'unknown status';
  end if;

  update public.packages
  set status = p_status
  where id = p_package_id;

  if not found then
    raise exception 'package not found';
  end if;

  return p_status;
end;
$$;

-- ============================================================
-- WHO MAY CALL WHAT
-- ============================================================

revoke all on function public.my_package_partner_id() from public, anon, authenticated;
revoke all on function public.package_member() from public, anon, authenticated;
revoke all on function public.packages_guard() from public, anon, authenticated;
revoke all on function public.packages_require_payout_account() from public, anon, authenticated;
revoke all on function public.browse_packages(text, integer) from public;
revoke all on function public.package_booking_contact(uuid) from public, anon;
revoke all on function public.my_package_bookings() from public, anon;
revoke all on function public.partner_payout_ready() from public, anon;
revoke all on function public.partner_packages() from public, anon;
revoke all on function public.partner_package_save(uuid, text, text, text, text, text, integer, integer, numeric, text[], text[], text, date, date, integer) from public, anon;
revoke all on function public.partner_package_set_status(uuid, text) from public, anon;
revoke all on function public.partner_package_bookings() from public, anon;
revoke all on function public.staff_partner_set_payout_account(uuid, text) from public, anon;
revoke all on function public.staff_partner_packages(uuid) from public, anon;
revoke all on function public.staff_package_set_commission(uuid, numeric) from public, anon;
revoke all on function public.staff_package_set_status(uuid, text) from public, anon;

grant execute on function public.browse_packages(text, integer) to anon, authenticated;
grant execute on function public.package_booking_contact(uuid) to authenticated;
grant execute on function public.my_package_bookings() to authenticated;
grant execute on function public.partner_payout_ready() to authenticated;
grant execute on function public.partner_packages() to authenticated;
grant execute on function public.partner_package_save(uuid, text, text, text, text, text, integer, integer, numeric, text[], text[], text, date, date, integer) to authenticated;
grant execute on function public.partner_package_set_status(uuid, text) to authenticated;
grant execute on function public.partner_package_bookings() to authenticated;
grant execute on function public.staff_partner_set_payout_account(uuid, text) to authenticated;
grant execute on function public.staff_partner_packages(uuid) to authenticated;
grant execute on function public.staff_package_set_commission(uuid, numeric) to authenticated;
grant execute on function public.staff_package_set_status(uuid, text) to authenticated;

-- Confirm. Expect three trues.
select
  to_regclass('public.packages') is not null         as packages_table,
  to_regclass('public.package_bookings') is not null as bookings_table,
  exists (select 1 from information_schema.columns
          where table_schema = 'public' and table_name = 'partners'
            and column_name = 'razorpay_account_id')  as payout_account_column;
