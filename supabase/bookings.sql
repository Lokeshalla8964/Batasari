-- ============================================================
-- BOOKINGS
-- ============================================================
--
-- Batasari can currently take a real, signature-verified payment and
-- keep no record of it. payment_screen.dart receives the verified
-- payment id and discards it; the booking reference on the PDF is
-- generated on the phone; the trip itself lives in SharedPreferences.
-- Clear the app data and the booking is gone - and there is nothing
-- server-side for staff to look up when the customer rings quoting
-- that reference.
--
-- This is the record that should have existed.
--
-- Written by the backend with the service_role key, never by the app.
-- The app cannot be trusted about what was paid: the amount comes from
-- the Razorpay order, which the server priced and Razorpay stored, and
-- the row is only written after the signature has been verified.
--
-- Provider-agnostic on purpose
-- ----------------------------
-- Columns are provider / provider_order_id / provider_payment_id
-- rather than razorpay_*. Razorpay is the right choice today and there
-- is no plan to move, but if that ever changes it should cost one
-- write path in server.js, not a migration against a table holding
-- real payment history.

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),

  -- What the customer quotes at you on the phone. Generated here so it
  -- exists in exactly one place; the app used to invent its own, which
  -- meant the number on the PDF matched nothing.
  reference text not null unique,

  user_id uuid not null references auth.users (id) on delete cascade,

  provider          text not null default 'razorpay',
  provider_order_id text not null,

  -- Unique, so a retried verify for the same payment updates nothing
  -- and inserts nothing. Razorpay's client callback can fire more than
  -- once, and a double row here means a double booking.
  provider_payment_id text not null unique,

  -- Rupees, from the verified order. Never from the client.
  amount   numeric(10, 2) not null check (amount >= 0),
  currency text not null default 'INR',

  status text not null default 'paid'
    check (status in ('paid', 'refunded', 'cancelled', 'failed')),

  -- A snapshot of what was bought, not a live join. A booking is a
  -- record of an agreement made on a particular day: if a fare changes
  -- or a destination is renamed afterwards, this row must still say
  -- what the traveller actually paid for.
  from_city   text,
  destination text,
  trip_date   date,
  travellers  integer check (travellers is null or travellers > 0),

  -- Fee and component breakdown as priced at the time.
  items jsonb not null default '{}'::jsonb,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists bookings_user_id_idx
  on public.bookings (user_id, created_at desc);

create index if not exists bookings_reference_idx
  on public.bookings (reference);

-- ============================================================
-- RLS
-- ============================================================

alter table public.bookings enable row level security;

-- A traveller sees their own bookings. Staff see all of them, because
-- answering "where is my ticket" is most of what support does.
drop policy if exists bookings_select on public.bookings;
create policy bookings_select on public.bookings
  for select to authenticated
  using (user_id = (select auth.uid()) or public.is_staff());

-- Deliberately no insert or update policy for authenticated users.
--
-- Nothing the app sends can create or alter a booking. The backend
-- writes these with the service_role key, which bypasses RLS entirely,
-- and it only does so after verifying the payment signature. A client
-- that could insert here could book itself a free ticket.
drop policy if exists bookings_staff_write on public.bookings;
create policy bookings_staff_write on public.bookings
  for update to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- ============================================================
-- REFERENCES
-- ============================================================

-- Short, unambiguous, sayable down a phone line.
--
-- No I, O, 0 or 1 - "BTS-I0" read aloud is a coin toss, and support
-- calls are where this string actually gets used. Eight characters
-- from a 32-symbol alphabet is ~1e12 combinations, so collisions are
-- not a practical concern, and the unique constraint catches one
-- anyway.
create or replace function public.generate_booking_reference()
returns text
language plpgsql
volatile
as $$
declare
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  candidate text;
  i integer;
begin
  loop
    candidate := 'BTS-';

    for i in 1..8 loop
      candidate := candidate ||
        substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;

    exit when not exists (
      select 1 from public.bookings b where b.reference = candidate
    );
  end loop;

  return candidate;
end;
$$;

-- ============================================================
-- LOOKUP
-- ============================================================

-- What support uses: find a booking by the reference the customer read
-- out. Staff only - the reference is short enough to guess at, so this
-- must not be open to every signed-in user.
create or replace function public.booking_by_reference(p_reference text)
returns setof public.bookings
language sql
stable
security definer
set search_path to ''
as $$
  select *
  from public.bookings
  where public.is_staff()
    and upper(reference) = upper(trim(p_reference));
$$;

grant execute on function public.booking_by_reference(text) to authenticated;

-- Confirm. Expect zero rows.
select count(*) as bookings from public.bookings;
