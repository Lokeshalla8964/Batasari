-- Applied as migration bookings_grants.
--
-- The table was created without grants, so even the backend's service
-- role got "permission denied" and no verified payment was ever
-- recorded. Row-level security still decides which rows each user
-- sees (own bookings; staff all).
grant select, insert, update on table public.bookings to service_role;
grant select, update on table public.bookings to authenticated;
