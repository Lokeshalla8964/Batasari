-- 1 month of Premium free for everyone whose face check is approved
-- (Lokesh, 9 Dec 2026: "who ever completes their photo verification
-- they will get automatically 1 month free trial premium").
--
--  - 30 days, once for each account, the moment is_verified turns on -
--    staff approval, the automatic check and Premium's automatic check
--    all end there (apply_verification_decision, staff_photo_check_decide).
--  - A tick paused and given back doesn't give it again.
--  - Added to any Premium they already have (add_premium_days), like
--    the other free days; Premium with no end date is left as it is.
--  - Not for a suspended account.
--  - Admins can end it from the staff portal (premium_offer.verified_on);
--    ticks approved while it's off get nothing.
--
-- Run once in the Supabase SQL editor.

begin;

alter table public.premium_offer
  add column if not exists verified_on boolean not null default true;

alter table public.premium_gifts drop constraint if exists premium_gifts_kind_check;
alter table public.premium_gifts add constraint premium_gifts_kind_check
  check (kind = any (array['tag', 'friend', 'friend_bonus', 'verified']));

-- One gift per account, even if two approvals race.
create unique index if not exists premium_gifts_one_verified
  on public.premium_gifts (user_id) where kind = 'verified';

create or replace function public.give_verified_month(p_user uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_id bigint;
begin
  if not coalesce((select o.verified_on from public.premium_offer o), false)
     or public.is_suspended(p_user) then
    return;
  end if;

  -- The row first: only the one that lands adds the days.
  insert into public.premium_gifts (user_id, kind, days)
  values (p_user, 'verified', 30)
  on conflict do nothing
  returning id into v_id;

  if v_id is null then
    return;
  end if;

  update public.premium_gifts g
  set premium_until = public.add_premium_days(p_user, 30)
  where g.id = v_id;
end;
$function$;

revoke all on function public.give_verified_month(uuid) from public, anon, authenticated;

-- The trigger that already gives the friend bonus on approval.
create or replace function public.friend_verified()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if coalesce(new.is_verified, false) and not coalesce(old.is_verified, false) then
    perform public.give_verified_month(new.id);
    perform public.give_friend_bonus(new.id);
  end if;
  return new;
end;
$function$;

-- The staff portal's switch.
create or replace function public.staff_set_verified_month(p_on boolean)
 returns json
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  me uuid := (select auth.uid());
begin
  if not public.admin_session() then
    raise exception 'admins only';
  end if;

  update public.premium_offer o
  set verified_on = p_on, changed_at = now(), changed_by = me
  where o.id;

  perform public.log_staff(me, 'free premium offer', null, null,
    'verified month ' || case when p_on then 'on' else 'off' end);

  return (select json_build_object('verified_on', o.verified_on) from public.premium_offer o);
end;
$function$;

revoke all on function public.staff_set_verified_month(boolean) from public, anon;
grant execute on function public.staff_set_verified_month(boolean) to authenticated;

-- The staff portal's Free Premium page: the switch and how many got it.
create or replace function public.staff_free_premium()
 returns json
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
begin
  if not public.staff_can('customers') then
    raise exception 'staff only';
  end if;

  return json_build_object(
    'offer', (select json_build_object('tag_on', o.tag_on, 'friends_on', o.friends_on,
                                       'verified_on', o.verified_on,
                                       'changed_at', o.changed_at)
              from public.premium_offer o),
    'verified_given', (select count(*) from public.premium_gifts g where g.kind = 'verified'),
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
$function$;

-- The app's free-Premium card can say it (a later app version).
create or replace function public.my_invites()
 returns json
 language sql
 stable security definer
 set search_path to ''
as $function$
  select json_build_object(
    'code', upper(left(me.id::text, 8)),
    'friends_on', o.friends_on,
    'tag_on', o.tag_on,
    'verified_on', o.verified_on,
    'verified_days', 30,
    'had_verified', exists (select 1 from public.premium_gifts g where g.user_id = me.id and g.kind = 'verified'),
    'friends_joined', (select count(*) from public.premium_gifts g
                       where g.kind = 'friend' and g.from_user = me.id),
    'friends_verified', (select count(*) from public.premium_gifts g
                         join public.profiles p on p.id = g.user_id
                         where g.kind = 'friend' and g.from_user = me.id
                           and coalesce(p.is_verified, false)),
    'bonus_days', (select coalesce(sum(g.days), 0) from public.premium_gifts g
                   where g.user_id = me.id and g.kind = 'friend_bonus'),
    'bonus_max', 15,
    'friend_days', 14,
    'bonus_each', 15,
    'new_until', me.created_at + interval '30 days',
    'had_tag', exists (select 1 from public.premium_gifts g where g.user_id = me.id and g.kind = 'tag'),
    'had_friend', exists (select 1 from public.premium_gifts g where g.user_id = me.id and g.kind = 'friend')
  )
  from auth.users me, public.premium_offer o
  where me.id = (select auth.uid());
$function$;

-- A friend's Batasari ID now gives 14 days, not 5 (Lokesh, 9 Dec 2026:
-- "for referral only 14 days trial"). The one who shared still gets 15.
-- Only the three 5s of the friend branch changed.
create or replace function public.redeem_code(p_code text)
 returns json
 language plpgsql
 security definer
 set search_path to ''
as $function$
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

    v_until := public.add_premium_days(me, 14);
    insert into public.premium_gifts (user_id, kind, days, code, from_user, premium_until)
    values (me, 'friend', 14, v_hex, v_inviter, v_until);

    -- Verified before using the code: the sharer's days come now.
    if exists (select 1 from public.profiles p where p.id = me and coalesce(p.is_verified, false)) then
      perform public.give_friend_bonus(me);
    end if;

    return json_build_object('ok', true, 'kind', 'friend', 'days', 14, 'premium_until', v_until);
  end if;

  insert into public.code_tries (user_id, tried) values (me, left(v_raw, 20));
  return json_build_object('ok', false, 'reason', 'not_found');
end;
$function$;

commit;

-- Travellers verified before this don't get the month (Lokesh, 9 Dec
-- 2026: "No free month for them" - they pay for Premium as before).
-- Ran 11 Dec 2026. Lokesh had asked on 9 Dec, so the two people verified
-- between then and the run (D63840B2 on 9 Dec, 10F18E1B on 11 Dec) were
-- given the month by hand with give_verified_month(). Everyone verified
-- before 9 Dec gets nothing, as he decided.
