-- ============================================================
-- GUIDES (12 Dec 2026)
-- ============================================================
--
-- Run once in the Supabase SQL Editor, AFTER partner_trek_documents.sql.
-- Safe to run twice.
--
-- A traveller books a guide for a full day or half a day, for one
-- price for the whole group, and pays in the app. The guide's phone
-- number unlocks after payment, exactly like a private package.
--
-- Who can list guides (Lokesh, 12 Dec 2026: "Both"):
--   * a single guide signs up himself ("Guide" on the partner portal),
--     and has one profile - his own;
--   * an Activities partner (a trek company) adds its guides, and is
--     paid for them.
-- Batasari's team checks every guide profile before it is shown.
--
-- Booking (Lokesh: "Pay and book at once"): the slot is held for 20
-- minutes while the traveller pays, then it is theirs. A full day takes
-- the morning and the afternoon; a half day takes one of them. Two
-- people can never pay for the same slot: guide_slots has one row per
-- guide, day and half, and its primary key refuses a second.
--
-- Cancelling (Lokesh: "Free up to 24 hours before"): a traveller gets a
-- full refund up to 24 hours before the start; if the guide cancels,
-- the traveller always gets a full refund. Refunds are made by the
-- server (backend/guides.js) through Razorpay; this file records them.
--
-- The tables are closed to the app, the website and the portals; they
-- go through the functions below, which decide who may do what.

-- Once guide_days_tips.sql (14 Dec 2026: 1 to 3 days, tips) has run,
-- this file must not run again: it would put back the 1-day versions of
-- the booking functions. Stop before anything changes.
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'guide_bookings'
               and column_name = 'days') then
    raise exception 'guide_days_tips.sql has already run, so guides.sql must not run again. Nothing was changed.';
  end if;
end;
$$;

-- ============================================================
-- A GUIDE CAN SIGN UP
-- ============================================================

alter table public.partners drop constraint if exists partners_category_check;
alter table public.partners add constraint partners_category_check
  check (category = any (array['hotel', 'transport', 'package', 'activity',
                               'rental', 'guide', 'other']));

-- ============================================================
-- GUIDE PROFILES
-- ============================================================

create table if not exists public.guides (
  id uuid primary key default gen_random_uuid(),

  -- Who is paid for this guide: the guide himself, or his trek company.
  partner_id uuid not null references public.partners (id) on delete cascade,

  full_name    text not null,
  -- In the public guide-photos bucket, under the uploader's own folder.
  photo_path   text,
  about        text,
  places       text[] not null default '{}',
  languages    text[] not null default '{}',
  specialities text[] not null default '{}',
  experience_years integer not null default 0,
  -- The most people one booking may bring.
  max_group    integer not null default 10,

  -- One price for the whole group, in rupees. No half-day price means
  -- the guide only takes full days.
  price_full_day numeric(10, 2) not null,
  price_half_day numeric(10, 2),

  -- Shown to a traveller only after they pay.
  phone text,

  -- Batasari's cut, set by staff (10% unless agreed otherwise).
  commission_percent numeric(5, 2) not null default 10,

  status text not null default 'draft',
  -- Why staff sent it back, shown to the partner.
  review_note text,
  -- Set when Batasari's team has checked this person's documents.
  approved_at timestamptz,
  approved_by uuid references auth.users (id),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint guides_status_check
    check (status in ('draft', 'review', 'live', 'paused', 'rejected')),
  constraint guides_commission_check
    check (commission_percent >= 0 and commission_percent <= 30),
  constraint guides_sane check (
    char_length(btrim(full_name)) between 2 and 80
    and (about is null or char_length(about) <= 1000)
    and cardinality(places) <= 15
    and cardinality(languages) <= 10
    and cardinality(specialities) <= 10
    and experience_years between 0 and 60
    and max_group between 1 and 50
    and price_full_day > 0 and price_full_day <= 100000
    and (price_half_day is null
         or (price_half_day > 0 and price_half_day <= price_full_day))
    and (phone is null or phone ~ '^\+?[0-9]{10,13}$')
    and (photo_path is null or char_length(photo_path) <= 300)
    and (review_note is null or char_length(review_note) <= 500)
  )
);

create index if not exists guides_partner_idx on public.guides (partner_id);

-- A guide's documents, when his trek company uploads them after applying.
alter table public.partner_documents
  add column if not exists guide_id uuid references public.guides (id) on delete set null;

-- Days a guide is not free.
create table if not exists public.guide_days_off (
  guide_id uuid not null references public.guides (id) on delete cascade,
  day      date not null,
  primary key (guide_id, day)
);

-- ============================================================
-- BOOKINGS
-- ============================================================

