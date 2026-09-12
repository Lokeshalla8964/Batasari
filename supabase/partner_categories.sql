-- ============================================================
-- ADD THE "PACKAGE" PARTNER CATEGORY
-- ============================================================
--
-- partner_portal.sql shipped with five categories - hotel, transport,
-- activity, rental, other - chosen before anyone had drawn what the
-- portal's front door looks like.
--
-- The front door turns out to be one tile per kind of business, and
-- one of those tiles is "Private Packages": operators who sell a
-- finished trip rather than a seat or a room - a three-day Araku tour,
-- transport and stay and sightseeing priced as one thing. That is not
-- an "activity" (a single paid thing to do at a destination) and it is
-- certainly not "other". A partner who picks their own category wrong
-- because the right one is missing is a partner nobody can filter for
-- later.
--
-- Safe to run more than once, and safe on a table with rows: this only
-- widens what is allowed. No existing value stops being valid.

alter table public.partners
  drop constraint if exists partners_category_check;

alter table public.partners
  add constraint partners_category_check
  check (category in (
    'hotel',
    'transport',
    'package',
    'activity',
    'rental',
    'other'
  ));

-- Confirm. Expect the six values above.
select pg_get_constraintdef(oid) as category_constraint
from pg_constraint
where conrelid = 'public.partners'::regclass
  and conname = 'partners_category_check';
