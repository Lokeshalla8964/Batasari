-- Notifications with a bit of fun (20 Dec 2026).
--
-- Lokesh: notifications "like Zomato or Rapido ... based on the task the
-- user was doing ... some concerns ... small jokes", but "not on
-- everything" and never about celebrities or real people. The samples
-- he approved: build/tmp/samples/notifications-2026-12-20.
--
-- What changes in my_updates():
--   * "You're in" names the host and the date. "Request not accepted"
--     becomes a kinder "Not this time", with the real number of other
--     trips leaving this weekend.
--   * Four new reminders, worked out from the clock (no new table):
--       - the evening before a trip (6 pm), to the host and everyone in;
--       - a join request left unanswered for a day, to the host;
--       - a public trip still without a request after 2 days, to the host;
--       - the morning after a trip (11 am), to the host and everyone in.
--     Each comes once (the app remembers what it showed), only while it
--     is still true, and never at night: a request or an empty trip that
--     comes due between 9 pm and 9 am waits for 9 am.
--   * Telugu for people who listed Telugu in their profile, as my_nudge()
--     already does. Everyone else gets English.
--   * Every fun line also carries plain_title / plain_body: with Fun
--     reminders off in Settings, the app shows those (from 1.2.1 and the
--     web app; older Android builds show the fun ones).
--   * Jokes only on trip notes. Money, safety, verification, chats,
--     comments and support keep their plain words.
--   * Old kinds are reused so a tap opens the right screen even in the
--     Android app already on people's phones: trip reminders open the
--     trip's squad chat ('accepted'), a waiting request opens the request
--     ('request'), a trip with no requests opens the trip ('plan_invite').
--   * Day plans (City Plans) and cancelled trips get no new reminders.
--
-- Also four new weekly lines for my_nudge(), in English and Telugu.
--
-- Every name and number comes from the database. Safe to run again.

-- A time moved out of the night: 9 pm - 9 am (India) waits for 9 am.
create or replace function public.notify_daytime(p_at timestamptz)
returns timestamptz
language sql
stable
set search_path to ''
as $$
  select case
    when extract(hour from p_at at time zone 'Asia/Kolkata') >= 21
      then (((p_at at time zone 'Asia/Kolkata')::date + 1) + time '09:00')
           at time zone 'Asia/Kolkata'
    when extract(hour from p_at at time zone 'Asia/Kolkata') < 9
      then ((p_at at time zone 'Asia/Kolkata')::date + time '09:00')
           at time zone 'Asia/Kolkata'
    else p_at
  end;
$$;

revoke all on function public.notify_daytime(timestamptz) from public, anon, authenticated;

