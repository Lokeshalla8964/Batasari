-- ============================================================
-- v20: FREE PREMIUM FOR NEW TRAVELLERS (Lokesh, 2 Nov 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor, after v17, v18
-- and v19. It is safe to run again.
--
-- "Who ever tags the page of my app they can get the one month free
-- premium subscription ... with a referral code ... the friends ... get
-- up to 15 days." His rules (2 Nov): only for new users; once claimed,
-- finished - nobody gets the same gift twice; keep an eye on people who
-- try again and again; the offer runs until he ends it, not on a date.
--
--   * The free month: someone new follows @batasariapp on Instagram and
--     DMs "PREMIUM" with their Batasari ID (sharing the reel or tagging
--     us is welcome, not needed). Staff make a code for that account and
--     Instagram name - one per name, one per account - and send it. It
--     works only on that account (Profile > Have a code?), within 14
--     days: 30 days of Premium.
--   * Friend codes: a traveller's Batasari ID - the first 8 letters of
--     their account id, already shared by "Invite friends". A new
--     account that uses it gets 5 days of Premium. The person who shared
--     it gets 15 days when such a friend's face check is approved - once
--     ("the friend get 5 days the person who refferd will get 15 days").
--
-- "New" means an account made in the last 30 days. Each account gets
-- each gift once.
--
-- Premium itself stays in subscriptions (one row per person), so every
-- Premium check (user_tier) just works: a gift adds days the way a paid
-- renewal does in server.js - from the current end date while Premium
-- is running or in its 2-day grace, otherwise from now.

-- ============================================================
-- TABLES (closed: only the functions below use them)
-- ============================================================

-- Whether each half of the offer is on. One row. When it ends, codes
-- already sent still work until their date, and friends who already
-- joined still earn the sharer's days.
create table if not exists public.premium_offer (
  id          boolean primary key default true check (id),
  tag_on      boolean not null default true,
  friends_on  boolean not null default true,
  changed_at  timestamptz not null default now(),
  changed_by  uuid references auth.users (id) on delete set null
);

insert into public.premium_offer (id) values (true) on conflict (id) do nothing;

-- The free-month codes staff send by Instagram DM. No 0/O or 1/I/L, so
-- a code reads the same in any font.
create table if not exists public.premium_codes (
  code          text primary key
                  check (code ~ '^BT-[2-9A-HJKMNP-Z]{4}-[2-9A-HJKMNP-Z]{4}$'),
  instagram     text not null check (instagram ~ '^[a-z0-9._]{1,30}$'),
  note          text check (char_length(note) <= 300),
  days          integer not null default 30 check (days between 1 and 60),
  made_by       uuid references auth.users (id) on delete set null,
  made_at       timestamptz not null default now(),
  use_by        timestamptz not null default now() + interval '14 days',
  used_by       uuid references auth.users (id) on delete set null,
  used_at       timestamptz,
  cancelled_at  timestamptz,
  -- The Batasari account from the DM; the code works only there.
  for_user      uuid references auth.users (id) on delete set null
);

alter table public.premium_codes
  add column if not exists for_user uuid references auth.users (id) on delete set null;

-- One code per Instagram name. Cancelling a code (a typo, or one that
-- ran out unused) frees the name.
create unique index if not exists premium_codes_one_per_instagram
  on public.premium_codes (instagram) where cancelled_at is null;

create unique index if not exists premium_codes_one_per_account
  on public.premium_codes (used_by) where used_by is not null;

-- Every free day given, and why. Also what "once" is checked against.
create table if not exists public.premium_gifts (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references auth.users (id) on delete cascade,
  kind           text not null check (kind in ('tag', 'friend', 'friend_bonus')),
  days           integer not null check (days > 0),
  -- The free-month code, or the friend's Batasari ID that was used.
  code           text,
  -- 'friend': who shared the code. 'friend_bonus': the friend whose
  -- face check earned it.
  from_user      uuid,
  given_at       timestamptz not null default now(),
  -- Null only for Premium with no end date (nothing to add to).
  premium_until  timestamptz
);

create unique index if not exists premium_gifts_one_tag
  on public.premium_gifts (user_id) where kind = 'tag';
create unique index if not exists premium_gifts_one_friend
  on public.premium_gifts (user_id) where kind = 'friend';
create unique index if not exists premium_gifts_one_bonus_per_friend
  on public.premium_gifts (user_id, from_user) where kind = 'friend_bonus';
create index if not exists premium_gifts_from
  on public.premium_gifts (from_user) where kind = 'friend';

-- Wrong codes, for "10 a day" and for staff to see who keeps trying.
create table if not exists public.code_tries (
  id        bigint generated always as identity primary key,
  user_id   uuid not null references auth.users (id) on delete cascade,
  tried     text,
  tried_at  timestamptz not null default now()
);

create index if not exists code_tries_user on public.code_tries (user_id, tried_at desc);

alter table public.premium_offer enable row level security;
alter table public.premium_codes enable row level security;
alter table public.premium_gifts enable row level security;
alter table public.code_tries enable row level security;
revoke all on public.premium_offer, public.premium_codes, public.premium_gifts, public.code_tries
  from anon, authenticated;

-- A friend code is looked up by the first 8 letters of an account id.
create index if not exists profiles_batasari_id on public.profiles (left(id::text, 8));

-- ============================================================
-- GIVING DAYS (inside the database only)
-- ============================================================

-- Adds days of Premium; returns the new end date.
create or replace function public.add_premium_days(p_user uuid, p_days integer)
returns timestamptz
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_row   public.subscriptions;
  v_until timestamptz;
begin
  select * into v_row from public.subscriptions s where s.user_id = p_user for update;

  if found and v_row.tier = 'premium' and v_row.status = 'active' and v_row.expires_at is null then
    -- Premium with no end date: nothing to add.
    return null;
  end if;

  if found and v_row.tier = 'premium' and v_row.status = 'active'
     and v_row.expires_at + interval '2 days' > now() then
    v_until := v_row.expires_at + make_interval(days => p_days);
    update public.subscriptions set expires_at = v_until where user_id = p_user;
  else
    v_until := now() + make_interval(days => p_days);
    insert into public.subscriptions (user_id, tier, status, started_at, expires_at)
    values (p_user, 'premium', 'active', now(), v_until)
    on conflict (user_id) do update
      set tier = 'premium', status = 'active', started_at = now(), expires_at = excluded.expires_at;
  end if;

  return v_until;
end;
$$;

-- The person who shared a code gets 15 days when a new account that used
-- it has its face check approved - once: after the first, finished.
create or replace function public.give_friend_bonus(p_friend uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_inviter uuid;
  v_total   integer;
  v_days    integer;
begin
  select g.from_user into v_inviter
  from public.premium_gifts g
  where g.user_id = p_friend and g.kind = 'friend';

  if v_inviter is null
     or not exists (select 1 from auth.users u where u.id = v_inviter)
     or public.is_suspended(v_inviter) then
    return;
  end if;

  -- Verified again after a pause: given already.
  if exists (select 1 from public.premium_gifts g
             where g.user_id = v_inviter and g.kind = 'friend_bonus' and g.from_user = p_friend) then
    return;
  end if;

  select coalesce(sum(g.days), 0) into v_total
  from public.premium_gifts g
  where g.user_id = v_inviter and g.kind = 'friend_bonus';

  v_days := least(15, 15 - v_total);
  if v_days <= 0 then
    return;
  end if;

  insert into public.premium_gifts (user_id, kind, days, from_user, premium_until)
  values (v_inviter, 'friend_bonus', v_days, p_friend, public.add_premium_days(v_inviter, v_days));
end;
$$;

create or replace function public.friend_verified()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if coalesce(new.is_verified, false) and not coalesce(old.is_verified, false) then
    perform public.give_friend_bonus(new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists friend_verified on public.profiles;
create trigger friend_verified
  after update of is_verified on public.profiles
  for each row execute function public.friend_verified();

-- BT- and 8 letters from the 31 that can't be misread.
create or replace function public.new_premium_code()
returns text
language plpgsql
volatile
set search_path to ''
as $$
declare
  letters constant text := '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  -- The random bytes of a v4 UUID (6 and 8 hold its version).
  b   bytea := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
  pos constant integer[] := array[0, 1, 2, 3, 4, 5, 10, 11];
  v   text := '';
  i   integer;
begin
  for i in 1..8 loop
    v := v || substr(letters, (get_byte(b, pos[i]) % 31) + 1, 1);
  end loop;
  return 'BT-' || substr(v, 1, 4) || '-' || substr(v, 5, 4);
end;
$$;

revoke all on function public.add_premium_days(uuid, integer) from public, anon, authenticated;
revoke all on function public.give_friend_bonus(uuid) from public, anon, authenticated;
revoke all on function public.friend_verified() from public, anon, authenticated;
revoke all on function public.new_premium_code() from public, anon, authenticated;

-- ============================================================
-- THE APP
-- ============================================================

-- Profile > Have a code? Takes a free-month code (BT-XXXX-XXXX) or a
-- friend's Batasari ID. Answers {ok, kind, days, premium_until} or
-- {ok: false, reason} - a reason, not an error, so a wrong try is still
-- counted.
create or replace function public.redeem_code(p_code text)
returns json
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me        uuid := (select auth.uid());
  v_raw     text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v_joined  timestamptz;
  v_is_new  boolean;
  v_code    public.premium_codes;
  v_hex     text;
  v_inviter uuid;
  v_until   timestamptz;
begin
  if me is null then
    raise exception 'sign in first';
  end if;

  if public.is_suspended(me) then
    return json_build_object('ok', false, 'reason', 'not_allowed');
  end if;

  delete from public.code_tries t where t.user_id = me and t.tried_at < now() - interval '30 days';

  if (select count(*) from public.code_tries t
      where t.user_id = me and t.tried_at > now() - interval '1 day') >= 10 then
    return json_build_object('ok', false, 'reason', 'too_many_tries');
  end if;

  select u.created_at into v_joined from auth.users u where u.id = me;
  v_is_new := coalesce(v_joined, now()) > now() - interval '30 days';

  -- A free-month code from staff.
  if v_raw ~ '^BT[2-9A-HJKMNP-Z]{8}$' then
    select * into v_code
    from public.premium_codes c
    where c.code = 'BT-' || substr(v_raw, 3, 4) || '-' || substr(v_raw, 7, 4)
    for update;

    if not found then
      insert into public.code_tries (user_id, tried) values (me, left(v_raw, 20));
      return json_build_object('ok', false, 'reason', 'not_found');
    end if;
    if v_code.used_by = me then
      return json_build_object('ok', false, 'reason', 'already_tag');
    end if;
    if v_code.for_user is not null and v_code.for_user <> me then
      insert into public.code_tries (user_id, tried) values (me, v_code.code);
      return json_build_object('ok', false, 'reason', 'not_yours');
    end if;
    if v_code.used_at is not null then
      insert into public.code_tries (user_id, tried) values (me, v_code.code);
      return json_build_object('ok', false, 'reason', 'used');
    end if;
    if v_code.cancelled_at is not null then
      return json_build_object('ok', false, 'reason', 'cancelled');
    end if;
    if v_code.use_by < now() then
      return json_build_object('ok', false, 'reason', 'expired');
    end if;
    if not v_is_new then
      return json_build_object('ok', false, 'reason', 'not_new');
    end if;
    if exists (select 1 from public.premium_gifts g where g.user_id = me and g.kind = 'tag') then
      return json_build_object('ok', false, 'reason', 'already_tag');
    end if;

    v_until := public.add_premium_days(me, v_code.days);
    update public.premium_codes c set used_by = me, used_at = now() where c.code = v_code.code;
    insert into public.premium_gifts (user_id, kind, days, code, premium_until)
    values (me, 'tag', v_code.days, v_code.code, v_until);

    return json_build_object('ok', true, 'kind', 'tag', 'days', v_code.days, 'premium_until', v_until);
  end if;

  -- A friend's Batasari ID: 0-9 and A-F. O, I and L are read as 0, 1, 1.
  v_hex := translate(v_raw, 'OIL', '011');
  if v_hex ~ '^[0-9A-F]{8}$' then
    if not (select o.friends_on from public.premium_offer o) then
      return json_build_object('ok', false, 'reason', 'offer_off');
    end if;

    select p.id into v_inviter from public.profiles p where left(p.id::text, 8) = lower(v_hex);

    -- Not found, two accounts with the same first letters, or a
    -- suspended account: all just "not found".
    if v_inviter is null
       or (select count(*) from public.profiles p where left(p.id::text, 8) = lower(v_hex)) > 1
       or public.is_suspended(v_inviter) then
      insert into public.code_tries (user_id, tried) values (me, v_hex);
      return json_build_object('ok', false, 'reason', 'not_found');
    end if;
    if v_inviter = me then
      return json_build_object('ok', false, 'reason', 'own_code');
    end if;
    if not v_is_new then
      return json_build_object('ok', false, 'reason', 'not_new');
    end if;
    if exists (select 1 from public.premium_gifts g where g.user_id = me and g.kind = 'friend') then
      return json_build_object('ok', false, 'reason', 'already_friend');
    end if;
    -- Two new accounts using each other's codes.
    if exists (select 1 from public.premium_gifts g
               where g.user_id = v_inviter and g.kind = 'friend' and g.from_user = me) then
      return json_build_object('ok', false, 'reason', 'swap');
    end if;

    v_until := public.add_premium_days(me, 5);
    insert into public.premium_gifts (user_id, kind, days, code, from_user, premium_until)
    values (me, 'friend', 5, v_hex, v_inviter, v_until);

    -- Verified before using the code: the sharer's days come now.
    if exists (select 1 from public.profiles p where p.id = me and coalesce(p.is_verified, false)) then
      perform public.give_friend_bonus(me);
    end if;

    return json_build_object('ok', true, 'kind', 'friend', 'days', 5, 'premium_until', v_until);
  end if;

  insert into public.code_tries (user_id, tried) values (me, left(v_raw, 20));
  return json_build_object('ok', false, 'reason', 'not_found');
end;
$$;

-- Invite friends: your code, and what it has earned. Counts only - the
-- names of who joined are not shown.
create or replace function public.my_invites()
returns json
language sql
stable
security definer
set search_path to ''
as $$
  select json_build_object(
    'code', upper(left(me.id::text, 8)),
    'friends_on', o.friends_on,
    'tag_on', o.tag_on,
    'friends_joined', (select count(*) from public.premium_gifts g
                       where g.kind = 'friend' and g.from_user = me.id),
    'friends_verified', (select count(*) from public.premium_gifts g
                         join public.profiles p on p.id = g.user_id
                         where g.kind = 'friend' and g.from_user = me.id
                           and coalesce(p.is_verified, false)),
    'bonus_days', (select coalesce(sum(g.days), 0) from public.premium_gifts g
                   where g.user_id = me.id and g.kind = 'friend_bonus'),
    'bonus_max', 15,
    'friend_days', 5,
    'bonus_each', 15,
    'new_until', me.created_at + interval '30 days',
    'had_tag', exists (select 1 from public.premium_gifts g where g.user_id = me.id and g.kind = 'tag'),
    'had_friend', exists (select 1 from public.premium_gifts g where g.user_id = me.id and g.kind = 'friend')
  )
  from auth.users me, public.premium_offer o
  where me.id = (select auth.uid());
$$;

revoke all on function public.redeem_code(text) from public, anon;
grant execute on function public.redeem_code(text) to authenticated;
revoke all on function public.my_invites() from public, anon;
grant execute on function public.my_invites() to authenticated;

-- ============================================================
-- STAFF
-- ============================================================
--
-- Codes are customer work: support, safety and admins (staff_can
-- 'customers', which needs the second factor). Ending the offer is for
-- admins.

-- Makes a free-month code for the Batasari account in the DM (its
-- Batasari ID) and the Instagram name it came from ("@name", "name" or a
-- link). Refuses, with the reason, an ID that isn't an account, an
-- account older than 30 days or that already had its month, and a name
-- or account that already has a code - so staff never send a code that
-- can't work.
drop function if exists public.staff_make_premium_code(text, text);

create or replace function public.staff_make_premium_code(
  p_instagram   text,
  p_batasari_id text,
  p_note        text default null
)
returns json
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me       uuid := (select auth.uid());
  v_name   text;
  v_hex    text;
  v_user   uuid;
  v_who    text;
  v_joined timestamptz;
  v_old    public.premium_codes;
  v_row    public.premium_codes;
  i        integer;
begin
  if not public.staff_can('customers') then
    raise exception 'staff only';
  end if;
  if not (select o.tag_on from public.premium_offer o) then
    raise exception 'The free month has been turned off.';
  end if;

  -- The Batasari ID from the DM: 8 letters, 0-9 and A-F (O, I, L read as 0, 1, 1).
  v_hex := translate(upper(regexp_replace(coalesce(p_batasari_id, ''), '[^A-Za-z0-9]', '', 'g')), 'OIL', '011');
  if v_hex !~ '^[0-9A-F]{8}$' then
    raise exception 'A Batasari ID has 8 letters and numbers (0-9 and A-F) - ask them to copy it from Profile.';
  end if;
  if (select count(*) from public.profiles p where left(p.id::text, 8) = lower(v_hex)) <> 1 then
    raise exception 'No Batasari account has the ID % - ask them to copy it again from Profile.', v_hex;
  end if;
  select p.id, coalesce(nullif(btrim(p.full_name), ''), 'No name set') || ' (' || v_hex || ')', u.created_at
    into v_user, v_who, v_joined
  from public.profiles p join auth.users u on u.id = p.id
  where left(p.id::text, 8) = lower(v_hex);

  if v_joined <= now() - interval '30 days' then
    raise exception '% was made on % - the free month is only for accounts made in the last 30 days.',
      v_who, to_char(v_joined at time zone 'Asia/Kolkata', 'DD Mon YYYY');
  end if;
  if exists (select 1 from public.premium_gifts g where g.user_id = v_user and g.kind = 'tag') then
    raise exception '% already had its free month - it''s once for each person.', v_who;
  end if;
  select * into v_old from public.premium_codes c
  where c.for_user = v_user and c.cancelled_at is null and c.used_at is null and c.use_by > now();
  if found then
    raise exception '% already has a code: % (made %, for @%, not used yet).', v_who, v_old.code,
      to_char(v_old.made_at at time zone 'Asia/Kolkata', 'DD Mon'), v_old.instagram;
  end if;

  v_name := lower(btrim(coalesce(p_instagram, '')));
  v_name := regexp_replace(v_name, '^(https?://)?(www\.)?instagram\.com/', '');
  v_name := regexp_replace(v_name, '[/?#].*$', '');
  v_name := ltrim(v_name, '@');
  if v_name !~ '^[a-z0-9._]{1,30}$' then
    raise exception 'That isn''t an Instagram name: letters, numbers, dots and underscores, up to 30.';
  end if;

  select * into v_old from public.premium_codes c where c.instagram = v_name and c.cancelled_at is null;
  if found then
    raise exception '@% already has a code: % (made %, %).', v_name, v_old.code,
      to_char(v_old.made_at at time zone 'Asia/Kolkata', 'DD Mon'),
      case when v_old.used_at is not null then 'used'
           when v_old.use_by < now() then 'ran out unused - cancel it to make a new one'
           else 'not used yet' end;
  end if;

  for i in 1..5 loop
    begin
      insert into public.premium_codes (code, instagram, note, made_by, for_user)
      values (public.new_premium_code(), v_name,
              nullif(left(btrim(coalesce(p_note, '')), 300), ''), me, v_user)
      returning * into v_row;
      exit;
    exception when unique_violation then
      -- The same letters as an older code (try again), or the same name
      -- made a moment ago by someone else.
      if exists (select 1 from public.premium_codes c where c.instagram = v_name and c.cancelled_at is null) then
        raise exception '@% already has a code.', v_name;
      end if;
    end;
  end loop;

  if v_row.code is null then
    raise exception 'Could not make a code - try again.';
  end if;

  perform public.log_staff(me, 'free premium code', v_user, v_row.code, '@' || v_name);

  return json_build_object('code', v_row.code, 'instagram', v_row.instagram,
                           'days', v_row.days, 'use_by', v_row.use_by,
                           'for', v_who, 'batasari_id', v_hex);
end;
$$;

-- A code made by mistake, or one that ran out unused. Used codes stay.
create or replace function public.staff_cancel_premium_code(p_code text)
returns text
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me     uuid := (select auth.uid());
  v_code text;
begin
  if not public.staff_can('customers') then
    raise exception 'staff only';
  end if;

  update public.premium_codes c
  set cancelled_at = now()
  where c.code = upper(btrim(coalesce(p_code, '')))
    and c.used_at is null
    and c.cancelled_at is null
  returning c.code into v_code;

  if v_code is null then
    raise exception 'There''s no unused code % to cancel.', upper(btrim(coalesce(p_code, '')));
  end if;

  perform public.log_staff(me, 'free premium code cancelled', null, v_code, null);
  return v_code;
end;
$$;

-- Everything the staff console's Free Premium card shows: the offer's
-- switches, the codes, who shares friend codes (and how many of those
-- friends got verified), and who keeps trying wrong codes.
create or replace function public.staff_free_premium()
returns json
language plpgsql
stable
security definer
set search_path to ''
as $$
begin
  if not public.staff_can('customers') then
    raise exception 'staff only';
  end if;

  return json_build_object(
    'offer', (select json_build_object('tag_on', o.tag_on, 'friends_on', o.friends_on,
                                       'changed_at', o.changed_at)
              from public.premium_offer o),
    'codes', coalesce((
      select json_agg(x order by x.made_at desc)
      from (
        select c.code, c.instagram, c.note, c.days, c.made_at, c.use_by, c.used_at, c.cancelled_at,
               nullif(btrim(p.full_name), '') as used_by_name,
               case when c.used_by is not null then upper(left(c.used_by::text, 8)) end as used_by_id,
               nullif(btrim(f.full_name), '') as for_name,
               case when c.for_user is not null then upper(left(c.for_user::text, 8)) end as for_id
        from public.premium_codes c
        left join public.profiles p on p.id = c.used_by
        left join public.profiles f on f.id = c.for_user
        order by c.made_at desc
        limit 300
      ) x), '[]'::json),
    'sharers', coalesce((
      select json_agg(s order by s.friends desc, s.last_at desc)
      from (
        select upper(left(g.from_user::text, 8)) as batasari_id,
               nullif(btrim(max(p.full_name)), '') as name,
               count(*) as friends,
               count(*) filter (where coalesce(fp.is_verified, false)) as verified,
               (select coalesce(sum(b.days), 0) from public.premium_gifts b
                where b.user_id = g.from_user and b.kind = 'friend_bonus') as bonus_days,
               max(g.given_at) as last_at
        from public.premium_gifts g
        left join public.profiles p on p.id = g.from_user
        left join public.profiles fp on fp.id = g.user_id
        where g.kind = 'friend' and g.from_user is not null
        group by g.from_user
        order by count(*) desc
        limit 100
      ) s), '[]'::json),
    'tries', coalesce((
      select json_agg(t order by t.wrong desc)
      from (
        select upper(left(ct.user_id::text, 8)) as batasari_id,
               nullif(btrim(max(p.full_name)), '') as name,
               count(*) as wrong,
               max(ct.tried_at) as last_at
        from public.code_tries ct
        left join public.profiles p on p.id = ct.user_id
        where ct.tried_at > now() - interval '7 days'
        group by ct.user_id
        having count(*) >= 3
        order by count(*) desc
        limit 50
      ) t), '[]'::json)
  );
end;
$$;

-- Turns the free month or friend codes on or off. Admins only. Codes
-- already sent keep working until their date.
create or replace function public.staff_set_premium_offer(p_tag_on boolean, p_friends_on boolean)
returns json
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if not public.admin_session() then
    raise exception 'admins only';
  end if;

  update public.premium_offer o
  set tag_on = coalesce(p_tag_on, o.tag_on),
      friends_on = coalesce(p_friends_on, o.friends_on),
      changed_at = now(),
      changed_by = me
  where o.id;

  perform public.log_staff(me, 'free premium offer',
    null, null,
    (select 'free month ' || case when o.tag_on then 'on' else 'off' end ||
            ', friend codes ' || case when o.friends_on then 'on' else 'off' end
     from public.premium_offer o));

  return (select json_build_object('tag_on', o.tag_on, 'friends_on', o.friends_on)
          from public.premium_offer o);
end;
$$;

revoke all on function public.staff_make_premium_code(text, text, text) from public, anon;
grant execute on function public.staff_make_premium_code(text, text, text) to authenticated;
revoke all on function public.staff_cancel_premium_code(text) from public, anon;
grant execute on function public.staff_cancel_premium_code(text) to authenticated;
revoke all on function public.staff_free_premium() from public, anon;
grant execute on function public.staff_free_premium() to authenticated;
revoke all on function public.staff_set_premium_offer(boolean, boolean) from public, anon;
grant execute on function public.staff_set_premium_offer(boolean, boolean) to authenticated;
