-- The newest comments under each post in the feed (Lokesh's notebook,
-- 4 Dec 2026: show more of the comments under each post, with a box to
-- write one right there). Safe to run more than once.
-- Run in Supabase: SQL Editor -> New query -> paste all -> Run.
--
-- post_comment_counts() sends one comment per post; this sends up to
-- p_each of the newest, oldest of them first, for the posts on screen -
-- in one call, with the same rules: hidden comments, people blocked
-- either way, and replies to a hidden comment all left out. It is a new
-- function, so app versions that call post_comment_counts() are not
-- touched.

create or replace function public.post_comment_previews(
  p_posts uuid[],
  p_each integer default 3
)
 returns table(post_id uuid, comments integer, latest json)
 language sql
 stable security definer
 set search_path to ''
as $function$
  with hidden as (
    select blocked_id as uid from public.user_blocks where blocker_id = (select auth.uid())
    union
    select blocker_id from public.user_blocks where blocked_id = (select auth.uid())
  ),
  visible as (
    select c.id, c.post_id, c.user_id, c.body, c.created_at
    from public.travel_post_comments c
    where c.post_id = any (p_posts)
      and not c.hidden
      and c.user_id not in (select uid from hidden)
      and (c.parent_id is null or exists (
            select 1 from public.travel_post_comments top
            where top.id = c.parent_id and not top.hidden
              and top.user_id not in (select uid from hidden)))
  ),
  counts as (
    select v.post_id, count(*)::integer as n from visible v group by v.post_id
  ),
  ranked as (
    select v.*,
           row_number() over (partition by v.post_id order by v.created_at desc) as nth
    from visible v
  )
  select c.post_id,
         c.n,
         coalesce((
           select json_agg(json_build_object(
                    'id', r.id,
                    'name', coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Traveller'),
                    'body', r.body,
                    'mine', r.user_id = (select auth.uid())
                  ) order by r.created_at)
           from ranked r
           left join public.profiles p on p.id = r.user_id
           where r.post_id = c.post_id
             and r.nth <= greatest(1, least(coalesce(p_each, 3), 10))
         ), '[]'::json)
  from counts c;
$function$;

revoke all on function public.post_comment_previews(uuid[], integer) from public, anon;
grant execute on function public.post_comment_previews(uuid[], integer) to authenticated;