create table if not exists public.guide_bookings (
  id uuid primary key default gen_random_uuid(),

  guide_id uuid not null references public.guides (id) on delete restrict,
  user_id  uuid not null references auth.users (id) on delete cascade,

  day        date not null,
  slot       text not null check (slot in ('full', 'morning', 'afternoon')),
  group_size integer not null check (group_size between 1 and 50),

  -- Snapshots: a later change to the profile must not rewrite what
  -- somebody already paid for.
  guide_name       text not null,
  price_at_booking numeric(10, 2) not null,

  -- The division, worked out by the server (backend/guides.js).
  total_amount      numeric(10, 2) not null check (total_amount >= 0),
  commission_amount numeric(10, 2) not null check (commission_amount >= 0),
  operator_amount   numeric(10, 2) not null check (operator_amount >= 0),
  discount_amount   numeric(10, 2) not null default 0 check (discount_amount >= 0),
  constraint guide_bookings_split_adds_up
    check (commission_amount + operator_amount = total_amount),

  -- pending: held while the traveller pays (until hold_until).
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'cancelled', 'refunded', 'completed')),
  hold_until timestamptz,

  razorpay_order_id text unique,
  payment_id        text,
  booking_id        uuid unique references public.bookings (id),

  refund_id     text,
  cancelled_at  timestamptz,
  cancelled_by  text check (cancelled_by is null
                            or cancelled_by in ('traveller', 'guide', 'staff', 'system')),
  cancel_reason text check (cancel_reason is null or char_length(cancel_reason) <= 300),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists guide_bookings_user_idx  on public.guide_bookings (user_id, created_at desc);
create index if not exists guide_bookings_guide_idx on public.guide_bookings (guide_id, day);

-- One row per guide, day and half that is taken. The primary key is
-- what makes a double booking impossible.
create table if not exists public.guide_slots (
  guide_id   uuid not null references public.guides (id) on delete cascade,
  day        date not null,
  half       text not null check (half in ('am', 'pm')),
  booking_id uuid not null references public.guide_bookings (id) on delete cascade,
  primary key (guide_id, day, half)
);

create index if not exists guide_slots_booking_idx on public.guide_slots (booking_id);

-- ============================================================
-- ACCESS
-- ============================================================

alter table public.guides         enable row level security;
alter table public.guide_days_off enable row level security;
alter table public.guide_bookings enable row level security;
alter table public.guide_slots    enable row level security;

revoke all on public.guides, public.guide_days_off, public.guide_bookings, public.guide_slots
  from anon, authenticated;

grant select on public.guides, public.guide_days_off to service_role;
grant select, insert, update on public.guide_bookings to service_role;
grant select, insert, delete on public.guide_slots to service_role;

