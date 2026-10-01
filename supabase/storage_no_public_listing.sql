-- Applied as migration storage_no_public_listing (security review).
--
-- Profile and post photos stay public by their links (public buckets
-- don't need a read rule for that), but nobody can list the buckets'
-- contents any more - listing showed every user's id. Each person can
-- still list their own folder.

drop policy if exists avatars_public_read on storage.objects;
drop policy if exists "public read travel post images" on storage.objects;

create policy avatars_list_own on storage.objects
  for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy travel_posts_list_own on storage.objects
  for select to authenticated
  using (bucket_id = 'travel-posts' and (storage.foldername(name))[1] = (select auth.uid())::text);
