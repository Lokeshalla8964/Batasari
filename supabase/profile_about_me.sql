-- Applied as migration profile_about_me.
--
-- "About me": what other travellers see on a trip or a join request.
-- Never income, religion or caste - the owner's rule. Age is shown as
-- years only, from date_of_birth; the date itself stays private.
alter table public.profiles
  add column if not exists bio text
    check (bio is null or char_length(bio) <= 200),
  add column if not exists occupation text
    check (occupation is null or char_length(occupation) <= 60),
  add column if not exists travel_budget text
    check (travel_budget is null or travel_budget in ('budget', 'comfort')),
  add column if not exists travel_pace text
    check (travel_pace is null or travel_pace in ('planner', 'spontaneous'));

create or replace function public.public_about(p_user uuid)
 returns json
 language sql
 stable security definer
 set search_path to ''
as $function$
  select json_build_object(
    'bio', nullif(btrim(p.bio), ''),
    'occupation', nullif(btrim(p.occupation), ''),
    'age', case when p.date_of_birth is null then null
                else extract(year from age(p.date_of_birth))::int end,
    'home_city', nullif(btrim(p.home_city), ''),
    'languages', nullif(btrim(p.languages), ''),
    'travel_interests', nullif(btrim(p.travel_interests), ''),
    'travel_budget', p.travel_budget,
    'travel_pace', p.travel_pace
  )
  from public.profiles p
  where p.id = p_user;
$function$;

revoke all on function public.public_about(uuid) from public, anon;
grant execute on function public.public_about(uuid) to authenticated;

-- Members could set is_verified on their own row. Update is now limited
-- to the columns a member may edit.
revoke update on public.profiles from authenticated;
grant update (
  full_name, email, phone, date_of_birth, gender, home_city, destination,
  favourite_destination, languages, travel_interests, profile_image_url,
  updated_at, last_lat, last_lng, location_updated_at, share_location,
  upi_id, bio, occupation, travel_budget, travel_pace
) on public.profiles to authenticated;
