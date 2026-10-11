-- ============================================================
-- v9c: the first-time app tour is shown once per account
-- ============================================================
--
-- New travellers get a short tour of the app the first time they reach
-- Home: what each tab and button is for. It must not come back every
-- time, and not again on a new phone or on the website, so "seen" is
-- kept on the account, not only on the device.
--
-- tour_seen_at: when they finished or skipped it; null = not yet.
-- People who already use the app are marked as seen, so only new
-- accounts get it. Anyone can replay it from Settings; replaying
-- doesn't need this column.
--
-- Each person can set only their own (the existing "update own
-- profile" policy), and only this column is added to what they may
-- update.

alter table public.profiles
  add column if not exists tour_seen_at timestamptz;

comment on column public.profiles.tour_seen_at is
  'When this person finished or skipped the first-time app tour; null = show it. Set by the app.';

update public.profiles
   set tour_seen_at = now()
 where tour_seen_at is null;

grant update (tour_seen_at) on public.profiles to authenticated;
