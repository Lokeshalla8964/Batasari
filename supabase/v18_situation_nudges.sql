-- ============================================================
-- v18: FUN REMINDERS AT THE RIGHT MOMENT (Lokesh, 1 Nov 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- "The memes should reach the users very very logically, based on the
-- situations." The weekly fun note (my_nudge, v11 / v13) went out at
-- any polite hour. Now it goes out only at a moment that fits what
-- people are doing, and the lines written for that moment come first:
--
--   monday_morning     Monday, 10 am - 12      "Same person. Two days apart."
--   wednesday_evening  Wednesday, 6 - 8 pm     when the group starts planning
--   friday_evening     Friday, 4 - 8 pm        the weekend is here
--   month_start        the 1st and 2nd, 6 - 8 pm   salary day
--
-- Still at most one a week, never in someone's first two days, never a
-- line twice, their own language first, and Settings > Fun reminders
-- turns it off. The existing lines (no moment) go out on Wednesday and
-- Friday evenings, when people plan weekends.
--
-- Each line also says what a tap opens: trips leaving soon (as before),
-- Create (start a squad, plan a day out) or the trip planner (costs).

alter table public.nudge_lines
  add column if not exists moment text,
  add column if not exists opens text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.nudge_lines'::regclass and conname = 'nudge_lines_moment_check'
  ) then
    alter table public.nudge_lines
      add constraint nudge_lines_moment_check
      check (moment is null or moment in
        ('monday_morning', 'wednesday_evening', 'friday_evening', 'month_start'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.nudge_lines'::regclass and conname = 'nudge_lines_opens_check'
  ) then
    alter table public.nudge_lines
      add constraint nudge_lines_opens_check
      check (opens is null or opens in ('trips', 'create', 'planner'));
  end if;
end $$;

-- Which moment [at] is in India, or null between moments. The salary
-- days win over a Monday or a Friday that falls on them.
create or replace function public.nudge_moment(at timestamptz)
returns text
language sql
immutable
set search_path to ''
as $$
  select case
    when extract(hour from at at time zone 'Asia/Kolkata') < 10
      or extract(hour from at at time zone 'Asia/Kolkata') >= 20 then null
    when extract(day from at at time zone 'Asia/Kolkata') in (1, 2)
      and extract(hour from at at time zone 'Asia/Kolkata') >= 18 then 'month_start'
    when extract(isodow from at at time zone 'Asia/Kolkata') = 1
      and extract(hour from at at time zone 'Asia/Kolkata') < 12 then 'monday_morning'
    when extract(isodow from at at time zone 'Asia/Kolkata') = 3
      and extract(hour from at at time zone 'Asia/Kolkata') >= 18 then 'wednesday_evening'
    when extract(isodow from at at time zone 'Asia/Kolkata') = 5
      and extract(hour from at at time zone 'Asia/Kolkata') >= 16 then 'friday_evening'
  end;
$$;

-- Whether a line with [line_moment] may go out at [now_moment]: its own
-- moment, or - for a line with none - the weekend-planning evenings.
create or replace function public.nudge_line_fits(line_moment text, now_moment text)
returns boolean
language sql
immutable
set search_path to ''
as $$
  select now_moment is not null
     and (coalesce(line_moment = now_moment, false)
          or (line_moment is null and now_moment in ('wednesday_evening', 'friday_evening')));
$$;

-- The lines for each moment. Original, from situation-memes.txt.
insert into public.nudge_lines (id, lang, needs, moment, opens, title, body) values
  (201, 'en', 'none', 'monday_morning', 'trips',
   'Same person. Two days apart.',
   'Monday 9 am you, and Sunday 6 am you on a hilltop. Be the second one more often - plan this weekend.'),
  (202, 'te', 'none', 'monday_morning', 'trips',
   'Monday blues aa?',
   'Monday nunchi Friday varaku bratukutham. Weekend lo jeevistham. Ee weekend plan ippude.'),
  (211, 'en', 'none', 'wednesday_evening', 'create',
   '247 messages. 0 trips.',
   'The group chat is planning again. Make the plan in a squad - chat, day plan and split costs in one place.'),
  (212, 'te', 'none', 'wednesday_evening', 'create',
   'Group lo plan, ground lo zero?',
   '200 messages tarvata kuda trip ledu? Squad pettandi - chat, plan, split anni oke chota.'),
  (221, 'en', 'none', 'friday_evening', 'trips',
   'Friends cancelled again?',
   'The mountains didn''t. Find people going the same way this weekend.'),
  (222, 'te', 'none', 'friday_evening', 'trips',
   'Friends cancel chesara?',
   'Trip cancel avvakkarledu. Ee weekend mee daari lo veltunna vaallani chudandi.'),
  (223, 'en', 'none', 'friday_evening', 'create',
   'Work from home, day 5',
   'Same chair, same four walls. Plan a day out this weekend - even one day outside counts.'),
  (224, 'te', 'none', 'friday_evening', 'create',
   'Weekend antha phone lone na?',
   'Prapanchamlo gadapandi. Ee weekend oka day out plan cheyyandi.'),
  (231, 'en', 'none', 'month_start', 'planner',
   'Salary credited. Trip pending?',
   'Rent, EMI, bills - done. See what that trip really costs before you go.'),
  (232, 'te', 'none', 'month_start', 'planner',
   'Salary vachindi. Trip eppudu?',
   'Ee nela trip budget entha? Travel, stay, tickets - app lo chudandi.')
on conflict (id) do update set
  lang = excluded.lang, needs = excluded.needs, moment = excluded.moment,
  opens = excluded.opens, title = excluded.title, body = excluded.body,
  active = true;

-- The weekly note: as live (v13), plus the moment.
create or replace function public.my_nudge()
returns json
language plpgsql
security definer
set search_path to ''
as $$
declare
  me uuid := (select auth.uid());
  today date := (now() at time zone 'Asia/Kolkata')::date;
  now_moment text := public.nudge_moment(now());
  langs text;
  joined timestamptz;
  friday date;
  weekend_trips integer;
  top_place text;
  line public.nudge_lines%rowtype;
begin
  if me is null then
    return null;
  end if;

  -- Only at a moment that fits (which also keeps to 10 am - 8 pm).
  if now_moment is null then
    return null;
  end if;

  -- At most one a week.
  if exists (
    select 1 from public.nudge_sent s
    where s.user_id = me and s.sent_at > now() - interval '7 days'
  ) then
    return null;
  end if;

  select lower(coalesce(p.languages, '')), p.created_at
    into langs, joined
  from public.profiles p
  where p.id = me;

  -- Not in someone's first two days.
  if joined is null or joined > now() - interval '2 days' then
    return null;
  end if;

  -- The coming weekend: Friday to Sunday (this week's, until Sunday).
  friday := today + ((5 - extract(isodow from today)::int + 7) % 7);
  if extract(isodow from today)::int in (6, 7) then
    friday := today - (extract(isodow from today)::int - 5);
  end if;

  select count(*) into weekend_trips
  from public.companion_trips t
  where t.trip_date between greatest(friday, today) and friday + 2
    and t.status = 'open'
    and t.visibility = 'public';

  select t.destination into top_place
  from public.companion_trips t
  where t.trip_date between today and today + 21
    and t.status = 'open'
    and t.visibility = 'public'
    and nullif(btrim(t.destination), '') is not null
  group by t.destination
  having count(*) >= 2
  order by count(*) desc, t.destination
  limit 1;

  select l.* into line
  from public.nudge_lines l
  where l.active
    and public.nudge_line_fits(l.moment, now_moment)
    and (l.lang = 'en'
         or (l.lang = 'te' and langs like '%telugu%')
         or (l.lang = 'hi' and langs like '%hindi%'))
    and (l.needs = 'none'
         or (l.needs = 'trips' and weekend_trips >= 2)
         or (l.needs = 'place' and top_place is not null))
    and not exists (
      select 1 from public.nudge_sent s
      where s.user_id = me and s.line_id = l.id
    )
  -- The line written for this moment first; then their own language
  -- first (Lokesh, 2026-10-18); lines built on live trips come up more.
  order by
    case when l.moment = now_moment then 0 else 1 end,
    case when l.lang = 'en' then 1 else 0 end,
    case when l.needs = 'none' then random() else random() * 0.6 end
  limit 1;

  if not found then
    return null;
  end if;

  insert into public.nudge_sent (user_id, line_id) values (me, line.id);

  return json_build_object(
    'id', 'nudge-' || line.id,
    'kind', 'nudge',
    'title', replace(replace(line.title, '{n}', weekend_trips::text), '{place}', coalesce(top_place, '')),
    'body', replace(replace(line.body, '{n}', weekend_trips::text), '{place}', coalesce(top_place, '')),
    'place', case when line.needs = 'place' then top_place end,
    'opens', coalesce(line.opens, 'trips'),
    'at', now()
  );
end;
$$;

revoke all on function public.my_nudge() from public, anon;
grant execute on function public.my_nudge() to authenticated;

-- Confirm: the ten new lines, and what moment it is right now.
select count(*) filter (where moment is not null) as moment_lines,
       public.nudge_moment(now()) as moment_now
from public.nudge_lines;
