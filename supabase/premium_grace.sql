-- Applied as migration premium_two_day_grace.
--
-- Premium keeps working for 2 days after it ends, so a member has time
-- to renew before losing the extras. After that the account is free.
-- Every Premium check (request limit, squad size, messages, support
-- SLA, the app, the backend) goes through user_tier, so this is the
-- one place the rule lives. backend/server.js PREMIUM_GRACE_MS must
-- match the interval.
create or replace function public.user_tier(uid uuid)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(
    (select s.tier
       from public.subscriptions s
      where s.user_id = uid
        and s.status = 'active'
        and (s.expires_at is null
             or s.expires_at + interval '2 days' > now())),
    'free'
  );
$function$;

-- The signed-in user's own Premium dates, for the renew reminder.
create or replace function public.my_premium_status()
 returns json
 language sql
 stable security definer
 set search_path to ''
as $function$
  select json_build_object(
    'tier', public.user_tier(auth.uid()),
    'expires_at', s.expires_at,
    'grace_until', s.expires_at + interval '2 days',
    'in_grace', s.expires_at <= now()
                and s.expires_at + interval '2 days' > now()
  )
  from public.subscriptions s
  where s.user_id = auth.uid()
    and s.status = 'active';
$function$;

revoke all on function public.my_premium_status() from public, anon;
grant execute on function public.my_premium_status() to authenticated;
