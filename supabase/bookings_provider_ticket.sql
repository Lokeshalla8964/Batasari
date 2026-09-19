-- ============================================================
-- TICKET IDENTIFIERS ON BOOKINGS
-- ============================================================
--
-- bookings was built around the payment: who paid, how much, which
-- Razorpay order. That is half a booking. The other half is the ticket
-- the money bought, and there was nowhere to put it.
--
-- A ZuelPay booking returns three identifiers and they are not
-- interchangeable:
--
--   pnr            what the passenger shows the driver
--   ets_ticket_no  what cancelTicket needs - and the ONLY one that
--                  works there
--   provider_txn_id  ZuelPay's own transaction id, for disputes
--
-- Storing only the PNR - the one that looks like the important one -
-- would leave every ticket uncancellable through the API. Support
-- would be reduced to emailing the provider with a passenger name.
--
-- api_mode is here for a blunter reason: a sandbox booking must never
-- be mistaken for one somebody can travel on. ZuelPay returns TEST or
-- LIVE on every booking, and while the integration is in sandbox every
-- row written will say TEST. Better recorded than inferred from a date.

alter table public.bookings
  add column if not exists pnr             text,
  add column if not exists ets_ticket_no   text,
  add column if not exists provider_txn_id text,
  add column if not exists api_mode        text,
  -- What Batasari actually earned, as the provider reported it at
  -- booking time. Not assumed from a flat rate: ZuelPay's own test
  -- data ranges from 0% to 9% between operators on one route.
  add column if not exists commission_percent numeric(5, 2);

-- Support looks tickets up by the number the customer reads out, and
-- that is the PNR, not our reference.
create index if not exists bookings_pnr_idx
  on public.bookings (pnr)
  where pnr is not null;

-- Confirm.
select column_name
from information_schema.columns
where table_schema = 'public'
  and table_name = 'bookings'
  and column_name in ('pnr', 'ets_ticket_no', 'provider_txn_id',
                      'api_mode', 'commission_percent')
order by column_name;
