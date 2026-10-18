-- ============================================================
-- v9: every update says what it opens
-- ============================================================
--
-- my_updates() feeds the phone notifications (and, from the next app
-- update, the in-app banner and the Notifications screen). Until now a
-- tap on a notification could only open the app's home page: an event
-- said what happened, but not which request, person or ticket it was
-- about. Each event now carries the ids the app needs to open the
-- exact place, and to show the small profile card with Accept and
-- Decline straight away:
--
--   request    request_id, user_id (who asked), trip_id
--   accepted / declined
--              request_id, trip_id
--   message    squad_id, squad_kind ('direct' for a one-to-one chat)
--   support    ticket_id
--   connect    connection_id, user_id (who asked - connect_respond
--              takes this id)
--   connected  connection_id, user_id (who accepted)
--   verification
--              nothing more: it opens the profile
--
-- Only fields are added; titles, bodies, ids and the order are as
-- before, so the app already installed keeps working unchanged. Same
-- signature, so the existing grants stay.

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
    select r.id, r.trip_id, r.requester_id, r.created_at,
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
    select c.id, c.requester, c.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.addressee = me.id
    left join public.profiles p on p.id = c.requester
    where c.status = 'pending'
      and c.created_at > p_since
      and c.requester not in (select uid from hidden)
  ),
  connect_yes as (
    select c.id, c.addressee, c.responded_at,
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
          'request_id', id, 'user_id', requester_id,
          'title', who || ' wants to join your ' ||
                   case when category = 'City Plans' then 'plan' else 'trip' end,
          'body', what || '. Open Batasari to accept or decline.'
        ) as e from new_requests
        union all
        select json_build_object(
          'kind', status, 'id', 'ans-' || id, 'trip_id', trip_id, 'at', responded_at,
          'request_id', id,
          'title', case when status = 'accepted' then 'You''re in!' else 'Request not accepted' end,
          'body', case when status = 'accepted'
                       then 'Your request to join ' || what || ' was accepted. Say hi in the squad chat.'
                       else 'Your request to join ' || what || ' wasn''t accepted this time.' end
        ) from answered
        union all
        select json_build_object(
          'kind', 'message', 'id', 'msg-' || squad_id || '-' || extract(epoch from last_at)::bigint,
          'squad_id', squad_id, 'squad_kind', kind, 'at', last_at,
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
          'ticket_id', ticket_id, 'at', last_at,
          'title', 'Support replied',
          'body', 'About "' || left(coalesce(subject, 'your ticket'), 60) || '". '
                  || 'Open Help & Support -> My Support Tickets to read it.'
        ) from replies
        union all
        select json_build_object(
          'kind', 'connect', 'id', 'con-' || id, 'at', created_at,
          'connection_id', id, 'user_id', requester,
          'title', who || ' wants to connect',
          'body', 'Open Connect to accept or decline.'
        ) from connect_asks
        union all
        select json_build_object(
          'kind', 'connected', 'id', 'cok-' || id, 'at', responded_at,
          'connection_id', id, 'user_id', addressee,
          'title', 'You''re connected with ' || who,
          'body', who || ' accepted your request. See them in Connect -> My connections.'
        ) from connect_yes
      ) x
    ), '[]'::json)
  );
$function$;
