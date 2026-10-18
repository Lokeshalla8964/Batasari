-- =====================================================================
-- v11b: fun notifications in the traveller's own language first
-- =====================================================================
-- Run once in the Supabase SQL Editor (v11 is already in). Safe to run
-- again. Lokesh, 2026-10-18: "whoever keeps the languages the user
-- speaks, in their language show them". Someone who chose Telugu or
-- Hindi now gets a line in that language every week; English comes only
-- after all of their language's lines have been used (a line is never
-- sent twice). Everyone else keeps getting English. The same change is
-- in v11_release_107.sql, so running v11 again keeps it.

create or replace function public.my_nudge()
returns json
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me uuid := (select auth.uid());
  local_now timestamp := now() at time zone 'Asia/Kolkata';
  today date := (now() at time zone 'Asia/Kolkata')::date;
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

  -- Polite hours only: 10 am to 8 pm in India.
  if extract(hour from local_now) < 10 or extract(hour from local_now) >= 20 then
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
    and t.status = 'open';

  select t.destination into top_place
  from public.companion_trips t
  where t.trip_date between today and today + 21
    and t.status = 'open'
    and nullif(btrim(t.destination), '') is not null
  group by t.destination
  having count(*) >= 2
  order by count(*) desc, t.destination
  limit 1;

  select l.* into line
  from public.nudge_lines l
  where l.active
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
  -- Their own language first (Lokesh, 2026-10-18): someone who chose
  -- Telugu or Hindi hears it every week, and English only once every line
  -- in their language has been used. Lines built on live trips come up
  -- more often.
  order by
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
    'at', now()
  );
end;
$$;

revoke all on function public.my_nudge() from public, anon;
grant execute on function public.my_nudge() to authenticated;
