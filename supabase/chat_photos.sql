-- Applied as migration chat_photos.
--
-- Photos in squad and one-to-one chats. Stored in the private
-- 'chat-photos' bucket at <sender id>/<chat id>/<time>.jpg - sender
-- first, so deleting an account empties that user's folder like every
-- other bucket. Only members of that chat (and staff, for reports) can
-- open them; the app shows them through short-lived signed links.

alter table public.trip_group_messages
  drop constraint trip_group_messages_kind_check,
  add constraint trip_group_messages_kind_check
    check (kind = any (array['text', 'location', 'system', 'photo']));

-- A photo message must point at a file its sender uploaded to this chat.
drop policy trip_group_messages_insert on public.trip_group_messages;
create policy trip_group_messages_insert on public.trip_group_messages
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and kind = any (array['text', 'location', 'photo'])
    and public.is_group_member(group_id)
    and (
      kind <> 'photo'
      or (meta ->> 'path') like (select auth.uid())::text || '/' || group_id::text || '/%'
    )
  );

-- is_group_member() for a storage folder name, which is text and may not
-- be a uuid at all.
create or replace function public.is_group_member_folder(p_folder text)
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case
    when p_folder ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then public.is_group_member(p_folder::uuid)
    else false
  end;
$function$;

revoke all on function public.is_group_member_folder(text) from public, anon;
grant execute on function public.is_group_member_folder(text) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-photos', 'chat-photos', false, 8388608,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create policy chat_photos_upload_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'chat-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and public.is_group_member_folder((storage.foldername(name))[2])
  );

create policy chat_photos_read_members on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-photos'
    and (
      public.is_group_member_folder((storage.foldername(name))[2])
      or public.is_staff()
    )
  );

create policy chat_photos_delete_own on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'chat-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
