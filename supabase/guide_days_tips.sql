-- ============================================================
-- GUIDES: HALF A DAY TO 3 DAYS, A 3-DAY SAVING, TIPS (14 Dec 2026)
-- ============================================================
--
-- Run once in the Supabase SQL Editor, AFTER guides.sql. Safe to run
-- twice. Run it BEFORE the server that sends days and tips goes live;
-- the server already live keeps working with it (1 day, no tip).
--
-- Lokesh, 14 Dec 2026:
--   * A guide is booked from half a day up to 3 days ("max 2 to 3
--     days"). 1, 2 and 3 days are full days at his full-day price.
--   * For 3 days the traveller gets ₹50 off, a Premium member ₹100
--     ("50 to 100 was fine"; Premium a little more), and the guide
--     still gets his full share: Batasari pays it out of its commission
--     (never more than its commission, so the guide's share is never
--     touched).
--   * A traveller may add a tip. All of it goes to the guide, paid with
--     his share the day after the trip; Batasari never takes any of a
--     tip. A refunded booking refunds the tip too.
--
-- The money on a booking: total = Batasari's commission + the guide's
-- share + the tip. discount_amount is all Batasari gave up (Premium and
-- the 3-day saving); days_discount is the 3-day part of it.

begin;

alter table public.guide_bookings
  add column if not exists days          integer        not null default 1,
  add column if not exists days_discount numeric(10, 2) not null default 0,
  add column if not exists tip_amount    numeric(10, 2) not null default 0;

alter table public.guide_bookings drop constraint if exists guide_bookings_days_check;
alter table public.guide_bookings add constraint guide_bookings_days_check
  check (days between 1 and 3 and (slot = 'full' or days = 1));

alter table public.guide_bookings drop constraint if exists guide_bookings_days_discount_check;
alter table public.guide_bookings add constraint guide_bookings_days_discount_check
  check (days_discount >= 0 and days_discount <= discount_amount and (days = 3 or days_discount = 0));

alter table public.guide_bookings drop constraint if exists guide_bookings_tip_check;
alter table public.guide_bookings add constraint guide_bookings_tip_check
  check (tip_amount >= 0 and tip_amount <= 5000);

alter table public.guide_bookings drop constraint if exists guide_bookings_split_adds_up;
alter table public.guide_bookings add constraint guide_bookings_split_adds_up
  check (commission_amount + operator_amount + tip_amount = total_amount);

-- ============================================================
-- HOLDING AND CONFIRMING: EVERY DAY OF THE BOOKING
-- ============================================================
-- A hold takes every day from `day` on. A hold that ran out loses ALL
-- of its slots when someone else needs any of its days: freeing only
-- the overlapping day would let a late payment confirm a booking with a
-- hole in it, and that day could then be booked twice.

drop function if exists public.guide_hold(uuid, uuid, date, text, integer, text, numeric, numeric, numeric, numeric, numeric, integer);

create or replace function public.guide_hold(
  p_guide_id      uuid,
  p_user_id       uuid,
  p_day           date,
  p_slot          text,
  p_group         integer,
  p_guide_name    text,
  p_price         numeric,
  p_total         numeric,
  p_commission    numeric,
  p_operator      numeric,
  p_discount      numeric,
  p_minutes       integer default 20,
  p_days          integer default 1,
  p_days_discount numeric default 0,
  p_tip           numeric default 0
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_id   uuid;
  v_days integer := coalesce(p_days, 1);
  v_last date;
begin
  if v_days not between 1 and 3 or (p_slot <> 'full' and v_days <> 1) then
    raise exception 'Choose half a day, or 1 to 3 days.';
  end if;

  v_last := p_day + v_days - 1;

  -- Holds that ran out free their slots: all of them.
  delete from public.guide_slots
  where booking_id in (
    select b.id
    from public.guide_bookings b
    join public.guide_slots s on s.booking_id = b.id
    where s.guide_id = p_guide_id
      and s.day between p_day and v_last
      and b.status = 'pending'
      and b.hold_until <= now()
  );

  if exists (select 1 from public.guide_days_off
             where guide_id = p_guide_id and day between p_day and v_last) then
    if v_days = 1 then
      raise exception 'The guide is not free that day. Choose another day.';
    end if;
    raise exception 'The guide is not free on one of those days. Choose other days.';
  end if;

  insert into public.guide_bookings (
    guide_id, user_id, day, slot, days, group_size, guide_name, price_at_booking,
    total_amount, commission_amount, operator_amount, discount_amount,
    days_discount, tip_amount, status, hold_until
  )
  values (
    p_guide_id, p_user_id, p_day, p_slot, v_days, p_group, p_guide_name, p_price,
    p_total, p_commission, p_operator, p_discount,
    coalesce(p_days_discount, 0), coalesce(p_tip, 0),
    'pending', now() + make_interval(mins => greatest(p_minutes, 1))
  )
  returning id into v_id;

  begin
    insert into public.guide_slots (guide_id, day, half, booking_id)
    select p_guide_id, p_day + i, h, v_id
    from generate_series(0, v_days - 1) as i,
         unnest(case p_slot when 'full' then array['am', 'pm']
                            when 'morning' then array['am']
                            else array['pm'] end) as h;
  exception when unique_violation then
    if v_days = 1 then
      raise exception 'That time is already booked. Choose another day or half.';
    end if;
    raise exception 'One of those days is already booked. Choose other days.';
  end;

  return v_id;
end;
$$;

-- After the payment: 'paid', or 'conflict' when the hold ran out and
-- someone else took one of its days meanwhile (the server then refunds).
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
  v_b    public.guide_bookings;
  v_last date;
  v_need integer;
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

  v_last := v_b.day + v_b.days - 1;
  v_need := v_b.days * (case v_b.slot when 'full' then 2 else 1 end);

  -- Every slot of the booking must still be its own.
  if (select count(*) from public.guide_slots where booking_id = v_b.id) < v_need then
    delete from public.guide_slots where booking_id = v_b.id;

    delete from public.guide_slots
    where booking_id in (
      select b.id
      from public.guide_bookings b
      join public.guide_slots s on s.booking_id = b.id
      where s.guide_id = v_b.guide_id
        and s.day between v_b.day and v_last
        and b.id <> v_b.id
        and b.status = 'pending'
        and b.hold_until <= now()
    );

    begin
      insert into public.guide_slots (guide_id, day, half, booking_id)
      select v_b.guide_id, v_b.day + i, h, v_b.id
      from generate_series(0, v_b.days - 1) as i,
           unnest(case v_b.slot when 'full' then array['am', 'pm']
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

-- ============================================================
-- WHAT TRAVELLERS SEE
-- ============================================================
-- browse_guides also says what a 3-day booking takes off, worked out
-- exactly as the server does (backend/guides.js, guideSplit): ₹50, or
-- ₹100 for a Premium member after his 2% (which also comes out of the
-- commission) - or Batasari's whole commission if that is less.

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
  company_name     text,
  -- Rupees off a 3-day booking, for everyone and for Premium members.
  three_day_off        numeric,
  three_day_off_member numeric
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
         then coalesce(nullif(btrim(p.display_name), ''), p.legal_name) end,
    least(50, m.commission),
    least(100, m.commission - least(m.member_off, m.commission))
  from public.guides g
  join public.partners p on p.id = g.partner_id
  cross join lateral (
    select round(round(3 * g.price_full_day) * g.commission_percent / 100) as commission,
           round(round(3 * g.price_full_day) * least(2, g.commission_percent) / 100) as member_off
  ) m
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

-- The traveller's own guide bookings, newest first. The guide's full
-- name and number only on paid ones. Done once the last day has passed.
drop function if exists public.my_guide_bookings();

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
  cancelled_by    text,
  days            integer,
  days_discount   numeric,
  tip_amount      numeric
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
    case when b.status = 'paid' and b.day + b.days - 1 < public.india_today() then 'completed'
         else b.status end,
    b.created_at,
    case when b.status in ('paid', 'completed') then coalesce(g.phone, p.contact_phone) end,
    case when p.category = 'activity'
         then coalesce(nullif(btrim(p.display_name), ''), p.legal_name) end,
    case when b.status in ('paid', 'completed') and p.category = 'activity'
         then p.contact_phone end,
    b.cancelled_by,
    b.days, b.days_discount, b.tip_amount
  from public.guide_bookings b
  join public.guides g on g.id = b.guide_id
  join public.partners p on p.id = g.partner_id
  where b.user_id = (select auth.uid())
    and b.status <> 'pending'
  order by b.created_at desc
  limit 100;
$$;

-- ============================================================
-- WHAT THE GUIDE SEES (the partner portal)
-- ============================================================

drop function if exists public.partner_guide_bookings();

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
  traveller_email text,
  days            integer,
  tip_amount      numeric
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    b.id, b.guide_id, b.guide_name, b.day, b.slot, b.group_size,
    b.total_amount, b.operator_amount,
    case when b.status = 'paid' and b.day + b.days - 1 < public.india_today() then 'completed'
         else b.status end,
    b.created_at, b.cancelled_by,
    coalesce(nullif(btrim(pr.full_name), ''), 'Traveller'),
    case when b.status = 'paid' then coalesce(nullif(btrim(pr.phone), ''), nullif(btrim(u.phone), '')) end,
    case when b.status = 'paid' then coalesce(nullif(btrim(pr.email), ''), u.email) end,
    b.days, b.tip_amount
  from public.guide_bookings b
  join public.guides g on g.id = b.guide_id
  left join public.profiles pr on pr.id = b.user_id
  left join auth.users u on u.id = b.user_id
  where g.partner_id = public.my_guide_partner_id()
    and b.status in ('paid', 'completed', 'cancelled', 'refunded')
  order by b.day desc, b.created_at desc
  limit 300;
$$;

-- ============================================================
-- WHO MAY CALL WHAT (as in guides.sql)
-- ============================================================

revoke all on function public.guide_hold(uuid, uuid, date, text, integer, text, numeric, numeric, numeric, numeric, numeric, integer, integer, numeric, numeric) from public, anon, authenticated;
revoke all on function public.guide_confirm(text, text, uuid) from public, anon, authenticated;
revoke all on function public.browse_guides(text, integer) from public;
revoke all on function public.my_guide_bookings() from public, anon;
revoke all on function public.partner_guide_bookings() from public, anon;

grant execute on function public.browse_guides(text, integer) to anon, authenticated;
grant execute on function public.my_guide_bookings() to authenticated;
grant execute on function public.partner_guide_bookings() to authenticated;

-- The server holds and confirms a booking with the service role. Dropping
-- the old guide_hold above dropped its grant too, and new functions here
-- get no rights by default, so give the server its right back.
grant execute on function public.guide_hold(uuid, uuid, date, text, integer, text, numeric, numeric, numeric, numeric, numeric, integer, integer, numeric, numeric) to service_role;
grant execute on function public.guide_confirm(text, text, uuid) to service_role;

notify pgrst, 'reload schema';

commit;
