-- ============================================================
-- ONE TRIP, NOT SIX
-- ============================================================
--
-- 8 Oct 2026: with nothing on screen to say a trip had been posted,
-- testers tapped Post again and again - one trip went up six times in
-- 52 seconds. The app now says "Trip posted" and finds the first copy
-- instead of making another; this stops copies from any app version,
-- including 1.0.3 already on phones.
--
-- The same person posting the same trip (category, from, to and date)
-- again within a day is refused, with the hint duplicate_trip. A
-- different date, place or category is a different trip. To change a
-- trip, edit it.
--
-- Run once in the Supabase SQL Editor. Safe to run again.
-- ============================================================

create or replace function public.guard_trip_post()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if (select auth.uid()) is null then
    return new;
  end if;

  if not coalesce((select p.is_verified from public.profiles p where p.id = new.creator_id), false) then
    raise exception 'Get the Verified tick first: open My Profile and tap Get the Verified tick.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  if exists (
    select 1
    from public.companion_trips t
    where t.creator_id = new.creator_id
      and t.category = new.category
      and t.trip_date = new.trip_date
      and lower(btrim(coalesce(t.city, ''))) = lower(btrim(coalesce(new.city, '')))
      and lower(btrim(coalesce(t.destination, ''))) = lower(btrim(coalesce(new.destination, '')))
      and t.created_at > now() - interval '1 day'
  ) then
    raise exception 'You''ve already posted this trip - it''s on Home and in My trips.'
      using errcode = 'unique_violation', hint = 'duplicate_trip';
  end if;

  return new;
end;
$function$;
