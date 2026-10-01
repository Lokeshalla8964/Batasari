-- Release 2 database fixes. Safe to run more than once.
-- Run in Supabase: SQL Editor -> New query -> paste all -> Run.

-- 1. UPI IDs could never be saved: Postgres caps a regex repeat count at
--    255, so {2,256} made the check itself fail ("invalid repetition
--    count") for every non-empty UPI ID.
alter table public.profiles drop constraint if exists profiles_upi_id_check;
alter table public.profiles add constraint profiles_upi_id_check
  check (upi_id is null or upi_id ~ '^[A-Za-z0-9._-]{2,64}@[A-Za-z]{2,64}$');

-- 2. Support tickets: one set of rules. There were two overlapping sets
--    (one made free tickets 'normal', the next 'low'; assignment ran
--    twice). Kept: set_ticket_sla (priority + deadline) and
--    auto_assign_ticket (to whoever is on shift with the fewest).
drop trigger if exists on_ticket_created on public.support_tickets;
drop trigger if exists on_ticket_priority on public.support_tickets;
drop trigger if exists on_ticket_respond_by on public.support_tickets;

create or replace function public.set_ticket_sla()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  tier text;
begin
  begin
    tier := public.user_tier(new.user_id);
  exception when others then
    tier := 'free';
  end;

  -- Safety comes first for everyone: reports of a person, scams,
  -- feeling unsafe on a trip.
  if lower(coalesce(new.category, '')) in ('safety', 'emergency') then
    new.priority := 'urgent';
    new.respond_by := now() + interval '30 minutes';
  elsif tier = 'premium' then
    new.priority := 'normal';
    new.respond_by := now() + interval '4 hours';
  else
    new.priority := 'low';
    new.respond_by := now() + interval '24 hours';
  end if;

  return new;
end;
$function$;

-- 3. Real likes on posts (they lived only on one screen before).
create table if not exists public.travel_post_likes (
  post_id uuid not null references public.travel_posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
alter table public.travel_post_likes enable row level security;

drop policy if exists travel_post_likes_select on public.travel_post_likes;
drop policy if exists travel_post_likes_insert on public.travel_post_likes;
drop policy if exists travel_post_likes_delete on public.travel_post_likes;
create policy travel_post_likes_select on public.travel_post_likes
  for select to authenticated using (true);
create policy travel_post_likes_insert on public.travel_post_likes
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy travel_post_likes_delete on public.travel_post_likes
  for delete to authenticated using (user_id = (select auth.uid()));

grant select, insert, delete on public.travel_post_likes to authenticated;
revoke all on public.travel_post_likes from anon;

-- 4. Staff can remove a reported post.
drop policy if exists travel_posts_staff_delete on public.travel_posts;
create policy travel_posts_staff_delete on public.travel_posts
  for delete to authenticated using (public.is_staff());

-- 5. Trending counts trips still underway, not only ones yet to start.
create or replace function public.trending_places(p_limit integer default 8)
 returns table(place text, trips bigint)
 language sql
 stable security definer
 set search_path to ''
as $function$
  select initcap(lower(btrim(
           case when t.category in ('City Plans', 'Hidden Gems')
                  or nullif(btrim(t.destination), '') is null
                then t.city else t.destination end
         ))) as place,
         count(*) as trips
  from public.companion_trips t
  where t.status = 'open'
    and coalesce(t.return_date, t.trip_date) >= current_date
    and t.trip_date <= current_date + 45
  group by 1
  order by 2 desc, 1
  limit greatest(1, least(p_limit, 20));
$function$;

-- 6. Fares saved for a few hours, so every search doesn't spend the
--    train/flight services' small free allowance. Server-only.
create table if not exists public.fare_cache (
  key text primary key,
  payload jsonb not null,
  fetched_at timestamptz not null default now()
);
alter table public.fare_cache enable row level security;
revoke all on public.fare_cache from anon, authenticated;

select 'Batasari v2 fixes applied' as status;