create or replace function public.my_updates(p_since timestamptz)
returns json
language sql
stable
security definer
set search_path to ''
as $function$
  with me as (select (select auth.uid()) as id),
  hidden as (
    select blocked_id as uid from public.user_blocks, me where blocker_id = me.id
    union
    select blocker_id from public.user_blocks, me where blocked_id = me.id
  ),
  -- Telugu for people who listed it, as my_nudge() does.
  lang as (
    select coalesce((
      select lower(coalesce(p.languages, '')) like '%telugu%'
      from public.profiles p, me
      where p.id = me.id
    ), false) as te
  ),
  -- Today in India, and the coming weekend (Friday - Sunday), counted
  -- the way my_nudge() counts it.
  wk as (
    select d as today,
           case when extract(isodow from d)::int in (6, 7)
                then d - (extract(isodow from d)::int - 5)
                else d + ((5 - extract(isodow from d)::int + 7) % 7) end as friday
    from (select (now() at time zone 'Asia/Kolkata')::date as d) x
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
      and not r.muted
      and r.created_at > p_since
      and r.requester_id not in (select uid from hidden)
  ),
  answered as (
    select r.id, r.trip_id, r.status, r.responded_at, t.trip_date,
           case when t.category = 'City Plans' then 'plan' else 'trip' end as noun,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'the day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what,
           coalesce(nullif(split_part(btrim(h.full_name), ' ', 1), ''), 'The host') as host,
           (select count(*)
            from public.companion_trips o, wk
            where o.trip_date between greatest(wk.friday, wk.today) and wk.friday + 2
              and o.status = 'open'
              and o.visibility = 'public'
              and o.id <> r.trip_id
              and o.creator_id <> me.id) as others
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on r.requester_id = me.id
    left join public.profiles h on h.id = t.creator_id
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
  paused as (
    select p.verified_paused_at, p.verified_pause_reason
    from public.profiles p
    join me on p.id = me.id
    where p.verified_paused_at > p_since
      and not coalesce(p.is_verified, false)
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
  -- Plans someone invited me to (v13).
  plan_invites as (
    select i.trip_id, i.created_at,
           coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone') as who,
           t.trip_date
    from public.companion_trip_invites i
    join me on i.invitee_id = me.id
    join public.companion_trips t on t.id = i.trip_id
    left join public.profiles p on p.id = i.invited_by
    where i.created_at > p_since
      and i.invited_by not in (select uid from hidden)
  ),
  -- New comments on my posts, one line per post (v12).
  post_comments as (
    select c.post_id, count(*) as n,
           max(c.created_at) as last_at,
           (array_agg(c.body order by c.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone')
                      order by c.created_at desc))[1] as last_who
    from public.travel_post_comments c
    join public.travel_posts tp on tp.id = c.post_id
    join me on tp.author_id = me.id
    left join public.profiles p on p.id = c.user_id
    where c.created_at > p_since
      and c.user_id <> me.id
      and not c.hidden
      and c.user_id not in (select uid from hidden)
    group by c.post_id
  ),
  -- Replies to my comments on someone else's post (v12). On my own
  -- post, post_comments has already told me.
  comment_replies as (
    select c.post_id, count(*) as n,
           max(c.created_at) as last_at,
           (array_agg(c.body order by c.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone')
                      order by c.created_at desc))[1] as last_who
    from public.travel_post_comments c
    join public.travel_post_comments parent on parent.id = c.parent_id
    join me on parent.user_id = me.id
    join public.travel_posts tp on tp.id = c.post_id
    left join public.profiles p on p.id = c.user_id
    where c.created_at > p_since
      and c.user_id <> me.id
      and tp.author_id is distinct from me.id
      and not c.hidden
      and c.user_id not in (select uid from hidden)
    group by c.post_id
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
  ),
  -- Trips I'm on (20 Dec 2026): my own, or one I was let into, around
  -- today. n is how many were let in, which is also how many others I
  -- go with (a member goes with the host and the other members).
  going as (
    select t.id, t.trip_date, t.return_date, t.created_at,
           nullif(btrim(t.start_time), '') as start_time,
           coalesce(nullif(btrim(t.destination), ''), t.city) as what,
           (select count(*) from public.companion_trip_requests a
            where a.trip_id = t.id and a.status = 'accepted') as n
    from public.companion_trips t, me, wk
    where t.category <> 'City Plans'
      and t.status <> 'cancelled'
      and t.trip_date between wk.today - 60 and wk.today + 1
      and (t.creator_id = me.id
           or (exists (select 1 from public.companion_trip_requests a
                       where a.trip_id = t.id
                         and a.requester_id = me.id
                         and a.status = 'accepted')
               and t.creator_id not in (select uid from hidden)))
  ),
  -- The evening before: 6 pm the day before the trip.
  tomorrow as (
    select g.*,
           ((g.trip_date - 1) + time '18:00') at time zone 'Asia/Kolkata' as at,
           case when g.start_time is not null and g.n > 0
                  then 'You leave at ' || g.start_time || ' with ' || g.n ||
                       case when g.n = 1 then ' other. ' else ' others. ' end
                when g.start_time is not null
                  then 'You leave at ' || g.start_time || '. '
                when g.n > 0
                  then 'You''re going with ' || g.n ||
                       case when g.n = 1 then ' other. ' else ' others. ' end
                else '' end as facts,
           case when g.start_time is not null and g.n > 0
                  then g.start_time || ' ki, inka ' || g.n || ' mandi tho. '
                when g.start_time is not null
                  then g.start_time || ' ki bayaluderali. '
                when g.n > 0
                  then 'Inka ' || g.n || ' mandi tho. '
                else '' end as facts_te
    from going g, wk
    where g.trip_date = wk.today + 1
  ),
  -- The morning after: 11 am the day after the last day, for a day.
  -- Only when someone went along (there's a squad to settle up in).
  back as (
    select g.*,
           ((coalesce(g.return_date, g.trip_date) + 1) + time '11:00') at time zone 'Asia/Kolkata' as at
    from going g
    where g.n >= 1
  ),
  -- A request to my trip still unanswered a day later.
  waiting as (
    select r.id, r.trip_id, r.requester_id,
           coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone') as who,
           coalesce(nullif(btrim(t.destination), ''), t.city) as what,
           public.notify_daytime(r.created_at + interval '1 day') as at
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on t.creator_id = me.id
    left join public.profiles p on p.id = r.requester_id
    where r.status = 'pending'
      and not r.muted
      and t.category <> 'City Plans'
      and t.status <> 'cancelled'
      and t.trip_date >= (select today from wk)
      and r.created_at > now() - interval '4 days'
      and r.requester_id not in (select uid from hidden)
  ),
  -- My public trip, 2 days old, and nobody has asked to join yet.
  empty as (
    select t.id, coalesce(nullif(btrim(t.destination), ''), t.city) as what,
           public.notify_daytime(t.created_at + interval '2 days') as at
    from public.companion_trips t
    join me on t.creator_id = me.id
    where t.category <> 'City Plans'
      and t.status = 'open'
      and t.visibility = 'public'
      and t.trip_date > (select today from wk)
      and t.created_at > now() - interval '6 days'
      and not exists (select 1 from public.companion_trip_requests r where r.trip_id = t.id)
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
          'title', case when status = 'accepted'
                        then case when lang.te then 'Confirm! 🎉' else 'You''re in! 🎉' end
                        else case when lang.te then 'Ee sari kudaraledu' else 'Not this time' end end,
          'body', case
            when status = 'accepted' and lang.te
              then host || ' yes chepparu. ' || to_char(trip_date, 'FMDy DD Mon') || ' ' ||
                   what || ' ' || noun || ' official ga fix. Squad chat lo hi cheppandi.'
            when status = 'accepted'
              then host || ' said yes. ' || upper(left(what, 1)) || substr(what, 2) ||
                   ' on ' || to_char(trip_date, 'FMDy DD Mon') ||
                   ' is officially happening. Say hi in the squad chat.'
            when lang.te
              then host || ' ' || what || ' ' || noun || ' ee sari kudaraledu. ' ||
                   case when others = 1 then 'Ee weekend inka 1 trip undi.'
                        when others > 1 then 'Ee weekend inka ' || others || ' trips unnayi.'
                        else 'Inka em unnayo chudandi, leda mee trip start cheyyandi.' end
            else host || '''s ' ||
                 case when noun = 'plan' then lower(left(what, 1)) || substr(what, 2) else what end ||
                 ' ' || noun || ' didn''t work out. ' ||
                 case when others = 1 then '1 other trip leaves this weekend.'
                      when others > 1 then others || ' other trips leave this weekend.'
                      else 'See what else is leaving, or start your own.' end
          end,
          'plain_title', case when status = 'accepted' then 'You''re in!' else 'Request not accepted' end,
          'plain_body', case when status = 'accepted'
                             then 'Your request to join ' || what || ' was accepted. Say hi in the squad chat.'
                             else 'Your request to join ' || what || ' wasn''t accepted this time.' end
        ) from answered, lang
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
          'kind', 'verification',
          'id', 'pause-' || extract(epoch from verified_paused_at)::bigint,
          'at', verified_paused_at,
          'title', 'Your Verified tick is paused',
          'body', coalesce(nullif(rtrim(btrim(verified_pause_reason), '.'), '') || '. ', '') ||
                  'Take a new face check in Profile to get it back.'
        ) from paused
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
        union all
        select json_build_object(
          'kind', 'comment', 'id', 'cmt-' || post_id || '-' || extract(epoch from last_at)::bigint,
          'post_id', post_id, 'at', last_at,
          'title', case when n > 1 then n || ' new comments on your post'
                        else last_who || ' commented on your post' end,
          'body', case when n > 1 then last_who || ': ' else '' end || left(coalesce(last_body, ''), 120)
        ) from post_comments
        union all
        select json_build_object(
          'kind', 'comment', 'id', 'rep-' || post_id || '-' || extract(epoch from last_at)::bigint,
          'post_id', post_id, 'at', last_at,
          'title', last_who || ' replied to your comment',
          'body', left(coalesce(last_body, ''), 120)
        ) from comment_replies
        union all
        select json_build_object(
          'kind', 'plan_invite', 'id', 'inv-' || trip_id, 'trip_id', trip_id, 'at', created_at,
          'title', who || ' invited you to a day out',
          'body', 'On ' || to_char(trip_date, 'FMDay DD Mon') || '. Open Batasari to see the plan and join.'
        ) from plan_invites
        union all
        -- The evening before the trip.
        select json_build_object(
          'kind', 'accepted', 'id', 'tom-' || tomorrow.id, 'trip_id', tomorrow.id, 'at', tomorrow.at,
          'title', case when lang.te then 'Repu ' || what || '. Bag ready na? 🎒'
                        else what || ' tomorrow. Bag packed? 🎒' end,
          'body', case when lang.te
                       then facts_te || 'Charger, ID, water bottle - migatavanni optional.'
                       else facts || 'Charger, ID, water bottle - everything else is optional.' end,
          'plain_title', 'Your ' || what || ' trip is tomorrow',
          'plain_body', facts || 'Have a safe trip.'
        ) from tomorrow, lang
        where tomorrow.at > p_since
          and tomorrow.at <= now()
          and tomorrow.at > tomorrow.created_at
        union all
        -- The morning after the trip.
        select json_build_object(
          'kind', 'accepted', 'id', 'back-' || back.id, 'trip_id', back.id, 'at', back.at,
          'title', case when lang.te then what || ' nunchi vacheysara? Core memory unlocked'
                        else 'Back from ' || what || '? Core memory unlocked' end,
          'body', case when lang.te
                       then 'Safe ga intiki cheraru ani anukuntunnam. Squad lo evaru emi pay chesaro add cheyyandi.'
                       else 'Hope you got home safe. Add who paid for what in the squad, and say if you''d travel with them again.' end,
          'plain_title', 'Back from ' || what || '?',
          'plain_body', 'Add who paid for what in the squad, and say if you''d travel with them again.'
        ) from back, lang
        where back.at > p_since
          and back.at <= now()
          and now() < back.at + interval '1 day'
        union all
        -- A request waiting a day for an answer.
        select json_build_object(
          'kind', 'request', 'id', 'wait-' || waiting.id, 'trip_id', trip_id, 'at', waiting.at,
          'request_id', waiting.id, 'user_id', requester_id,
          'title', case when lang.te then who || ' request: seen lo vadilesara?'
                        else who || '''s request: left on seen?' end,
          'body', case when lang.te
                       then who || ' mee ' || what || ' trip ki join avvalani adigaru. Yes aina No aina cheppandi - vallu plan chesukuntaru.'
                       else who || ' is still waiting to hear about your ' || what || ' trip. A yes or a no - both help them plan.' end,
          'plain_title', who || ' is waiting for your answer',
          'plain_body', who || ' asked to join your ' || what || ' trip. Open Batasari to accept or decline.'
        ) from waiting, lang
        where waiting.at > p_since
          and waiting.at <= now()
          and now() < waiting.at + interval '1 day'
        union all
        -- A public trip nobody has asked to join after 2 days.
        select json_build_object(
          'kind', 'plan_invite', 'id', 'zero-' || empty.id, 'trip_id', empty.id, 'at', empty.at,
          'title', what || ' trip: 0 requests, 100% potential',
          'body', case when lang.te
                       then 'Mee invite link ni oka group chat lo share cheyyandi. Friends of friends kuda request pampochu.'
                       else 'Share your invite link in a group chat - friends of friends can ask to join too.' end,
          'plain_title', 'No requests yet for your ' || what || ' trip',
          'plain_body', 'Share your invite link in a group chat to find people to go with.'
        ) from empty, lang
        where empty.at > p_since
          and empty.at <= now()
          and now() < empty.at + interval '1 day'
      ) x
    ), '[]'::json)
  );
