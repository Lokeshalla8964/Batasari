-- Applied as migration trending_places.
--
-- "Trending now": where people are going, by how many open, upcoming
-- trips and day plans are posted there. Counts only; anyone may read.
create or replace function public.trending_places(p_limit int default 10)
 returns table (place text, trips bigint)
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
    and t.trip_date >= current_date
    and t.trip_date <= current_date + 45
  group by 1
  order by 2 desc, 1
  limit greatest(1, least(p_limit, 20));
$function$;

grant execute on function public.trending_places(int) to anon, authenticated;
