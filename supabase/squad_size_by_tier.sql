-- Applied as migration squad_size_by_tier.
--
-- "A squad holds up to 15 people, or 100 with Premium" - enforced in
-- the database, not just the app's form. Squads made from an accepted
-- trip request keep their trip's size; direct chats stay at 2.
create or replace function public.enforce_squad_size_by_tier()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  cap integer;
begin
  if new.kind <> 'squad' or new.companion_trip_id is not null then
    return new;
  end if;

  cap := case when public.user_tier(new.owner_id) = 'premium' then 100 else 15 end;

  if new.max_members > cap then
    raise exception 'Squads hold up to % people on your plan. Premium squads hold up to 100.', cap
      using errcode = 'check_violation';
  end if;

  return new;
end;
$function$;

create trigger trip_groups_size_by_tier
  before insert or update of max_members on public.trip_groups
  for each row execute function public.enforce_squad_size_by_tier();