$function$;

-- Four weekly lines in everyday meme shapes, English and Telugu. {n} is
-- the real number of public trips leaving this weekend (my_nudge()).
insert into public.nudge_lines (id, lang, needs, moment, opens, title, body) values
  (241, 'en', 'trips', 'friday_evening', 'trips',
   'POV: it''s Friday and there''s no plan',
   '{n} trips leave this weekend on Batasari. Pick one.'),
  (242, 'te', 'trips', 'friday_evening', 'trips',
   'POV: Friday vachindi, plan ledu',
   'Ee weekend Batasari lo {n} trips unnayi. Okati choose cheyyandi.'),
  (243, 'en', 'none', 'wednesday_evening', 'create',
   'Red flag: "we''ll plan later"',
   'Green flag: a squad with a date. Make the plan in Batasari.'),
  (244, 'te', 'none', 'wednesday_evening', 'create',
   'Red flag: "tarvata plan cheddam"',
   'Green flag: date fix chesina squad. Batasari lo plan cheyyandi.'),
  (245, 'en', 'none', 'monday_morning', 'trips',
   'This weekend could have been a trip',
   'The next one still can. See what''s leaving this weekend.'),
  (246, 'te', 'none', 'monday_morning', 'trips',
   'Ee weekend kuda intlone na?',
   'Next weekend ala avvakudadu. Bayaluderutunna trips chudandi.'),
  (247, 'en', 'none', 'month_start', 'planner',
   'Me: I''ll save money. Also me: opens Batasari',
   'Good news: split the costs and see the price per person before you go.'),
  (248, 'te', 'none', 'month_start', 'planner',
   'Nenu: money save chestha. 5 min tarvata: Batasari open',
   'Good news: cost split chesi, okkariki entha avutundo mundhe chudandi.')
on conflict (id) do update set
  lang = excluded.lang,
  needs = excluded.needs,
  moment = excluded.moment,
  opens = excluded.opens,
  title = excluded.title,
  body = excluded.body,
  active = true;