-- Guide photos: public, because travellers see them before booking.
-- A partner's team uploads into its own folder; staff check every
-- photo before the profile is shown.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('guide-photos', 'guide-photos', true, 3145728,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists guide_photos_upload_own on storage.objects;
create policy guide_photos_upload_own on storage.objects
  for insert to authenticated
  with check (bucket_id = 'guide-photos'
              and (storage.foldername(name))[1] = ((select auth.uid()))::text
              and public.my_partner_id() is not null);

drop policy if exists guide_photos_delete_own on storage.objects;
create policy guide_photos_delete_own on storage.objects
  for delete to authenticated
  using (bucket_id = 'guide-photos'
         and (storage.foldername(name))[1] = ((select auth.uid()))::text);

-- ============================================================
-- RULES ON A PROFILE
-- ============================================================

create or replace function public.guides_guard()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_status   text;
  v_category text;
  v_account  text;
begin
  if not public.is_staff() then
    if tg_op = 'INSERT' then
      new.commission_percent := 10;
      new.status := 'draft';
      new.review_note := null;
      new.approved_at := null;
      new.approved_by := null;
    else
      new.commission_percent := old.commission_percent;
      new.partner_id := old.partner_id;
      new.review_note := old.review_note;
      new.approved_at := old.approved_at;
      new.approved_by := old.approved_by;

      -- A different name or face is a different person to check.
      if (new.full_name is distinct from old.full_name
          or new.photo_path is distinct from old.photo_path)
         and old.approved_at is not null
      then
        new.approved_at := null;
        new.approved_by := null;
        new.status := 'review';
      end if;

      if new.status is distinct from old.status then
        if new.status = 'rejected' then
          raise exception 'Only Batasari''s team can do that.';
        end if;

        if new.status = 'live' and new.approved_at is null then
          raise exception 'Our team checks every guide before he is shown. Send the profile for review first.';
        end if;
      end if;
    end if;
  end if;

  -- Travellers get the guide's number after they pay, so not before.
  if new.about ~* '(https?://|www\.|wa\.me|@[a-z0-9]|[0-9][0-9 ()+-]{8,}[0-9])' then
    raise exception 'Leave phone numbers, emails and links out of "About". Travellers get the number after they book.';
  end if;

  if new.status = 'live' then
    select status, category, razorpay_account_id
      into v_status, v_category, v_account
    from public.partners
    where id = new.partner_id;

    if v_status is distinct from 'approved' or v_category not in ('guide', 'activity') then
      raise exception 'Only an approved guide or activity partner can show a guide.';
    end if;

    if v_account is null then
      raise exception 'Payouts are not set up yet, so travellers cannot book this guide. Our team links your bank account first.';
    end if;

    if new.photo_path is null then
      raise exception 'Add a photo first.';
    end if;

    if new.phone is null then
      raise exception 'Add a phone number first.';
    end if;
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists guides_guard_trg on public.guides;
create trigger guides_guard_trg
  before insert or update on public.guides
  for each row execute function public.guides_guard();

-- ============================================================
-- HELPERS
-- ============================================================

-- A list typed into a form, tidied: blanks dropped, trimmed, at most
-- [p_max] items of 60 characters.
create or replace function public.guide_list(p_items text[], p_max integer)
returns text[]
language sql
immutable
set search_path to ''
as $$
  select coalesce(array_agg(left(btrim(l), 60) order by n), '{}')
  from (
    select l, n
    from unnest(coalesce(p_items, '{}')) with ordinality as u(l, n)
    where length(btrim(coalesce(l, ''))) > 0
    order by n
    limit greatest(p_max, 0)
  ) kept;
$$;

-- Today's date in India.
create or replace function public.india_today()
returns date
language sql
stable
set search_path to ''
as $$
  select (now() at time zone 'Asia/Kolkata')::date;
$$;

-- Trips a guide has really done through Batasari: paid, and the day
-- has passed.
create or replace function public.guide_trips_done(p_guide_id uuid)
returns bigint
language sql
stable
security definer
set search_path to ''
as $$
  select count(*)
  from public.guide_bookings b
  where b.guide_id = p_guide_id
    and b.status in ('paid', 'completed')
    and b.day < public.india_today();
$$;

-- The caller's partner id, if it is an approved guide or activity
-- partner and they are past their second factor.
create or replace function public.my_guide_partner_id()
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
    and p.category in ('guide', 'activity')
    and public.is_approved_partner();
$$;

-- Whether a guide's own papers are on file: Aadhaar, guide certificate
-- and first-aid certificate. A single guide uploaded them (and his PAN)
-- when he applied; a trek company uploads them for each guide, either
-- when applying (by name) or later (linked to the profile).
create or replace function public.guide_has_documents(p_guide_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce((
    select count(distinct d.doc_type) = 3
    from public.guides g
    join public.partners p on p.id = g.partner_id
    join public.partner_documents d on d.partner_id = p.id
    where g.id = p_guide_id
      and d.status <> 'rejected'
      and d.doc_type in ('aadhaar', 'guide_certificate', 'first_aid_certificate')
      and (
        (p.category = 'guide' and d.guide_id is null and d.guide_name is null)
        or d.guide_id = g.id
        or lower(btrim(d.guide_name)) = lower(btrim(g.full_name))
      )
  ), false);
$$;

-- ============================================================
-- TRAVELLERS
-- ============================================================

-- Guides travellers can book. First name only, no phone: those come
-- after payment.
drop function if exists public.browse_guides(text, integer);

create or replace function public.browse_guides(
  p_place text default null,
  p_limit integer default 50
)
returns table (
  id               uuid,
  first_name       text,
  photo_path       text,
  about            text,
  places           text[],
  languages        text[],
  specialities     text[],
  experience_years integer,
  max_group        integer,
  price_full_day   numeric,
  price_half_day   numeric,
  trips_done       bigint,
  -- What Premium members get off: 2%, or Batasari's whole commission
  -- if that is less.
  member_discount_percent numeric,
  -- The trek company, when the guide works for one.
  company_name     text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    g.id,
    split_part(btrim(g.full_name), ' ', 1),
    g.photo_path, g.about, g.places, g.languages, g.specialities,
    g.experience_years, g.max_group, g.price_full_day, g.price_half_day,
    public.guide_trips_done(g.id),
    least(2, g.commission_percent),
    case when p.category = 'activity'
         then coalesce(nullif(btrim(p.display_name), ''), p.legal_name) end
  from public.guides g
  join public.partners p on p.id = g.partner_id
  where g.status = 'live'
    and g.approved_at is not null
    and p.status = 'approved'
    and p.category in ('guide', 'activity')
    and p.razorpay_account_id is not null
    and (
      p_place is null
      or length(btrim(p_place)) = 0
      or exists (select 1 from unnest(g.places) pl
                 where pl ilike '%' || btrim(p_place) || '%')
    )
  order by public.guide_trips_done(g.id) desc, g.experience_years desc, g.price_full_day
  limit greatest(1, least(coalesce(p_limit, 50), 200));
$$;

-- Which days and halves are taken, for the calendar. Says only
-- "taken", never by whom.
create or replace function public.guide_busy_days(
  p_guide_id uuid,
  p_from     date,
  p_to       date
)
returns table (
  day             date,
  morning_taken   boolean,
  afternoon_taken boolean,
  day_off         boolean
)
language sql
stable
security definer
set search_path to ''
as $$
  with live_guide as (
    select g.id from public.guides g
    where g.id = p_guide_id and g.status = 'live'
  ),
  span as (
    select greatest(p_from, public.india_today()) as d1,
           least(p_to, greatest(p_from, public.india_today()) + 200) as d2
  ),
  taken as (
    select s.day, s.half
    from public.guide_slots s
    join public.guide_bookings b on b.id = s.booking_id
    join live_guide lg on lg.id = s.guide_id
    cross join span
    where s.day between span.d1 and span.d2
      and (b.status = 'paid' or (b.status = 'pending' and b.hold_until > now()))
  ),
  offs as (
    select o.day
    from public.guide_days_off o
    join live_guide lg on lg.id = o.guide_id
    cross join span
    where o.day between span.d1 and span.d2
  ),
  all_days as (
    select t.day from taken t union select o.day from offs o
  )
  select
    a.day,
    exists (select 1 from taken t where t.day = a.day and t.half = 'am'),
    exists (select 1 from taken t where t.day = a.day and t.half = 'pm'),
    exists (select 1 from offs o where o.day = a.day)
  from all_days a
  order by a.day;
$$;

-- The guide's number (and his company's), once this traveller has paid
-- for a booking with him.
create or replace function public.guide_booking_contact(p_guide_id uuid)
returns table (
  guide_name    text,
  guide_phone   text,
  company_name  text,
  company_phone text,
  company_email text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    g.full_name,
    coalesce(g.phone, p.contact_phone),
    case when p.category = 'activity'
         then coalesce(nullif(btrim(p.display_name), ''), p.legal_name) end,
    case when p.category = 'activity' then p.contact_phone end,
    case when p.category = 'activity' then p.contact_email end
  from public.guides g
  join public.partners p on p.id = g.partner_id
  where g.id = p_guide_id
    and exists (
      select 1 from public.guide_bookings b
      where b.guide_id = p_guide_id
        and b.user_id = (select auth.uid())
        and b.status in ('paid', 'completed')
    );
$$;

-- The traveller's own guide bookings, newest first. The guide's full
-- name and number only on paid ones.
create or replace function public.my_guide_bookings()
returns table (
  id              uuid,
  guide_id        uuid,
  guide_name      text,
  photo_path      text,
  day             date,
  slot            text,
  group_size      integer,
  total_amount    numeric,
  discount_amount numeric,
  status          text,
  booked_at       timestamptz,
  guide_phone     text,
  company_name    text,
  company_phone   text,
  cancelled_by    text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    b.id, b.guide_id,
    case when b.status in ('paid', 'completed') then b.guide_name
         else split_part(btrim(b.guide_name), ' ', 1) end,
    g.photo_path, b.day, b.slot, b.group_size, b.total_amount, b.discount_amount,
    case when b.status = 'paid' and b.day < public.india_today() then 'completed'
         else b.status end,
    b.created_at,
    case when b.status in ('paid', 'completed') then coalesce(g.phone, p.contact_phone) end,
    case when p.category = 'activity'
         then coalesce(nullif(btrim(p.display_name), ''), p.legal_name) end,
    case when b.status in ('paid', 'completed') and p.category = 'activity'
         then p.contact_phone end,
    b.cancelled_by
  from public.guide_bookings b
  join public.guides g on g.id = b.guide_id
  join public.partners p on p.id = g.partner_id
  where b.user_id = (select auth.uid())
    and b.status <> 'pending'
  order by b.created_at desc
  limit 100;
$$;

-- ============================================================
-- PARTNERS (the partner portal)
-- ============================================================

create or replace function public.partner_guides()
returns table (
  id                 uuid,
  full_name          text,
  photo_path         text,
  about              text,
  places             text[],
  languages          text[],
  specialities       text[],
  experience_years   integer,
  max_group          integer,
  price_full_day     numeric,
  price_half_day     numeric,
  phone              text,
  commission_percent numeric,
  status             text,
  review_note        text,
  approved           boolean,
  paid_bookings      bigint,
  upcoming_bookings  bigint,
  has_documents      boolean
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    g.id, g.full_name, g.photo_path, g.about, g.places, g.languages, g.specialities,
    g.experience_years, g.max_group, g.price_full_day, g.price_half_day, g.phone,
    g.commission_percent, g.status, g.review_note, g.approved_at is not null,
    (select count(*) from public.guide_bookings b
      where b.guide_id = g.id and b.status in ('paid', 'completed')),
    (select count(*) from public.guide_bookings b
      where b.guide_id = g.id and b.status = 'paid' and b.day >= public.india_today()),
    public.guide_has_documents(g.id)
  from public.guides g
  where g.partner_id = public.my_guide_partner_id()
  order by g.created_at;
$$;

drop function if exists public.partner_guide_save(uuid, text, text, text, text[], text[], text[], integer, integer, numeric, numeric, text);

create or replace function public.partner_guide_save(
  p_id               uuid,
  p_full_name        text,
  p_photo_path       text,
  p_about            text,
  p_places           text[],
  p_languages        text[],
  p_specialities     text[],
  p_experience_years integer,
  p_max_group        integer,
  p_price_full_day   numeric,
  p_price_half_day   numeric,
  p_phone            text
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner  uuid := public.my_guide_partner_id();
  v_category text;
  v_phone    text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g'), '');
  v_photo    text := nullif(btrim(coalesce(p_photo_path, '')), '');
  v_id       uuid;
begin
  if v_partner is null then
    raise exception 'Only an approved guide or activity partner can do this.';
  end if;

  if coalesce(public.my_partner_role(), '') not in ('owner', 'manager') then
    raise exception 'Only the owner or a manager can change guide profiles.';
  end if;

  select category into v_category from public.partners where id = v_partner;

  if v_photo is not null and (
       not exists (select 1 from storage.objects o
                   where o.bucket_id = 'guide-photos' and o.name = v_photo)
       or not exists (select 1 from public.partner_users pu
                      where pu.partner_id = v_partner
                        and pu.user_id::text = split_part(v_photo, '/', 1))
     )
  then
    raise exception 'The photo is missing. Upload it again.';
  end if;

  if v_phone is not null and v_phone !~ '^\+?[0-9]{10,13}$' then
    raise exception 'Enter a phone number with 10 digits.';
  end if;

  if p_price_full_day is null or p_price_full_day <= 0 then
    raise exception 'Enter the full-day price.';
  end if;

  if p_price_half_day is not null and p_price_half_day > p_price_full_day then
    raise exception 'The half-day price cannot be more than the full-day price.';
  end if;

  if p_id is null then
    if v_category = 'guide' and exists (select 1 from public.guides where partner_id = v_partner) then
      raise exception 'You already have your guide profile. Edit it instead.';
    end if;

    insert into public.guides (
      partner_id, full_name, photo_path, about, places, languages, specialities,
      experience_years, max_group, price_full_day, price_half_day, phone
    )
    values (
      v_partner, btrim(coalesce(p_full_name, '')), v_photo,
      nullif(btrim(coalesce(p_about, '')), ''),
      public.guide_list(p_places, 15), public.guide_list(p_languages, 10),
      public.guide_list(p_specialities, 10),
      coalesce(p_experience_years, 0), coalesce(p_max_group, 10),
      p_price_full_day, p_price_half_day, v_phone
    )
    returning id into v_id;
  else
    update public.guides
    set full_name = btrim(coalesce(p_full_name, '')),
        photo_path = v_photo,
        about = nullif(btrim(coalesce(p_about, '')), ''),
        places = public.guide_list(p_places, 15),
        languages = public.guide_list(p_languages, 10),
        specialities = public.guide_list(p_specialities, 10),
        experience_years = coalesce(p_experience_years, 0),
        max_group = coalesce(p_max_group, 10),
        price_full_day = p_price_full_day,
        price_half_day = p_price_half_day,
        phone = v_phone
    where id = p_id and partner_id = v_partner
    returning id into v_id;

    if v_id is null then
      raise exception 'Guide not found.';
    end if;
  end if;

  return v_id;
end;
$$;

-- Send for review, put live (once checked), pause, or back to draft.
create or replace function public.partner_guide_set_status(p_id uuid, p_status text)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner uuid := public.my_guide_partner_id();
  v_guide   public.guides;
begin
  if v_partner is null then
    raise exception 'Only an approved guide or activity partner can do this.';
  end if;

  if coalesce(public.my_partner_role(), '') not in ('owner', 'manager') then
    raise exception 'Only the owner or a manager can change guide profiles.';
  end if;

  if coalesce(p_status, '') not in ('review', 'live', 'paused', 'draft') then
    raise exception 'Unknown status.';
  end if;

  select * into v_guide from public.guides where id = p_id and partner_id = v_partner;

  if v_guide.id is null then
    raise exception 'Guide not found.';
  end if;

  if p_status = 'review' then
    if v_guide.approved_at is not null then
      raise exception 'This guide is already checked. Put him live instead.';
    end if;
    if v_guide.photo_path is null then raise exception 'Add a photo first.'; end if;
    if v_guide.phone is null then raise exception 'Add a phone number first.'; end if;
    if not public.guide_has_documents(p_id) then
      raise exception 'Upload this guide''s Aadhaar, guide certificate and first-aid certificate first.';
    end if;
  end if;

  update public.guides set status = p_status where id = p_id;

  return p_status;
end;
$$;

-- Mark a day free or not free.
create or replace function public.partner_guide_day_off(p_guide_id uuid, p_day date, p_off boolean)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner uuid := public.my_guide_partner_id();
begin
  if v_partner is null
     or not exists (select 1 from public.guides where id = p_guide_id and partner_id = v_partner)
  then
    raise exception 'Guide not found.';
  end if;

  if coalesce(public.my_partner_role(), '') not in ('owner', 'manager') then
    raise exception 'Only the owner or a manager can change this.';
  end if;

  if p_day is null or p_day < public.india_today() or p_day > public.india_today() + 365 then
    raise exception 'Choose a day from today to a year ahead.';
  end if;

  if p_off then
    if exists (select 1 from public.guide_slots s
               join public.guide_bookings b on b.id = s.booking_id
               where s.guide_id = p_guide_id and s.day = p_day and b.status = 'paid')
    then
      raise exception 'There is a booking that day. If you cannot go, cancel it under Bookings - the traveller gets a full refund.';
    end if;

    insert into public.guide_days_off (guide_id, day) values (p_guide_id, p_day)
    on conflict do nothing;
  else
    delete from public.guide_days_off where guide_id = p_guide_id and day = p_day;
  end if;

  return p_off;
end;
$$;

create or replace function public.partner_guide_days_off(p_guide_id uuid)
returns setof date
language sql
stable
security definer
set search_path to ''
as $$
  select o.day
  from public.guide_days_off o
  join public.guides g on g.id = o.guide_id
  where o.guide_id = p_guide_id
    and g.partner_id = public.my_guide_partner_id()
    and o.day >= public.india_today()
  order by o.day
  limit 400;
$$;

-- Bookings of the partner's guides, with the traveller's contact on the
-- ones still on.
create or replace function public.partner_guide_bookings()
returns table (
  id              uuid,
  guide_id        uuid,
  guide_name      text,
  day             date,
  slot            text,
  group_size      integer,
  total_amount    numeric,
  operator_amount numeric,
  status          text,
  booked_at       timestamptz,
  cancelled_by    text,
  traveller_name  text,
  traveller_phone text,
  traveller_email text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    b.id, b.guide_id, b.guide_name, b.day, b.slot, b.group_size,
    b.total_amount, b.operator_amount,
    case when b.status = 'paid' and b.day < public.india_today() then 'completed'
         else b.status end,
    b.created_at, b.cancelled_by,
    coalesce(nullif(btrim(pr.full_name), ''), 'Traveller'),
    case when b.status = 'paid' then coalesce(nullif(btrim(pr.phone), ''), nullif(btrim(u.phone), '')) end,
    case when b.status = 'paid' then coalesce(nullif(btrim(pr.email), ''), u.email) end
  from public.guide_bookings b
  join public.guides g on g.id = b.guide_id
  left join public.profiles pr on pr.id = b.user_id
  left join auth.users u on u.id = b.user_id
  where g.partner_id = public.my_guide_partner_id()
    and b.status in ('paid', 'completed', 'cancelled', 'refunded')
  order by b.day desc, b.created_at desc
  limit 300;
$$;

-- Whether staff have linked the partner's payout account yet.
create or replace function public.partner_guide_payout_ready()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce((
    select p.razorpay_account_id is not null
    from public.partners p
    where p.id = public.my_guide_partner_id()
  ), false);
$$;

-- ============================================================
-- STAFF (the staff portal)
-- ============================================================

create or replace function public.staff_guides(p_partner_id uuid default null)
returns table (
  id                 uuid,
  partner_id         uuid,
  partner_name       text,
  partner_category   text,
  payout_ready       boolean,
  full_name          text,
  photo_path         text,
  about              text,
  places             text[],
  languages          text[],
  specialities       text[],
  experience_years   integer,
  max_group          integer,
  price_full_day     numeric,
  price_half_day     numeric,
  phone              text,
  commission_percent numeric,
  status             text,
  review_note        text,
  approved_at        timestamptz,
  has_documents      boolean,
  paid_bookings      bigint,
  updated_at         timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    g.id, g.partner_id, coalesce(nullif(btrim(p.display_name), ''), p.legal_name), p.category,
    p.razorpay_account_id is not null,
    g.full_name, g.photo_path, g.about, g.places, g.languages, g.specialities,
    g.experience_years, g.max_group, g.price_full_day, g.price_half_day, g.phone,
    g.commission_percent, g.status, g.review_note, g.approved_at,
    public.guide_has_documents(g.id),
    (select count(*) from public.guide_bookings b
      where b.guide_id = g.id and b.status in ('paid', 'completed')),
    g.updated_at
  from public.guides g
  join public.partners p on p.id = g.partner_id
  where public.staff_can('partners')
    and (p_partner_id is null or g.partner_id = p_partner_id)
  order by (g.status = 'review') desc, g.updated_at desc
  limit 300;
$$;

-- approve (checked; shown at once if payouts are set up), reject (with
-- a reason the partner sees), pause, or live.
create or replace function public.staff_guide_decide(p_id uuid, p_decision text, p_note text default null)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_account text;
  v_status  text;
begin
  if not public.staff_can('partners') then
    raise exception 'staff only';
  end if;

  select p.razorpay_account_id into v_account
  from public.guides g join public.partners p on p.id = g.partner_id
  where g.id = p_id;

  if not found then
    raise exception 'guide not found';
  end if;

  if p_decision = 'approve' then
    v_status := case when v_account is null then 'paused' else 'live' end;
    update public.guides
    set approved_at = now(), approved_by = (select auth.uid()),
        review_note = null, status = v_status
    where id = p_id;
  elsif p_decision = 'reject' then
    if length(btrim(coalesce(p_note, ''))) < 5 then
      raise exception 'Say what the guide needs to fix.';
    end if;
    v_status := 'rejected';
    update public.guides
    set status = 'rejected', review_note = left(btrim(p_note), 500),
        approved_at = null, approved_by = null
    where id = p_id;
  elsif p_decision in ('pause', 'live') then
    v_status := case when p_decision = 'pause' then 'paused' else 'live' end;
    update public.guides set status = v_status where id = p_id;
  else
    raise exception 'unknown decision';
  end if;

  return v_status;
end;
$$;

create or replace function public.staff_guide_set_commission(p_id uuid, p_percent numeric)
returns numeric
language plpgsql
security definer
set search_path to ''
as $$
begin
  if not public.staff_can('partners') then
    raise exception 'staff only';
  end if;

  if p_percent is null or p_percent < 0 or p_percent > 30 then
    raise exception 'commission must be between 0 and 30 percent';
  end if;

  update public.guides set commission_percent = round(p_percent, 2) where id = p_id;

  if not found then
    raise exception 'guide not found';
  end if;

  return round(p_percent, 2);
end;
$$;

-- ============================================================
-- THE SERVER (backend/guides.js, with the service role key)
-- ============================================================

-- Holds a slot while the traveller pays. Fails with a plain message if
-- it is taken or the guide is off that day.
create or replace function public.guide_hold(
  p_guide_id   uuid,
  p_user_id    uuid,
  p_day        date,
  p_slot       text,
  p_group      integer,
  p_guide_name text,
  p_price      numeric,
  p_total      numeric,
  p_commission numeric,
  p_operator   numeric,
  p_discount   numeric,
  p_minutes    integer default 20
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_id uuid;
begin
  -- Holds that ran out free their slots.
  delete from public.guide_slots s
  using public.guide_bookings b
  where s.booking_id = b.id
    and s.guide_id = p_guide_id
    and s.day = p_day
    and b.status = 'pending'
    and b.hold_until <= now();

  if exists (select 1 from public.guide_days_off where guide_id = p_guide_id and day = p_day) then
    raise exception 'The guide is not free that day. Choose another day.';
  end if;

  insert into public.guide_bookings (
    guide_id, user_id, day, slot, group_size, guide_name, price_at_booking,
    total_amount, commission_amount, operator_amount, discount_amount,
    status, hold_until
  )
  values (
    p_guide_id, p_user_id, p_day, p_slot, p_group, p_guide_name, p_price,
    p_total, p_commission, p_operator, p_discount,
    'pending', now() + make_interval(mins => greatest(p_minutes, 1))
  )
  returning id into v_id;

  begin
    insert into public.guide_slots (guide_id, day, half, booking_id)
    select p_guide_id, p_day, h, v_id
    from unnest(case p_slot when 'full' then array['am', 'pm']
                            when 'morning' then array['am']
                            else array['pm'] end) as h;
  exception when unique_violation then
    raise exception 'That time is already booked. Choose another day or half.';
  end;

  return v_id;
end;
$$;

create or replace function public.guide_set_order(p_booking_id uuid, p_order_id text)
returns void
language sql
security definer
set search_path to ''
as $$
  update public.guide_bookings
  set razorpay_order_id = p_order_id, updated_at = now()
  where id = p_booking_id and status = 'pending';
$$;

-- After the payment: 'paid', or 'conflict' when the hold ran out and
-- someone else took the slot meanwhile (the server then refunds).
create or replace function public.guide_confirm(
  p_order_id    text,
  p_payment_id  text,
  p_booking_row uuid
)
returns text
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_b public.guide_bookings;
begin
  select * into v_b from public.guide_bookings
  where razorpay_order_id = p_order_id
  for update;

  if v_b.id is null then
    return 'missing';
  end if;

  if v_b.status in ('paid', 'completed') then
    return 'already';
  end if;

  if v_b.status <> 'pending' then
    return 'not_pending';
  end if;

  update public.guide_bookings
  set payment_id = p_payment_id, booking_id = p_booking_row, updated_at = now()
  where id = v_b.id;

  if not exists (select 1 from public.guide_slots where booking_id = v_b.id) then
    delete from public.guide_slots s
    using public.guide_bookings b
    where s.booking_id = b.id
      and s.guide_id = v_b.guide_id
      and s.day = v_b.day
      and b.status = 'pending'
      and b.hold_until <= now();

    begin
      insert into public.guide_slots (guide_id, day, half, booking_id)
      select v_b.guide_id, v_b.day, h, v_b.id
      from unnest(case v_b.slot when 'full' then array['am', 'pm']
                                when 'morning' then array['am']
                                else array['pm'] end) as h;
    exception when unique_violation then
      return 'conflict';
    end;
  end if;

  update public.guide_bookings
  set status = 'paid', hold_until = null, updated_at = now()
  where id = v_b.id;

  return 'paid';
end;
$$;

-- Cancelled (no money moved) or refunded: the slot is free again.
create or replace function public.guide_release(
  p_booking_id uuid,
  p_status     text,
  p_by         text,
  p_reason     text,
  p_refund_id  text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $$
begin
  if p_status not in ('cancelled', 'refunded') then
    raise exception 'unknown status';
  end if;

  update public.guide_bookings
  set status = p_status,
      cancelled_at = now(),
      cancelled_by = p_by,
      cancel_reason = left(nullif(btrim(coalesce(p_reason, '')), ''), 300),
      refund_id = coalesce(p_refund_id, refund_id),
      hold_until = null,
      updated_at = now()
  where id = p_booking_id;

  delete from public.guide_slots where booking_id = p_booking_id;
end;
$$;

-- Who is asking to cancel, called with the asker's own sign-in:
-- 'traveller', 'guide' (the owner or a manager of the guide's partner),
-- 'staff', or null.
create or replace function public.guide_cancel_role(p_booking_id uuid)
returns text
language sql
stable
security definer
set search_path to ''
as $$
  select case
    when b.user_id = (select auth.uid()) then 'traveller'
    when g.partner_id = public.my_guide_partner_id()
         and coalesce(public.my_partner_role(), '') in ('owner', 'manager') then 'guide'
    when public.staff_can('partners') then 'staff'
  end
  from public.guide_bookings b
  join public.guides g on g.id = b.guide_id
  where b.id = p_booking_id;
$$;

-- ============================================================
-- DOCUMENTS A TREK COMPANY ADDS FOR A GUIDE LATER
-- ============================================================
-- partner_add_documents (partner_trek_documents.sql) again, now also
-- taking a guide_id, which must be one of the caller's own guides.

create or replace function public.partner_add_documents(p_docs jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_partner uuid := public.my_partner_id();
  v_doc     jsonb;
  v_path    text;
  v_guide   uuid;
  v_count   integer := 0;
begin
  if v_uid is null or v_partner is null then
    raise exception 'Apply first, then attach documents.';
  end if;

  if jsonb_typeof(p_docs) is distinct from 'array' or jsonb_array_length(p_docs) > 100 then
    raise exception 'A list of up to 100 documents is expected.';
  end if;

  for v_doc in select value from jsonb_array_elements(p_docs) loop
    v_path := v_doc->>'storage_path';
    v_guide := nullif(v_doc->>'guide_id', '')::uuid;

    if v_path is null or split_part(v_path, '/', 1) <> v_uid::text then
      raise exception 'That file was not uploaded by you.';
    end if;

    if not exists (select 1 from storage.objects o
                   where o.bucket_id = 'partner-documents' and o.name = v_path) then
      raise exception 'A file is missing - upload it again.';
    end if;

    if v_guide is not null
       and not exists (select 1 from public.guides g where g.id = v_guide and g.partner_id = v_partner)
    then
      raise exception 'Guide not found.';
    end if;

    if exists (select 1 from public.partner_documents d where d.storage_path = v_path) then
      continue;
    end if;

    insert into public.partner_documents (partner_id, doc_type, storage_path, guide_name, guide_id, status)
    values (v_partner, v_doc->>'doc_type', v_path,
            nullif(left(btrim(coalesce(v_doc->>'guide_name', '')), 100), ''), v_guide, 'pending');

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

-- ============================================================
-- GRANTS
-- ============================================================

revoke all on function public.guide_list(text[], integer) from public, anon;
revoke all on function public.guide_trips_done(uuid) from public, anon, authenticated;
revoke all on function public.my_guide_partner_id() from public, anon;
revoke all on function public.guide_has_documents(uuid) from public, anon, authenticated;
revoke all on function public.browse_guides(text, integer) from public;
revoke all on function public.guide_busy_days(uuid, date, date) from public;
revoke all on function public.guide_booking_contact(uuid) from public, anon;
revoke all on function public.my_guide_bookings() from public, anon;
revoke all on function public.partner_guides() from public, anon;
revoke all on function public.partner_guide_save(uuid, text, text, text, text[], text[], text[], integer, integer, numeric, numeric, text) from public, anon;
revoke all on function public.partner_guide_set_status(uuid, text) from public, anon;
revoke all on function public.partner_guide_day_off(uuid, date, boolean) from public, anon;
revoke all on function public.partner_guide_days_off(uuid) from public, anon;
revoke all on function public.partner_guide_bookings() from public, anon;
revoke all on function public.partner_guide_payout_ready() from public, anon;
revoke all on function public.staff_guides(uuid) from public, anon;
revoke all on function public.staff_guide_decide(uuid, text, text) from public, anon;
revoke all on function public.staff_guide_set_commission(uuid, numeric) from public, anon;
revoke all on function public.guide_hold(uuid, uuid, date, text, integer, text, numeric, numeric, numeric, numeric, numeric, integer) from public, anon, authenticated;
revoke all on function public.guide_set_order(uuid, text) from public, anon, authenticated;
revoke all on function public.guide_confirm(text, text, uuid) from public, anon, authenticated;
revoke all on function public.guide_release(uuid, text, text, text, text) from public, anon, authenticated;
revoke all on function public.guide_cancel_role(uuid) from public, anon;
revoke all on function public.partner_add_documents(jsonb) from public, anon;

grant execute on function public.browse_guides(text, integer) to anon, authenticated;
grant execute on function public.guide_busy_days(uuid, date, date) to anon, authenticated;
grant execute on function public.guide_booking_contact(uuid) to authenticated;
grant execute on function public.my_guide_bookings() to authenticated;
grant execute on function public.my_guide_partner_id() to authenticated;
grant execute on function public.partner_guides() to authenticated;
grant execute on function public.partner_guide_save(uuid, text, text, text, text[], text[], text[], integer, integer, numeric, numeric, text) to authenticated;
grant execute on function public.partner_guide_set_status(uuid, text) to authenticated;
grant execute on function public.partner_guide_day_off(uuid, date, boolean) to authenticated;
grant execute on function public.partner_guide_days_off(uuid) to authenticated;
grant execute on function public.partner_guide_bookings() to authenticated;
grant execute on function public.partner_guide_payout_ready() to authenticated;
grant execute on function public.staff_guides(uuid) to authenticated;
grant execute on function public.staff_guide_decide(uuid, text, text) to authenticated;
grant execute on function public.staff_guide_set_commission(uuid, numeric) to authenticated;
grant execute on function public.guide_cancel_role(uuid) to authenticated;
grant execute on function public.partner_add_documents(jsonb) to authenticated;
grant execute on function public.guide_hold(uuid, uuid, date, text, integer, text, numeric, numeric, numeric, numeric, numeric, integer) to service_role;
grant execute on function public.guide_set_order(uuid, text) to service_role;
grant execute on function public.guide_confirm(text, text, uuid) to service_role;
grant execute on function public.guide_release(uuid, text, text, text, text) to service_role;

-- Confirm. Expect four trues.
select
  to_regclass('public.guides') is not null         as guides_table,
  to_regclass('public.guide_bookings') is not null as bookings_table,
  to_regclass('public.guide_slots') is not null    as slots_table,
  exists (select 1 from storage.buckets where id = 'guide-photos') as photo_bucket;
