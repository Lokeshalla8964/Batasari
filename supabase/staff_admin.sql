-- Applied as migration staff_admin.
--
-- The staff portal's admin tools: add and remove staff, cancel an
-- invite - admin only, and only in a session that passed two-step
-- sign-in. Staff can set their own "Available" flag (it used to save
-- nothing: user_roles had no update rule). And problems can be told
-- apart by where they came from.

create or replace function public.admin_session()
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select public.is_admin()
     and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2';
$function$;

-- Adds a staff member by email. If they already have a Batasari account
-- they get access at once ('added'); if not, they get it the moment they
-- sign up with that email ('invited'), through grant_preapproved_staff_role.
create or replace function public.admin_add_staff(p_email text, p_role text default 'support')
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_email text := lower(btrim(p_email));
  v_user uuid;
begin
  if not public.admin_session() then
    raise exception 'Only an admin signed in with two-step can add staff.';
  end if;

  if p_role not in ('support', 'admin') then
    raise exception 'Unknown role: %', p_role;
  end if;

  if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'That email address doesn''t look right.';
  end if;

  select id into v_user from auth.users where lower(email) = v_email limit 1;

  if v_user = (select auth.uid()) then
    raise exception 'You can''t change your own role.';
  end if;

  if v_user is not null then
    insert into public.user_roles (user_id, role, available)
    values (v_user, p_role, true)
    on conflict (user_id) do update set role = excluded.role;

    insert into public.staff_allowlist (email, role, added_at, claimed_at, claimed_by)
    values (v_email, p_role, now(), now(), v_user)
    on conflict (email) do update
      set role = excluded.role, claimed_at = now(), claimed_by = v_user;

    return 'added';
  end if;

  insert into public.staff_allowlist (email, role, added_at)
  values (v_email, p_role, now())
  on conflict (email) do update
    set role = excluded.role, claimed_at = null, claimed_by = null;

  return 'invited';
end;
$function$;

-- Removes someone from the team. Their open tickets go to whoever is on
-- shift with the fewest, or back to Unassigned when nobody is.
create or replace function public.admin_remove_staff(p_user_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_email text;
  v_ticket uuid;
begin
  if not public.admin_session() then
    raise exception 'Only an admin signed in with two-step can remove staff.';
  end if;

  if p_user_id = (select auth.uid()) then
    raise exception 'You can''t remove yourself.';
  end if;

  select lower(email) into v_email from auth.users where id = p_user_id;

  delete from public.user_roles where user_id = p_user_id;

  if v_email is not null then
    delete from public.staff_allowlist where email = v_email;
  end if;

  for v_ticket in
    select id from public.support_tickets
    where assigned_to = p_user_id and status in ('open', 'in_progress')
  loop
    update public.support_tickets
    set assigned_to = (
          select ur.user_id from public.user_roles ur
          where ur.available
          order by (
            select count(*) from public.support_tickets s
            where s.assigned_to = ur.user_id and s.status in ('open', 'in_progress')
          ), random()
          limit 1
        ),
        assigned_at = now()
    where id = v_ticket;
  end loop;
end;
$function$;

create or replace function public.admin_cancel_invite(p_email text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if not public.admin_session() then
    raise exception 'Only an admin signed in with two-step can cancel invites.';
  end if;

  delete from public.staff_allowlist
  where email = lower(btrim(p_email)) and claimed_at is null;
end;
$function$;

revoke all on function public.admin_session() from public, anon;
revoke all on function public.admin_add_staff(text, text) from public, anon;
revoke all on function public.admin_remove_staff(uuid) from public, anon;
revoke all on function public.admin_cancel_invite(text) from public, anon;
grant execute on function public.admin_session() to authenticated;
grant execute on function public.admin_add_staff(text, text) to authenticated;
grant execute on function public.admin_remove_staff(uuid) to authenticated;
grant execute on function public.admin_cancel_invite(text) to authenticated;

-- "Available": each staff member may flip their own flag, and nothing
-- else - the role column stays out of reach.
revoke insert, update, delete on public.user_roles from authenticated;
grant update (available) on public.user_roles to authenticated;

create policy user_roles_own_availability on public.user_roles
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Where a problem report came from: 'staff', 'backend' (the server
-- noticed something) or 'dari' (the assistant spotted a bug).
alter table public.bug_reports
  add column if not exists source text not null default 'dari';
