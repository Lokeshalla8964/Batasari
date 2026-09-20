-- ============================================================
-- PRIVATE PACKAGES
-- ============================================================
--
-- What an approved package operator actually sells, and what a
-- traveller books.
--
-- Until now Explore's Private packages section could only list
-- operators - a name, a city, and the destinations they said they
-- covered when they applied. Nothing buyable. This is the inventory.
--
-- THE PAYMENT MODEL
-- -----------------
-- A traveller pays a booking amount in the app. That payment unlocks
-- the operator's contact details, and it counts toward the package
-- price - it is not a separate fee on top. The balance is settled with
-- the operator directly.
--
-- So a package carries two numbers: what the whole trip costs, and how
-- much is payable now to secure it. booking_amount is stored per
-- package rather than derived from a percentage, because a percentage
-- is a rule Batasari would be imposing on someone else's product, and
-- operators price deposits differently.
--
-- WHY CONTACT IS GATED ON PAYMENT
-- -------------------------------
-- The whole value Batasari adds here is being the place the
-- introduction happens. An operator's phone number shown for free is
-- an introduction Batasari is not part of, and there would be nothing
-- to stop every booking happening off-platform. The same shape
-- companion trips already use, where a number only appears after a
-- request is accepted - see get_accepted_companion_contact().
--
-- Contact is therefore never a column a client can read. It comes back
-- only through package_booking_contact(), which checks a paid booking
-- exists for that caller and that package.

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

  -- Per person, in rupees. What the whole trip costs.
  price numeric(10, 2) not null check (price > 0),

  -- What the traveller pays in the app to secure it and unlock
  -- contact. Must not exceed the price - a deposit larger than the
  -- thing it is a deposit on is always a mistake, and the database is
  -- the right place to refuse it.
  booking_amount numeric(10, 2) not null
    check (booking_amount > 0),

  constraint packages_booking_amount_within_price
    check (booking_amount <= price),

  -- Free text lists, kept as arrays so the app can render them as
  -- bullets without parsing anything.
  inclusions text[] not null default '{}',
  exclusions text[] not null default '{}',

  -- Null means the operator runs it on request rather than on fixed
  -- dates.
  available_from date,
  available_to   date,

  max_travellers integer check (max_travellers is null or max_travellers > 0),

  -- draft  - the operator is still writing it, nobody sees it
  -- live    - visible to travellers
  -- paused  - hidden without being deleted, bookings kept
  status text not null default 'draft'
    check (status in ('draft', 'live', 'paused')),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists packages_partner_idx on public.packages (partner_id);

create index if not exists packages_live_idx
  on public.packages (destination, price)
  where status = 'live';

-- ============================================================
-- BOOKINGS
-- ============================================================

create table if not exists public.package_bookings (
  id uuid primary key default gen_random_uuid(),

  package_id uuid not null references public.packages (id) on delete restrict,
  user_id    uuid not null references auth.users (id) on delete cascade,

  travellers integer not null check (travellers > 0),

  -- Snapshots, not joins. A booking records an agreement made on a
  -- day: if the operator edits the price afterwards, this row must
  -- still say what was agreed.
  package_title  text not null,
  price_at_booking          numeric(10, 2) not null,
  booking_amount_at_booking numeric(10, 2) not null,

  -- What was actually paid in the app.
  amount_paid numeric(10, 2) not null default 0 check (amount_paid >= 0),

  -- pending   - created, payment not confirmed
  -- paid      - payment verified; contact is unlocked
  -- cancelled - by traveller or operator
  -- completed - trip done
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'cancelled', 'completed')),

  -- Links to the payment record, so a package booking and its money
  -- are one story rather than two.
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

-- Travellers see live packages from approved operators only. A live
-- package belonging to a suspended partner disappears from Explore the
-- moment they are suspended, which is the behaviour you want and is
-- easy to forget to build.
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

-- An operator manages its own, at any status.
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

-- Deliberately no insert or update for travellers. Bookings are
-- written by the backend after a payment is verified, with the
-- service_role key. A client that could insert here could mark itself
-- paid and unlock an operator's number without paying.
drop policy if exists package_bookings_staff_write on public.package_bookings;
create policy package_bookings_staff_write on public.package_bookings
  for update to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- ============================================================
-- WHAT TRAVELLERS SEE
-- ============================================================

-- Live packages with their operator's name attached.
--
-- Deliberately returns no contact details of any kind. The operator's
-- phone and email are not in this result set at all, so no client bug
-- or future edit to a screen can leak them - the same reasoning as
-- public_package_operators().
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
  booking_amount numeric,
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
    pk.days, pk.nights, pk.price, pk.booking_amount,
    pk.inclusions, pk.exclusions,
    pk.available_from, pk.available_to,
    coalesce(p.display_name, p.legal_name) as operator_name,
    p.city as operator_city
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
-- This is the only path to them. There is no policy anywhere that
-- exposes partners.contact_phone or contact_email to a traveller, so
-- the check below is not one of several defences - it is the defence.
--
-- Requires a booking that is this caller's, for this package, and
-- actually paid. A pending booking is someone who started and did not
-- finish, and gets nothing.
create or replace function public.package_booking_contact(p_package_id uuid)
returns table (
  operator_name  text,
  contact_phone  text,
  contact_email  text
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
        and b.status = 'paid'
    );
$$;

grant execute on function public.package_booking_contact(uuid) to authenticated;

-- Confirm. Expect zero packages and zero bookings.
select
  (select count(*) from public.packages)         as packages,
  (select count(*) from public.package_bookings) as package_bookings;
