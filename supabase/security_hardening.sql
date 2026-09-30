-- Applied as migration security_hardening (security review, 30 Sep).

-- 1. Trigger functions can't be called through the API.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.prorettype = 'trigger'::regtype
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;

-- 2. Functions that need a signed-in user: not callable signed out.
--    (Functions the row rules themselves use - is_group_member and
--    friends - keep anon access, or guests browsing would break.)
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname in ('booking_by_reference', 'is_approved_partner',
        'join_group_by_code', 'my_partner', 'open_direct_squad',
        'partner_accept_invite', 'partner_apply', 'partner_set_status',
        'squad_members', 'staff_mfa_status')
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    execute format('grant execute on function %s to authenticated, service_role', f.sig);
  end loop;
end $$;

-- 3. nearby_travellers isn't used by the app. Left callable, a Premium
--    user faking their own position from three places could work out
--    where someone else is to ~100 m. Switched off.
revoke execute on function public.nearby_travellers(double precision) from public, anon, authenticated;

-- 4. Staff-only views are read-only.
revoke insert, update, delete, truncate on public.ticket_customers, public.staff_directory, public.overdue_tickets from authenticated;
revoke all on public.ticket_customers, public.staff_directory, public.overdue_tickets from anon;

-- 5. A squad owner could add any person to their squad without asking.
--    The app never does; owners, accepted requests and codes are all
--    handled by functions. Now you can only add yourself, to a public
--    open squad.
drop policy if exists "trip_group_members_insert" on public.trip_group_members;
do $$
declare pol text;
begin
  select policyname into pol from pg_policies
  where schemaname = 'public' and tablename = 'trip_group_members' and cmd = 'INSERT';
  if pol is not null then
    execute format('drop policy %I on public.trip_group_members', pol);
  end if;
end $$;

create policy trip_group_members_insert on public.trip_group_members
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and role = 'member'
    and exists (
      select 1 from public.trip_groups g
      where g.id = trip_group_members.group_id
        and g.is_public
        and g.join_method = 'open'
    )
  );

-- 6. Fixed search paths.
alter function public.generate_booking_reference() set search_path = '';
alter function public.generate_group_invite_code() set search_path = '';

-- 7. Invite codes: 8 characters for new squads (existing codes still
--    work), and at most 10 wrong codes an hour per person, so private
--    squads can't be found by guessing.
create or replace function public.generate_group_invite_code()
 returns text
 language plpgsql
 set search_path to ''
as $function$
declare
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  candidate text;
  i integer;
begin
  loop
    candidate := '';
    for i in 1..8 loop
      candidate := candidate || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (
      select 1 from public.trip_groups g where g.invite_code = candidate
    );
  end loop;
  return candidate;
end;
$function$;

create table if not exists public.invite_code_misses (
  user_id uuid not null references auth.users(id) on delete cascade,
  at timestamptz not null default now()
);
create index if not exists invite_code_misses_user_at on public.invite_code_misses (user_id, at);
alter table public.invite_code_misses enable row level security;
revoke all on public.invite_code_misses from anon, authenticated;

-- A wrong code now returns null instead of raising, so the miss is
-- kept (a raise would roll it back). The app shows the same message.
create or replace function public.join_group_by_code(p_code text)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  target uuid;
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'Sign in to join a group.'
      using errcode = 'insufficient_privilege';
  end if;

  if (select count(*) from public.invite_code_misses
      where user_id = me and at > now() - interval '1 hour') >= 10 then
    raise exception 'Too many wrong codes. Try again in an hour.'
      using errcode = 'insufficient_privilege';
  end if;

  select g.id into target
  from public.trip_groups g
  where upper(g.invite_code) = upper(btrim(p_code));

  if target is null then
    insert into public.invite_code_misses (user_id) values (me);
    delete from public.invite_code_misses where at < now() - interval '1 day';
    return null;
  end if;

  insert into public.trip_group_members (group_id, user_id, role)
  values (target, me, 'member')
  on conflict (group_id, user_id) do nothing;

  return target;
end;
$function$;

revoke execute on function public.join_group_by_code(text) from public, anon;
grant execute on function public.join_group_by_code(text) to authenticated, service_role;

-- 8. Account deletion finds people by their sign-in email (which they
--    can't change themselves), not the profile email (which they can).
create or replace function public.auth_user_id_by_email(p_email text)
 returns uuid
 language sql
 stable security definer
 set search_path to ''
as $function$
  select id from auth.users where lower(email) = lower(btrim(p_email)) limit 1;
$function$;

revoke execute on function public.auth_user_id_by_email(text) from public, anon, authenticated;
grant execute on function public.auth_user_id_by_email(text) to service_role;
