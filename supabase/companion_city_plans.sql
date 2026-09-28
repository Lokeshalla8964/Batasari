-- Applied as migration companion_city_plans.
--
-- Day plans in your own city with people you haven't met yet: roam
-- the city, shop, a movie, a food walk - then split what you spend in
-- the squad. Companion trips of category 'City Plans', with the
-- meeting point in destination and what you're doing in activity.
alter table public.companion_trips
  drop constraint companion_trips_category_check;

alter table public.companion_trips
  add constraint companion_trips_category_check
  check (category = any (array[
    'Weekend Trips', 'Budget Trips', 'Spiritual Trips', 'Hidden Gems',
    'Bike Rides', 'City Plans'
  ]));

alter table public.companion_trips
  add column if not exists activity text
    check (activity is null or activity = any (array[
      'Roam the city', 'Shopping', 'Movie', 'Food walk', 'Cafe hopping',
      'Sports', 'Event or concert', 'Something else'
    ])),
  add column if not exists start_time text
    check (start_time is null or char_length(start_time) <= 10);
