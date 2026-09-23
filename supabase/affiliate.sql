-- ============================================================
-- AFFILIATE PARTNERS AND CLICKS
-- ============================================================
--
-- Batasari sells bus seats itself. It does not sell hotels, trains, or
-- the routes no operator covers - and a traveller planning a trip
-- needs those anyway. The booking buttons for those send the person to
-- a partner, and where a programme has approved Batasari, that click
-- carries a tag and earns a commission.
--
-- WHY THIS IS A TABLE AND NOT A CONSTANT IN THE APP
-- -------------------------------------------------
-- Approvals arrive one at a time and on nobody's schedule: Awin
-- approves the network, then Booking.com approves separately, then
-- FlixBus. EarnKaro and Cuelinks may never approve links opened from
-- inside an app at all.
--
-- If a partner's URL lived in the app, every one of those events would
-- be a release, a review, and a wait for people to update - to change
-- one string. Here it is a row. The app only ever knows a slug.
--
-- It also means the buttons can ship BEFORE any approval: a partner
-- with no tag redirects to the plain merchant URL, which is a working
-- button that simply earns nothing yet.

create table if not exists public.affiliate_partners (
  -- What the app asks for: /go/redbus, /go/booking. Never a URL from
  -- the client - see the redirect handler for why that matters.
  slug text primary key check (slug ~ '^[a-z0-9-]{2,40}$'),

  name text not null,

  -- What this partner sells, so the app can ask for "the hotel
  -- partner" without knowing which company that is this month.
  kind text not null check (kind in ('bus', 'hotel', 'train', 'flight', 'other')),

  -- 'live' partners are used. 'pending' ones are configured while the
  -- application is in review and ignored until then. 'off' is a
  -- partner deliberately withdrawn - kept rather than deleted so the
  -- clicks it already earned still resolve to something.
  status text not null default 'pending'
    check (status in ('pending', 'live', 'off')),

  -- The destination, with {placeholders} the server fills from
  -- whitelisted query parameters. Example:
  --   https://www.redbus.in/bus-tickets/{from}-to-{to}?onward={date}
  --
  -- Placeholders are optional: a partner whose deep links do not
  -- survive conversion (EarnKaro and Cuelinks hand back a converted
  -- URL that may not keep a search path) gets a template with none,
  -- and the traveller lands on the merchant's home page. That is a
  -- worse button, not a broken one.
  url_template text not null,

  -- Appended verbatim once the programme has approved us: the
  -- affiliate id, the campaign id, whatever the network calls it.
  tag_params jsonb not null default '{}'::jsonb,

  -- The parameter this network uses to carry our own reference back
  -- to us on conversion - Awin's clickref, for instance. When set,
  -- the trip id travels with the click, which is what makes
  -- "this trip earned a booking" answerable later.
  click_ref_param text,

  notes text,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- "The live hotel partner" - the only question the app asks.
create index if not exists affiliate_partners_kind_idx
  on public.affiliate_partners (kind)
  where status = 'live';

-- ============================================================
-- CLICKS
-- ============================================================
--
-- One row per outbound click. Not analytics for its own sake: the
-- number that matters to a bus or hotel API partner later is "this
-- many people left Batasari intending to book, on this many trips",
-- and there is no way to reconstruct that after the fact.
--
-- Deliberately thin. No IP, no user agent, no fingerprint - none of it
-- is needed to answer that question, and collecting it would mean
-- saying so in the privacy policy.

create table if not exists public.affiliate_clicks (
  id uuid primary key default gen_random_uuid(),

  partner_slug text not null references public.affiliate_partners (slug),

  -- Null for a signed-out visitor on the web. A click is worth
  -- counting either way.
  user_id uuid references auth.users (id) on delete set null,

  -- Which trip the button was on, when it was on one.
  trip_id text,

  -- The route and date the button carried, as sent. Useful for
  -- knowing which routes people try to book, which is the same
  -- evidence an API partner asks for.
  params jsonb not null default '{}'::jsonb,

  created_at timestamptz not null default now()
);

create index if not exists affiliate_clicks_partner_idx
  on public.affiliate_clicks (partner_slug, created_at desc);

create index if not exists affiliate_clicks_trip_idx
  on public.affiliate_clicks (trip_id, created_at desc)
  where trip_id is not null;

-- ============================================================
-- RLS
-- ============================================================
--
-- Both tables are written and read by the backend with the
-- service_role key, which bypasses RLS. The policies below exist for
-- what the app and staff can see directly.

alter table public.affiliate_partners enable row level security;
alter table public.affiliate_clicks   enable row level security;

-- The app needs to know a live partner exists for a kind, so it can
-- show "Find stays" rather than a button that goes nowhere. It does
-- not need the tag - that is the thing worth stealing, and it is
-- appended server-side on redirect.
drop policy if exists affiliate_partners_select on public.affiliate_partners;
create policy affiliate_partners_select on public.affiliate_partners
  for select to authenticated
  using (status = 'live' or public.is_staff());

-- Clicks are staff-only. A traveller has no reason to read anybody's
-- click history, including their own.
drop policy if exists affiliate_clicks_select on public.affiliate_clicks;
create policy affiliate_clicks_select on public.affiliate_clicks
  for select to authenticated
  using (public.is_staff());

-- No insert or update policy anywhere on purpose. A client that could
-- write affiliate_partners could point a Batasari booking button at
-- any site it liked, which is a phishing page with our name on it.

-- ============================================================
-- SEED
-- ============================================================
--
-- Real destinations, no tags yet - exactly the state before any
-- programme has approved anything. These work today as plain links
-- and start earning when the tag columns are filled in.
--
-- redBus is deliberately absent: Batasari sells bus seats itself, and
-- a button sending the traveller to a competitor to buy the same seat
-- costs a booking to earn a referral fee.

insert into public.affiliate_partners (slug, name, kind, status, url_template, notes)
values
  (
    'booking',
    'Booking.com',
    'hotel',
    'pending',
    'https://www.booking.com/searchresults.html?ss={to}&checkin={date}&checkout={date_end}',
    'Awin. Network approval first, then Booking.com approves separately. Up to 4%. clickref carries the trip id once live.'
  ),
  (
    'irctc',
    'IRCTC',
    'train',
    'live',
    'https://www.irctc.co.in/nget/train-search',
    'No affiliate programme. A plain link, live because it is useful - it will never earn anything.'
  )
on conflict (slug) do nothing;

comment on table public.affiliate_partners is
  'Outbound booking partners. The app knows only a slug; the URL, the '
  'tag and whether a partner is live at all are decided here, so an '
  'approval or a partner swap costs a row, not an app release.';

-- Confirm.
select slug, kind, status from public.affiliate_partners order by slug;
