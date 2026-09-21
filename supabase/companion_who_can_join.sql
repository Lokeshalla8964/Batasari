-- ============================================================
-- WHO A COMPANION TRIP IS OPEN TO
-- ============================================================
--
-- Lets the person posting a trip say who it is for, and lets everyone
-- else filter on it.
--
-- WHY THIS RATHER THAN A GENDER FILTER OVER PROFILES
-- --------------------------------------------------
-- The Connect screen used to carry a gender filter and it was removed
-- deliberately. The reasoning is recorded in connect_screen.dart and
-- still holds: it filtered on self-declared, unverified data, which in
-- an app that goes on to reveal phone numbers reads as a safety
-- feature without being one. Anybody can set their profile to any
-- gender, so a "women only" list built that way is a promise nothing
-- keeps.
--
-- This is a different thing. It is the poster stating their own
-- boundary for their own trip - and because every join already goes
-- through request-and-accept, the poster sees who asked and decides
-- personally. The enforcement is a human looking at a request, which
-- is real, rather than a database comparing two unverified strings,
-- which is not.
--
-- So the column below is a preference attached to a trip, never a
-- claim about who anybody is. Nothing here filters people.

alter table public.companion_trips
  add column if not exists who_can_join text not null default 'anyone'
  check (who_can_join in ('anyone', 'women_only', 'men_only'));

-- Browsing filters on this constantly once it exists.
create index if not exists companion_trips_who_can_join_idx
  on public.companion_trips (who_can_join, status)
  where status = 'open';

comment on column public.companion_trips.who_can_join is
  'The poster''s stated preference for their own trip. Not a verified '
  'claim about anyone, and not enforced by the database - every join '
  'still goes through request-and-accept, where the poster decides.';

-- Confirm. Existing trips default to 'anyone', which is what they
-- were implicitly before this column existed.
select who_can_join, count(*)
from public.companion_trips
group by who_can_join;
