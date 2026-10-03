-- ============================================================
-- SECURITY TIGHTENING (release 4)
-- ============================================================
--
-- From a security review of the app, website, portals and database:
--
--   * Posts: the author's name now comes from their profile, and a
--     post's photo must sit in the author's own folder. Before, the
--     app sent both and the database took them as given - so anyone
--     could post as "Batasari Team", or point a post at another
--     person's photo.
--   * Profile photos: must be the person's own upload in the avatars
--     folder. A "javascript:" address saved there would have run in
--     the staff portal when a reviewer clicked the photo.
--   * The avatars bucket takes only images, up to 8 MB, the same as
--     travel-posts and chat-photos. It accepted any file of any size,
--     which let anyone host web pages or large files on Batasari's
--     storage.
--
-- Every existing row already passes these checks (checked before
-- writing this). Run once in the Supabase SQL Editor.

-- ------------------------------------------------------------
-- POSTS
-- ------------------------------------------------------------

create or replace function public.travel_posts_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  select nullif(btrim(p.full_name), '')
    into v_name
    from public.profiles p
   where p.id = new.author_id;

  new.author_name := coalesce(v_name, 'Traveller');

  if new.image_url is not null and (
       new.image_url not like
         'https://iglnnsbtdbipkgiijbjg.supabase.co/storage/v1/object/public/travel-posts/'
         || new.author_id::text || '/%'
       or new.image_url like '%..%'
     ) then
    raise exception 'A post photo must be your own upload'
      using errcode = '22023';
  end if;

  return new;
end;
$$;

drop trigger if exists travel_posts_guard on public.travel_posts;

create trigger travel_posts_guard
  before insert on public.travel_posts
  for each row execute function public.travel_posts_guard();

-- ------------------------------------------------------------
-- PROFILE PHOTOS
-- ------------------------------------------------------------

alter table public.profiles
  drop constraint if exists profiles_image_url_own_avatar;

alter table public.profiles
  add constraint profiles_image_url_own_avatar check (
    profile_image_url is null
    or profile_image_url = ''
    or (
      profile_image_url like
        'https://iglnnsbtdbipkgiijbjg.supabase.co/storage/v1/object/public/avatars/'
        || id::text || '/%'
      and profile_image_url not like '%..%'
    )
  );

-- ------------------------------------------------------------
-- AVATARS BUCKET
-- ------------------------------------------------------------

update storage.buckets
   set file_size_limit = 8388608,
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
 where id = 'avatars';

select 'Batasari v4 security ready' as done;
