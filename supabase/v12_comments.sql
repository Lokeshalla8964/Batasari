-- ============================================================
-- v12: COMMENTS ON POSTS, WITH LIKES (Lokesh, 19 Oct 2026)
-- ============================================================
--
-- Run this whole file once in the Supabase SQL Editor. It is safe to
-- run again.
--
-- Like Instagram: everyone signed in can comment on a post, reply to a
-- comment (one level deep, with @name), and like a comment with a
-- heart. Posts already have their own heart (travel_post_likes).
--
-- Kept safe the way the rest of Batasari is:
--   * the post's author can delete any comment on it, and turn
--     comments off for that post;
--   * blocked people (either way round) never see each other's
--     comments and can't comment on each other's posts;
--   * no phone numbers or links - the same rule as secret places;
--   * at most 20 comments in 10 minutes from one person;
--   * three reports hide a comment until staff look at it.
--
-- The app only ever goes through the functions below. The tables
-- themselves are closed to it (staff can read them), so none of the
-- rules above can be stepped around.

-- ------------------------------------------------------------
-- Tables
-- ------------------------------------------------------------

create table if not exists public.travel_post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.travel_posts (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  -- A reply: always the top comment of its thread, as on Instagram.
  parent_id uuid references public.travel_post_comments (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  -- Three reports hide a comment until staff look at it.
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists travel_post_comments_post_idx
  on public.travel_post_comments (post_id, created_at);
create index if not exists travel_post_comments_user_idx
  on public.travel_post_comments (user_id, created_at);
create index if not exists travel_post_comments_parent_idx
  on public.travel_post_comments (parent_id);

create table if not exists public.travel_post_comment_likes (
  comment_id uuid not null references public.travel_post_comments (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);

create index if not exists travel_post_comment_likes_user_idx
  on public.travel_post_comment_likes (user_id);

create table if not exists public.travel_post_comment_reports (
  comment_id uuid not null references public.travel_post_comments (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  reason text,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);

create index if not exists travel_post_comment_reports_user_idx
  on public.travel_post_comment_reports (user_id);

-- The post's author can switch comments off for one post.
alter table public.travel_posts add column if not exists comments_off boolean not null default false;

alter table public.travel_post_comments enable row level security;
alter table public.travel_post_comment_likes enable row level security;
alter table public.travel_post_comment_reports enable row level security;

revoke all on public.travel_post_comments from anon, authenticated;
revoke all on public.travel_post_comment_likes from anon, authenticated;
revoke all on public.travel_post_comment_reports from anon, authenticated;

-- Staff can read them all, hidden ones too; nobody else reads the
-- tables directly.
grant select on public.travel_post_comments to authenticated;
grant select on public.travel_post_comment_reports to authenticated;

drop policy if exists travel_post_comments_staff_read on public.travel_post_comments;
create policy travel_post_comments_staff_read on public.travel_post_comments
  for select to authenticated using (public.is_staff());

drop policy if exists travel_post_comment_reports_staff_read on public.travel_post_comment_reports;
create policy travel_post_comment_reports_staff_read on public.travel_post_comment_reports
  for select to authenticated using (public.is_staff());

-- ------------------------------------------------------------
-- Reading
-- ------------------------------------------------------------

-- How many comments each post in the feed has, as the caller sees them,
-- and the newest one for the line under the post. (Dropped first so a
-- second run can't trip over the shape of an older copy.)
drop function if exists public.post_comment_counts(uuid[]);
create or replace function public.post_comment_counts(p_posts uuid[])
returns table (post_id uuid, comments integer, last_name text, last_body text)
language sql
stable
security definer
set search_path to ''
as $$
  with hidden as (
    select blocked_id as uid from public.user_blocks where blocker_id = (select auth.uid())
    union
    select blocker_id from public.user_blocks where blocked_id = (select auth.uid())
  ),
  visible as (
    select c.post_id, c.user_id, c.body, c.created_at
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
  newest as (
    select distinct on (v.post_id) v.post_id,
           coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Traveller') as name,
           v.body
    from visible v
    left join public.profiles p on p.id = v.user_id
    order by v.post_id, v.created_at desc
  )
  select c.post_id, c.n, n.name, n.body
  from counts c
  left join newest n on n.post_id = c.post_id;
$$;

-- One post's comments, oldest first, with first names, photos, hearts,
-- and whether the caller may delete each one.
create or replace function public.post_comments(p_post uuid)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  hidden as (
    select blocked_id as uid from public.user_blocks, me where blocker_id = me.id
    union
    select blocker_id from public.user_blocks, me where blocked_id = me.id
  ),
  post as (
    select id, author_id, comments_off from public.travel_posts where id = p_post
  ),
  visible as (
    select c.*
    from public.travel_post_comments c
    where c.post_id = p_post
      and not c.hidden
      and c.user_id not in (select uid from hidden)
      -- A reply goes with the comment it answers.
      and (c.parent_id is null or exists (
            select 1 from public.travel_post_comments top
            where top.id = c.parent_id and not top.hidden
              and top.user_id not in (select uid from hidden)))
    order by c.created_at
    limit 500
  ),
  hearts as (
    select l.comment_id, count(*)::integer as n,
           bool_or(l.user_id = (select id from me)) as mine
    from public.travel_post_comment_likes l
    where l.comment_id in (select id from visible)
    group by l.comment_id
  )
  select json_build_object(
    'comments_off', coalesce((select comments_off from post), false),
    'is_owner', coalesce((select author_id from post) = (select id from me), false),
    'comments', coalesce((
      select json_agg(json_build_object(
        'id', v.id,
        'parent_id', v.parent_id,
        'user_id', v.user_id,
        'name', coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Traveller'),
        'avatar_url', p.profile_image_url,
        'verified', coalesce(p.is_verified, false),
        'body', v.body,
        'created_at', v.created_at,
        'likes', coalesce(h.n, 0),
        'liked', coalesce(h.mine, false),
        'mine', v.user_id = (select id from me),
        'can_delete', v.user_id = (select id from me)
                      or (select author_id from post) = (select id from me)
                      or public.is_staff()
      ) order by v.created_at)
      from visible v
      left join public.profiles p on p.id = v.user_id
      left join hearts h on h.comment_id = v.id
    ), '[]'::json)
  );
$$;

-- ------------------------------------------------------------
-- Writing
-- ------------------------------------------------------------

create or replace function public.add_post_comment(
  p_post uuid,
  p_body text,
  p_parent uuid default null
)
returns json
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_post record;
  v_parent uuid;
  v_body text := btrim(regexp_replace(coalesce(p_body, ''), '\s+', ' ', 'g'));
  v_row public.travel_post_comments%rowtype;
begin
  if v_me is null then
    raise exception 'Sign in to comment' using errcode = '42501';
  end if;

  if public.am_i_suspended() then
    raise exception 'Your account is paused, so you can''t comment right now' using errcode = '42501';
  end if;

  select id, author_id, comments_off into v_post
  from public.travel_posts where id = p_post;

  if not found then
    raise exception 'This post was deleted' using errcode = 'P0002';
  end if;

  if v_post.comments_off and v_post.author_id is distinct from v_me then
    raise exception 'Comments are off for this post' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = v_me and b.blocked_id = v_post.author_id)
       or (b.blocker_id = v_post.author_id and b.blocked_id = v_me)
  ) then
    raise exception 'You can''t comment on this post' using errcode = '42501';
  end if;

  -- A reply to a reply joins the same thread, as on Instagram.
  if p_parent is not null then
    select coalesce(c.parent_id, c.id) into v_parent
    from public.travel_post_comments c
    where c.id = p_parent and c.post_id = p_post and not c.hidden;

    if v_parent is null then
      raise exception 'That comment was deleted' using errcode = 'P0002';
    end if;
  end if;

  if char_length(v_body) = 0 then
    raise exception 'Write something first' using errcode = '22023';
  end if;

  if char_length(v_body) > 500 then
    raise exception 'Keep it under 500 letters' using errcode = '22023';
  end if;

  -- No phone numbers (ten digits or more, spaced or dashed) and no
  -- links - the same rule as secret places.
  if v_body ~ '(\d[ -]?){10,}'
     or v_body ~* '(https?://|www\.|wa\.me|t\.me|\.(com|in|net|org|co|link|ly)\y)' then
    raise exception 'Please leave out phone numbers and links' using errcode = '22023';
  end if;

  if not public.rate_limit_hit('comment:' || v_me::text, 20, 600) then
    raise exception 'That''s a lot of comments - try again in a few minutes' using errcode = 'P0001';
  end if;

  insert into public.travel_post_comments (post_id, user_id, parent_id, body)
  values (p_post, v_me, v_parent, v_body)
  returning * into v_row;

  return json_build_object(
    'id', v_row.id,
    'parent_id', v_row.parent_id,
    'body', v_row.body,
    'created_at', v_row.created_at
  );
end;
$$;

-- The commenter, the post's author, or staff. Its replies go with it.
create or replace function public.delete_post_comment(p_comment uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_c record;
begin
  select c.user_id, p.author_id into v_c
  from public.travel_post_comments c
  join public.travel_posts p on p.id = c.post_id
  where c.id = p_comment;

  if not found then
    return false;
  end if;

  if v_me is null or not (v_c.user_id = v_me or v_c.author_id = v_me or public.is_staff()) then
    raise exception 'You can delete your own comments, and any comment on your own post' using errcode = '42501';
  end if;

  delete from public.travel_post_comments where id = p_comment;

  return true;
end;
$$;

-- Hearts a comment, or takes the heart back. Answers the new count.
create or replace function public.set_post_comment_like(p_comment uuid, p_liked boolean)
returns integer
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in to like comments' using errcode = '42501';
  end if;

  if public.am_i_suspended() then
    raise exception 'Your account is paused right now' using errcode = '42501';
  end if;

  if not exists (select 1 from public.travel_post_comments where id = p_comment and not hidden) then
    raise exception 'That comment was deleted' using errcode = 'P0002';
  end if;

  if p_liked then
    insert into public.travel_post_comment_likes (comment_id, user_id)
    values (p_comment, v_me)
    on conflict do nothing;
  else
    delete from public.travel_post_comment_likes
    where comment_id = p_comment and user_id = v_me;
  end if;

  return (select count(*)::integer from public.travel_post_comment_likes where comment_id = p_comment);
end;
$$;

-- One report per person per comment; the third hides it until staff
-- look. The app also opens a Safety ticket naming the comment.
create or replace function public.report_post_comment(p_comment uuid, p_reason text default null)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'Sign in to report' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.travel_post_comments
    where id = p_comment and user_id <> v_me
  ) then
    return false;
  end if;

  insert into public.travel_post_comment_reports (comment_id, user_id, reason)
  values (p_comment, v_me, nullif(left(btrim(coalesce(p_reason, '')), 500), ''))
  on conflict do nothing;

  if (select count(*) from public.travel_post_comment_reports where comment_id = p_comment) >= 3 then
    update public.travel_post_comments set hidden = true where id = p_comment;
  end if;

  return true;
end;
$$;

-- The post's author turns comments off (or on again) for that post.
create or replace function public.set_post_comments_off(p_post uuid, p_off boolean)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
begin
  update public.travel_posts
  set comments_off = coalesce(p_off, false)
  where id = p_post and author_id = (select auth.uid());

  return found;
end;
$$;

-- Staff: a hidden comment back on show, its reports cleared.
create or replace function public.staff_restore_post_comment(p_comment uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $$
begin
  if not public.is_staff() then
    raise exception 'Staff only' using errcode = '42501';
  end if;

  delete from public.travel_post_comment_reports where comment_id = p_comment;
  update public.travel_post_comments set hidden = false where id = p_comment;

  return found;
end;
$$;

revoke all on function public.post_comment_counts(uuid[]) from public, anon;
revoke all on function public.post_comments(uuid) from public, anon;
revoke all on function public.add_post_comment(uuid, text, uuid) from public, anon;
revoke all on function public.delete_post_comment(uuid) from public, anon;
revoke all on function public.set_post_comment_like(uuid, boolean) from public, anon;
revoke all on function public.report_post_comment(uuid, text) from public, anon;
revoke all on function public.set_post_comments_off(uuid, boolean) from public, anon;
revoke all on function public.staff_restore_post_comment(uuid) from public, anon;

grant execute on function public.post_comment_counts(uuid[]) to authenticated;
grant execute on function public.post_comments(uuid) to authenticated;
grant execute on function public.add_post_comment(uuid, text, uuid) to authenticated;
grant execute on function public.delete_post_comment(uuid) to authenticated;
grant execute on function public.set_post_comment_like(uuid, boolean) to authenticated;
grant execute on function public.report_post_comment(uuid, text) to authenticated;
grant execute on function public.set_post_comments_off(uuid, boolean) to authenticated;
grant execute on function public.staff_restore_post_comment(uuid) to authenticated;

-- ------------------------------------------------------------
-- Notifications: new comments on my post, replies to my comment
-- (my_updates as in v11, with two more kinds of event)
-- ------------------------------------------------------------

create or replace function public.my_updates(p_since timestamp with time zone)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  with me as (select (select auth.uid()) as id),
  hidden as (
    select blocked_id as uid from public.user_blocks, me where blocker_id = me.id
    union
    select blocker_id from public.user_blocks, me where blocked_id = me.id
  ),
  new_requests as (
    select r.id, r.trip_id, r.requester_id, r.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'Someone') as who,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'Day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what,
           t.category
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on t.creator_id = me.id
    left join public.profiles p on p.id = r.requester_id
    where r.status = 'pending'
      and not r.muted
      and r.created_at > p_since
      and r.requester_id not in (select uid from hidden)
  ),
  answered as (
    select r.id, r.trip_id, r.status, r.responded_at,
           case when t.category = 'City Plans'
                then coalesce(nullif(t.activity, 'Something else'), 'the day out') ||
                     coalesce(' at ' || nullif(btrim(t.destination), ''), ' in ' || t.city)
                else coalesce(nullif(btrim(t.destination), ''), t.city) end as what
    from public.companion_trip_requests r
    join public.companion_trips t on t.id = r.trip_id
    join me on r.requester_id = me.id
    where r.responded_at is not null
      and r.responded_at > p_since
      and r.status in ('accepted', 'declined')
  ),
  messages as (
    select g.id as squad_id, g.name, g.kind,
           count(*) as n,
           max(m.created_at) as last_at,
           (array_agg(m.body order by m.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(btrim(p.full_name), ''), 'Someone') order by m.created_at desc))[1] as last_who
    from public.trip_group_messages m
    join public.trip_groups g on g.id = m.group_id
    join public.trip_group_members mem on mem.group_id = g.id
    join me on mem.user_id = me.id
    left join public.profiles p on p.id = m.user_id
    where m.created_at > p_since
      and m.user_id <> me.id
      and m.kind in ('text', 'photo')
      and m.user_id not in (select uid from hidden)
    group by g.id, g.name, g.kind
  ),
  verification as (
    select v.id, v.status, v.note, v.reviewed_at
    from public.verification_requests v
    join me on v.user_id = me.id
    where v.reviewed_at is not null
      and v.reviewed_at > p_since
      and v.status in ('approved', 'rejected')
  ),
  paused as (
    select p.verified_paused_at, p.verified_pause_reason
    from public.profiles p
    join me on p.id = me.id
    where p.verified_paused_at > p_since
      and not coalesce(p.is_verified, false)
  ),
  replies as (
    select t.id as ticket_id, t.subject,
           count(*) as n,
           max(m.created_at) as last_at
    from public.ticket_messages m
    join public.support_tickets t on t.id = m.ticket_id
    join me on t.user_id = me.id
    where m.from_staff
      and not m.internal
      and m.created_at > p_since
    group by t.id, t.subject
  ),
  connect_asks as (
    select c.id, c.requester, c.created_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.addressee = me.id
    left join public.profiles p on p.id = c.requester
    where c.status = 'pending'
      and c.created_at > p_since
      and c.requester not in (select uid from hidden)
  ),
  -- New comments on my posts, one line per post (v12).
  post_comments as (
    select c.post_id, count(*) as n,
           max(c.created_at) as last_at,
           (array_agg(c.body order by c.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone')
                      order by c.created_at desc))[1] as last_who
    from public.travel_post_comments c
    join public.travel_posts tp on tp.id = c.post_id
    join me on tp.author_id = me.id
    left join public.profiles p on p.id = c.user_id
    where c.created_at > p_since
      and c.user_id <> me.id
      and not c.hidden
      and c.user_id not in (select uid from hidden)
    group by c.post_id
  ),
  -- Replies to my comments on someone else's post (v12). On my own
  -- post, post_comments has already told me.
  comment_replies as (
    select c.post_id, count(*) as n,
           max(c.created_at) as last_at,
           (array_agg(c.body order by c.created_at desc))[1] as last_body,
           (array_agg(coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Someone')
                      order by c.created_at desc))[1] as last_who
    from public.travel_post_comments c
    join public.travel_post_comments parent on parent.id = c.parent_id
    join me on parent.user_id = me.id
    join public.travel_posts tp on tp.id = c.post_id
    left join public.profiles p on p.id = c.user_id
    where c.created_at > p_since
      and c.user_id <> me.id
      and tp.author_id is distinct from me.id
      and not c.hidden
      and c.user_id not in (select uid from hidden)
    group by c.post_id
  ),
  connect_yes as (
    select c.id, c.addressee, c.responded_at,
           coalesce(nullif(btrim(p.full_name), ''), 'A traveller') as who
    from public.connections c
    join me on c.requester = me.id
    left join public.profiles p on p.id = c.addressee
    where c.status = 'accepted'
      and c.responded_at > p_since
      and c.addressee not in (select uid from hidden)
  )
  select json_build_object(
    'now', now(),
    'events', coalesce((
      select json_agg(e order by e->>'at')
      from (
        select json_build_object(
          'kind', 'request', 'id', 'req-' || id, 'trip_id', trip_id, 'at', created_at,
          'request_id', id, 'user_id', requester_id,
          'title', who || ' wants to join your ' ||
                   case when category = 'City Plans' then 'plan' else 'trip' end,
          'body', what || '. Open Batasari to accept or decline.'
        ) as e from new_requests
        union all
        select json_build_object(
          'kind', status, 'id', 'ans-' || id, 'trip_id', trip_id, 'at', responded_at,
          'request_id', id,
          'title', case when status = 'accepted' then 'You''re in!' else 'Request not accepted' end,
          'body', case when status = 'accepted'
                       then 'Your request to join ' || what || ' was accepted. Say hi in the squad chat.'
                       else 'Your request to join ' || what || ' wasn''t accepted this time.' end
        ) from answered
        union all
        select json_build_object(
          'kind', 'message', 'id', 'msg-' || squad_id || '-' || extract(epoch from last_at)::bigint,
          'squad_id', squad_id, 'squad_kind', kind, 'at', last_at,
          'title', case when kind = 'direct' then last_who
                        else coalesce(nullif(btrim(name), ''), 'Your squad') end,
          'body', case when n > 1 then n || ' new messages · ' else '' end ||
                  case when kind = 'direct' then '' else last_who || ': ' end ||
                  left(coalesce(last_body, ''), 120)
        ) from messages
        union all
        select json_build_object(
          'kind', 'verification', 'id', 'ver-' || id, 'at', reviewed_at,
          'title', case when status = 'approved' then 'You''re verified'
                        else 'Verification photo not approved' end,
          'body', case when status = 'approved'
                       then 'The Verified tick now shows next to your name.'
                       else coalesce(nullif(rtrim(btrim(note), '.'), '') || '. ', '') ||
                            'Open Profile to try again.' end
        ) from verification
        union all
        select json_build_object(
          'kind', 'verification',
          'id', 'pause-' || extract(epoch from verified_paused_at)::bigint,
          'at', verified_paused_at,
          'title', 'Your Verified tick is paused',
          'body', coalesce(nullif(rtrim(btrim(verified_pause_reason), '.'), '') || '. ', '') ||
                  'Take a new face check in Profile to get it back.'
        ) from paused
        union all
        select json_build_object(
          'kind', 'support', 'id', 'sup-' || ticket_id || '-' || extract(epoch from last_at)::bigint,
          'ticket_id', ticket_id, 'at', last_at,
          'title', 'Support replied',
          'body', 'About "' || left(coalesce(subject, 'your ticket'), 60) || '". '
                  || 'Open Help & Support -> My Support Tickets to read it.'
        ) from replies
        union all
        select json_build_object(
          'kind', 'connect', 'id', 'con-' || id, 'at', created_at,
          'connection_id', id, 'user_id', requester,
          'title', who || ' wants to connect',
          'body', 'Open Connect to accept or decline.'
        ) from connect_asks
        union all
        select json_build_object(
          'kind', 'connected', 'id', 'cok-' || id, 'at', responded_at,
          'connection_id', id, 'user_id', addressee,
          'title', 'You''re connected with ' || who,
          'body', who || ' accepted your request. See them in Connect -> My connections.'
        ) from connect_yes
        union all
        select json_build_object(
          'kind', 'comment', 'id', 'cmt-' || post_id || '-' || extract(epoch from last_at)::bigint,
          'post_id', post_id, 'at', last_at,
          'title', case when n > 1 then n || ' new comments on your post'
                        else last_who || ' commented on your post' end,
          'body', case when n > 1 then last_who || ': ' else '' end || left(coalesce(last_body, ''), 120)
        ) from post_comments
        union all
        select json_build_object(
          'kind', 'comment', 'id', 'rep-' || post_id || '-' || extract(epoch from last_at)::bigint,
          'post_id', post_id, 'at', last_at,
          'title', last_who || ' replied to your comment',
          'body', left(coalesce(last_body, ''), 120)
        ) from comment_replies
      ) x
    ), '[]'::json)
  );
$$;

grant execute on function public.my_updates(timestamp with time zone) to authenticated;
