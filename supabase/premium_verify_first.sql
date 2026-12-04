-- Premium members first in the staff list of verification requests
-- (Lokesh's notebook, 4 Dec 2026: Premium gets the instant check; an
-- unclear one waits for a person, with Premium first in line). Adds a
-- premium column for the portal's Premium tag. Safe to run more than
-- once. Run in Supabase: SQL Editor -> New query -> paste all -> Run.
--
-- As it is live on 4 Dec 2026, with premium added and the order changed.
-- A new column changes what the function returns, so it is dropped and
-- made again; the portal asks for it fresh on every load.

drop function if exists public.staff_verification_queue();

create function public.staff_verification_queue()
 returns table(id uuid, user_id uuid, full_name text, profile_image_url text, gender text,
               code text, checks jsonb, has_side boolean, created_at timestamp with time zone,
               auto_check jsonb, premium boolean)
 language sql
 stable security definer
 set search_path to ''
as $function$
  select r.id, r.user_id, p.full_name, p.profile_image_url,
         coalesce(r.gender, public.gender_of(r.user_id)), r.code, r.checks,
         r.side_path is not null, r.created_at,
         (select jsonb_build_object('outcome', a.outcome, 'why', a.why, 'verdict', a.verdict,
                                    'retry', a.retry, 'at', a.checked_at)
          from public.verification_auto_checks a
          where a.request_id = r.id),
         public.user_tier(r.user_id) = 'premium'
  from public.verification_requests r
  left join public.profiles p on p.id = r.user_id
  where r.status = 'pending'
    and public.staff_can_verify(coalesce(r.gender, public.gender_of(r.user_id)))
  order by (public.user_tier(r.user_id) = 'premium') desc, r.created_at
  limit 100;
$function$;

revoke all on function public.staff_verification_queue() from public, anon;
grant execute on function public.staff_verification_queue() to authenticated;
