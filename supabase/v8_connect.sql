-- ============================================================
-- CONNECT: people going your way, and connections
-- ============================================================
--
-- Decided by Lokesh (8 Oct 2026): Connect is about people, not trips.
-- Trips stay on Home. Connect shows travellers going the same way and
-- who's online now; you send one person a request, they accept or
-- decline, and you can see how many people you're connected with and
-- who they are.
--
--   profiles.heading_to / heading_from / heading_until
--       Where a traveller is going next. Set by them (set_heading);
--       shown in Connect so people going the same way find each other.
--       Not writable directly: profiles updates are granted per column.
--   profiles.last_seen_at
--       When the app was last open (touch_presence, at most once a
--       minute). Online = within the last 5 minutes. Only verified
--       travellers see who's online.
--   connections
--       One row per pair: pending, then accepted. Declining deletes it
--       and notes the decline (connection_declines) so the same person
--       can't ask again for 30 days. Only the functions here write.
--   connect_people(place, gender, online_only)
--       Verified, findable travellers (profiles.searchable - "Let others
--       find me" in Privacy & Security), not blocked either way, not
--       suspended: where they're heading, online or not, and how they're
--       connected to you. The Women / Men filter uses verified_gender
--       (confirmed by staff), and only for your own: women can look for
--       women, men for men.
--   my_connections()
--       Your connections and requests, with names and photos.
--   my_updates(since)
--       Also tells you when someone asks to connect, and when someone
--       accepts, for the phone's notifications.
--
-- Sending or accepting a request needs the Verified tick on both sides,
-- the same rule as v7 (hints: verification_required, other_not_verified).
-- Run once in the Supabase SQL Editor. Safe to run again.
-- ============================================================

alter table public.profiles
  add column if not exists heading_to text,
  add column if not exists heading_from date,
  add column if not exists heading_until date,
  add column if not exists last_seen_at timestamptz;

alter table public.profiles drop constraint if exists profiles_heading_to_check;
alter table public.profiles add constraint profiles_heading_to_check
  check (heading_to is null or char_length(heading_to) between 2 and 80);

create table if not exists public.connections (
  id uuid primary key default gen_random_uuid(),
  requester uuid not null references auth.users(id) on delete cascade,
  addressee uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check (requester <> addressee)
);

create unique index if not exists connections_one_per_pair
  on public.connections (least(requester, addressee), greatest(requester, addressee));
create index if not exists connections_by_addressee on public.connections (addressee, status);
create index if not exists connections_by_requester on public.connections (requester, created_at);

alter table public.connections enable row level security;

drop policy if exists connections_own_select on public.connections;
create policy connections_own_select on public.connections
  for select to authenticated
  using ((select auth.uid()) in (requester, addressee));

revoke insert, update, delete on public.connections from anon, authenticated;

create table if not exists public.connection_declines (
  requester uuid not null references auth.users(id) on delete cascade,
  addressee uuid not null references auth.users(id) on delete cascade,
  declined_at timestamptz not null default now(),
  primary key (requester, addressee)
);

alter table public.connection_declines enable row level security;
revoke all on public.connection_declines from anon, authenticated;

create index if not exists profiles_heading_to_lower on public.profiles (lower(heading_to));

-- ------------------------------------------------------------ helpers

create or replace function public.is_suspended(p_user uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.user_suspensions s
    where s.user_id = p_user
      and s.lifted_at is null
      and (s.ends_at is null or s.ends_at > now())
  );
$$;

revoke execute on function public.is_suspended(uuid) from public, anon;

-- The app calls this when it opens and every couple of minutes while
-- it's open. Writes at most once a minute.
create or replace function public.touch_presence()
returns void
language sql security definer set search_path = ''
as $$
  update public.profiles
     set last_seen_at = now()
   where id = (select auth.uid())
     and (last_seen_at is null or last_seen_at < now() - interval '1 minute');
$$;

-- Where you're heading next. A null place clears it.
create or replace function public.set_heading(
  p_place text,
  p_from date default null,
  p_until date default null
)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  place text := nullif(btrim(regexp_replace(coalesce(p_place, ''), '\s+', ' ', 'g')), '');
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if public.am_i_suspended() then
    raise exception 'Your account is suspended.' using errcode = 'insufficient_privilege';
  end if;

  if place is not null then
    if char_length(place) < 2 or char_length(place) > 80 then
      raise exception 'Choose a place from the list.' using errcode = 'check_violation';
    end if;

    -- A place, not a phone number or a link.
    if place ~ '[0-9@/:]' then
      raise exception 'Choose a place from the list.' using errcode = 'check_violation';
    end if;

    if p_from is not null and p_until is not null and p_until < p_from then
      raise exception 'The trip ends before it starts.' using errcode = 'check_violation';
    end if;

    if coalesce(p_until, p_from) is not null and coalesce(p_until, p_from) < current_date then
      raise exception 'Those dates have passed.' using errcode = 'check_violation';
    end if;
  end if;

  update public.profiles
     set heading_to = place,
         heading_from = case when place is null then null else p_from end,
         heading_until = case when place is null then null else p_until end
   where id = me;
end;
$$;

-- ------------------------------------------------------------ people

create or replace function public.connect_people(
  p_place text default null,
  p_gender text default null,
  p_online_only boolean default false,
  p_limit int default 60
)
returns table (
  id uuid,
  full_name text,
  profile_image_url text,
  home_city text,
  age int,
  verified_gender text,
  heading_to text,
  heading_from date,
  heading_until date,
  online boolean,
  connection text
)
language sql stable security definer set search_path = ''
as $$
  with me as (
    select p.id,
           coalesce(p.is_verified, false) as verified,
           p.verified_gender
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  wanted as (
    -- "Goa, India" looks for Goa; % and _ are letters here, not wildcards.
    select nullif(
             replace(replace(replace(lower(btrim(split_part(coalesce(p_place, ''), ',', 1))),
               '\', '\\'), '%', '\%'), '_', '\_'),
             '') as place
  ),
  people as (
    select p.*,
           case when p.heading_to is not null
                 and coalesce(p.heading_until, p.heading_from, current_date) >= current_date
                then p.heading_to end as going,
           (p.last_seen_at > now() - interval '5 minutes') as is_online
    from public.profiles p, me
    where p.id <> me.id
      and coalesce(p.is_verified, false)
      and p.searchable
      and not public.is_blocked_between(me.id, p.id)
      and not public.is_suspended(p.id)
  )
  select pe.id,
         nullif(btrim(pe.full_name), ''),
         pe.profile_image_url,
         nullif(btrim(pe.home_city), ''),
         extract(year from age(pe.date_of_birth))::int,
         -- Only shown to people the filter is for (your own gender).
         case when pe.verified_gender = me.verified_gender then pe.verified_gender end,
         pe.going,
         case when pe.going is not null then pe.heading_from end,
         case when pe.going is not null then pe.heading_until end,
         me.verified and coalesce(pe.is_online, false),
         coalesce((
           select case
                    when c.status = 'accepted' then 'connected'
                    when c.requester = me.id then 'sent'
                    else 'received'
                  end
           from public.connections c
           where least(c.requester, c.addressee) = least(me.id, pe.id)
             and greatest(c.requester, c.addressee) = greatest(me.id, pe.id)
         ), 'none')
  from people pe, me, wanted w
  where (p_gender is null
         or (p_gender in ('woman', 'man')
             and p_gender = me.verified_gender
             and pe.verified_gender = p_gender))
    and (w.place is null or lower(pe.going) like '%' || w.place || '%')
    and (not coalesce(p_online_only, false) or (me.verified and coalesce(pe.is_online, false)))
    -- Without a place: people going somewhere, or online now.
    and (w.place is not null or pe.going is not null or (me.verified and coalesce(pe.is_online, false)))
  order by (me.verified and coalesce(pe.is_online, false)) desc,
           (pe.going is not null) desc,
           pe.heading_from asc nulls last,
           pe.last_seen_at desc nulls last
  limit least(greatest(coalesce(p_limit, 60), 1), 100);
$$;

-- ------------------------------------------------------------ connections

create or replace function public.connect_request(p_other uuid)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  found_row public.connections%rowtype;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if p_other is null or p_other = me then
    raise exception 'Choose someone else.' using errcode = 'check_violation';
  end if;

  if public.am_i_suspended() then
    raise exception 'Your account is suspended.' using errcode = 'insufficient_privilege';
  end if;

  if not coalesce((select is_verified from public.profiles where id = me), false) then
    raise exception 'Get the Verified tick to connect with travellers.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  if not coalesce((select is_verified from public.profiles where id = p_other), false) then
    raise exception 'This traveller doesn''t have the Verified tick yet.'
      using errcode = 'check_violation', hint = 'other_not_verified';
  end if;

  if public.is_blocked_between(me, p_other) or public.is_suspended(p_other) then
    raise exception 'You can''t connect with this person.' using errcode = 'check_violation';
  end if;

  select * into found_row
  from public.connections c
  where least(c.requester, c.addressee) = least(me, p_other)
    and greatest(c.requester, c.addressee) = greatest(me, p_other)
  for update;

  if found then
    if found_row.status = 'accepted' then
      return 'connected';
    end if;

    if found_row.requester = me then
      return 'sent';
    end if;

    -- They asked first: asking back is saying yes.
    update public.connections
       set status = 'accepted', responded_at = now()
     where id = found_row.id;

    return 'connected';
  end if;

  -- Declined in the last 30 days: say it's sent, and don't ask again.
  if exists (
    select 1 from public.connection_declines d
    where d.requester = me and d.addressee = p_other
      and d.declined_at > now() - interval '30 days'
  ) then
    return 'sent';
  end if;

  -- Connecting is personal, not a mailshot.
  if (
    select count(*) from public.connections c
    where c.requester = me and c.created_at > now() - interval '1 day'
  ) >= 30 then
    raise exception 'That''s a lot of requests today. Try again tomorrow.'
      using errcode = 'check_violation', hint = 'rate_limited';
  end if;

  insert into public.connections (requester, addressee) values (me, p_other);

  return 'sent';
end;
$$;

-- Accept or decline a request someone sent you.
create or replace function public.connect_respond(p_other uuid, p_accept boolean)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if p_accept then
    if not coalesce((select is_verified from public.profiles where id = me), false) then
      raise exception 'Get the Verified tick to connect with travellers.'
        using errcode = 'insufficient_privilege', hint = 'verification_required';
    end if;

    update public.connections
       set status = 'accepted', responded_at = now()
     where requester = p_other and addressee = me and status = 'pending';

    if not found then
      raise exception 'That request is no longer waiting.' using errcode = 'no_data_found';
    end if;

    return 'connected';
  end if;

  delete from public.connections
   where requester = p_other and addressee = me and status = 'pending';

  if found then
    insert into public.connection_declines (requester, addressee, declined_at)
    values (p_other, me, now())
    on conflict (requester, addressee) do update set declined_at = excluded.declined_at;
  end if;

  return 'none';
end;
$$;

-- Cancel a request you sent, or remove a connection.
create or replace function public.connect_remove(p_other uuid)
returns text
language sql security definer set search_path = ''
as $$
  delete from public.connections c
   where least(c.requester, c.addressee) = least((select auth.uid()), p_other)
     and greatest(c.requester, c.addressee) = greatest((select auth.uid()), p_other)
     and (c.status = 'accepted' or c.requester = (select auth.uid()));

  select 'none';
$$;

create or replace function public.my_connections()
returns table (
  id uuid,
  full_name text,
  profile_image_url text,
  home_city text,
  age int,
  heading_to text,
  heading_from date,
  heading_until date,
  online boolean,
  connection text,
  since timestamptz
)
language sql stable security definer set search_path = ''
as $$
  with me as (
    select p.id, coalesce(p.is_verified, false) as verified
    from public.profiles p
    where p.id = (select auth.uid())
  )
  select o.id,
         nullif(btrim(o.full_name), ''),
         o.profile_image_url,
         nullif(btrim(o.home_city), ''),
         extract(year from age(o.date_of_birth))::int,
         case when o.heading_to is not null
               and coalesce(o.heading_until, o.heading_from, current_date) >= current_date
              then o.heading_to end,
         o.heading_from,
         o.heading_until,
         me.verified and coalesce(o.last_seen_at > now() - interval '5 minutes', false),
         case when c.status = 'accepted' then 'connected'
              when c.requester = me.id then 'sent'
              else 'received' end,
         coalesce(c.responded_at, c.created_at)
  from public.connections c
  join me on me.id in (c.requester, c.addressee)
  join public.profiles o
    on o.id = case when c.requester = me.id then c.addressee else c.requester end
  where not public.is_blocked_between(me.id, o.id)
  order by coalesce(c.responded_at, c.created_at) desc;
$$;

-- Signed-in travellers only: new functions are open to everyone
-- (PUBLIC) until this says otherwise.
revoke execute on function
  public.touch_presence(),
  public.set_heading(text, date, date),
  public.connect_people(text, text, boolean, int),
  public.connect_request(uuid),
  public.connect_respond(uuid, boolean),
  public.connect_remove(uuid),
  public.my_connections()
from public, anon;

grant execute on function
  public.touch_presence(),
  public.set_heading(text, date, date),
  public.connect_people(text, text, boolean, int),
  public.connect_request(uuid),
  public.connect_respond(uuid, boolean),
  public.connect_remove(uuid),
  public.my_connections()
to authenticated;

-- ------------------------------------------------------------ updates

-- my_updates, as before, plus two kinds of event: someone asked to
-- connect with you, and someone accepted your request.
create or replace function public.my_updates(p_since timestamp with time zone)
 returns json
 language sql
 stable security definer
 set search_path to ''
as $function$
  with me as (select (select auth.uid()) as id),
  hidden as (
    select blocked_id as uid from public.user_blocks, me where blocker_id = me.id
    union
    select blocker_id from public.user_blocks, me where blocked_id = me.id
  ),
  new_requests as (
    select r.id, r.trip_id, r.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'Someone') as who,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'Day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what,
           t.category
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on t.creator_id = me.id
    left join public.profiles p on p.id = r.requester_id
    where r.status = 'pending'
      and r.created_at > p_since
      and r.requester_id not in (select uid from hidden)
  ),
  answered as (
    select r.id, r.trip_id, r.status, r.responded_at,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'the day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on r.requester_id = me.id
    where r.responded_at is not null
      and r.responded_at > p_since
      and r.status in ('accepted', 'declined')
  ),
  messages as (
    select g.id as squad_id, g.name, g.kind,
           count(*) as n,
           max(m.created_at) as last_at,
           (array_agg(m.body order by m.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(btrim(p.full_name), ''), 'Someone') order by m.created_at desc))[1] as last_who
    from public.trip_group_messages m
    join public.trip_groups g on g.id = m.group_id
    join public.trip_group_members mem on mem.group_id = g.id
    join me on mem.user_id = me.id
    left join public.profiles p on p.id = m.user_id
    where m.created_at > p_since
      and m.user_id <> me.id
      and m.kind in ('text', 'photo')
      and m.user_id not in (select uid from hidden)
    group by g.id, g.name, g.kind
  ),
  verification as (
    select v.id, v.status, v.note, v.reviewed_at
    from public.verification_requests v
    join me on v.user_id = me.id
    where v.reviewed_at is not null
      and v.reviewed_at > p_since
      and v.status in ('approved', 'rejected')
  ),
  replies as (
    select t.id as ticket_id, t.subject,
           count(*) as n,
           max(m.created_at) as last_at
    from public.ticket_messages m
    join public.support_tickets t on t.id = m.ticket_id
    join me on t.user_id = me.id
    where m.from_staff
      and not m.internal
      and m.created_at > p_since
    group by t.id, t.subject
  ),
  connect_asks as (
    select c.id, c.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.addressee = me.id
    left join public.profiles p on p.id = c.requester
    where c.status = 'pending'
      and c.created_at > p_since
      and c.requester not in (select uid from hidden)
  ),
  connect_yes as (
    select c.id, c.responded_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.requester = me.id
    left join public.profiles p on p.id = c.addressee
    where c.status = 'accepted'
      and c.responded_at > p_since
      and c.addressee not in (select uid from hidden)
  )
  select json_build_object(
    'now', now(),
    'events', coalesce((
      select json_agg(e order by e->>'at')
      from (
        select json_build_object(
          'kind', 'request', 'id', 'req-' || id, 'trip_id', trip_id, 'at', created_at,
          'title', who || ' wants to join your ' ||
                   case when category = 'City Plans' then 'plan' else 'trip' end,
          'body', what || '. Open Batasari to accept or decline.'
        ) as e from new_requests
        union all
        select json_build_object(
          'kind', status, 'id', 'ans-' || id, 'trip_id', trip_id, 'at', responded_at,
          'title', case when status = 'accepted' then 'You''re in!' else 'Request not accepted' end,
          'body', case when status = 'accepted'
                       then 'Your request to join ' || what || ' was accepted. Say hi in the squad chat.'
                       else 'Your request to join ' || what || ' wasn''t accepted this time.' end
        ) from answered
        union all
        select json_build_object(
          'kind', 'message', 'id', 'msg-' || squad_id || '-' || extract(epoch from last_at)::bigint,
          'squad_id', squad_id, 'at', last_at,
          'title', case when kind = 'direct' then last_who
                        else coalesce(nullif(btrim(name), ''), 'Your squad') end,
          'body', case when n > 1 then n || ' new messages · ' else '' end ||
                  case when kind = 'direct' then '' else last_who || ': ' end ||
                  left(coalesce(last_body, ''), 120)
        ) from messages
        union all
        select json_build_object(
          'kind', 'verification', 'id', 'ver-' || id, 'at', reviewed_at,
          'title', case when status = 'approved' then 'You''re verified'
                        else 'Verification photo not approved' end,
          'body', case when status = 'approved'
                       then 'The Verified tick now shows next to your name.'
                       else coalesce(nullif(rtrim(btrim(note), '.'), '') || '. ', '') ||
                            'Open Profile to try again.' end
        ) from verification
        union all
        select json_build_object(
          'kind', 'support', 'id', 'sup-' || ticket_id || '-' || extract(epoch from last_at)::bigint,
          'at', last_at,
          'title', 'Support replied',
          'body', 'About "' || left(coalesce(subject, 'your ticket'), 60) || '". '
                  || 'Open Help & Support -> My Support Tickets to read it.'
        ) from replies
        union all
        select json_build_object(
          'kind', 'connect', 'id', 'con-' || id, 'at', created_at,
          'title', who || ' wants to connect',
          'body', 'Open Connect to accept or decline.'
        ) from connect_asks
        union all
        select json_build_object(
          'kind', 'connected', 'id', 'cok-' || id, 'at', responded_at,
          'title', 'You''re connected with ' || who,
          'body', who || ' accepted your request. See them in Connect -> My connections.'
        ) from connect_yes
      ) x
    ), '[]'::json)
  );
$function$;
