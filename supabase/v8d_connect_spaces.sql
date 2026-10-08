-- ============================================================
-- CONNECT: All, or only your own group (Women, Men, Prefer not to say)
-- ============================================================
--
-- Lokesh, 8 Oct 2026: women feel unsafe when men can see them. In
-- Connect each traveller chooses who sees them, and it stays chosen:
--
--   all  - everyone can see you, and you see everyone who allows it.
--   own  - only your own group sees you, and you see only them:
--          Women (verified_gender 'woman'), Men ('man'), or people who
--          preferred not to say (none). Only with the Verified tick -
--          the group is the one staff confirmed.
--
-- Someone in "own" is never listed to anyone outside their group, so
-- nobody outside it sees them in Connect, or whether they're online.
-- Searching their exact name or Batasari ID still finds them ("Let
-- others find me" in Privacy & Security turns that off too).
--
-- Run once in the Supabase SQL Editor, after v8b. Safe to run again.
-- ============================================================

alter table public.profiles
  add column if not exists connect_mode text not null default 'all';

alter table public.profiles drop constraint if exists profiles_connect_mode_check;
alter table public.profiles add constraint profiles_connect_mode_check
  check (connect_mode in ('all', 'own'));

-- "all" or "own". Own needs the Verified tick (that's what sets the group).
create or replace function public.set_connect_mode(p_mode text)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'insufficient_privilege';
  end if;

  if p_mode not in ('all', 'own') then
    raise exception 'Choose All, or your own group.' using errcode = 'check_violation';
  end if;

  if p_mode = 'own'
     and not coalesce((select is_verified from public.profiles where id = me), false) then
    raise exception 'Get the Verified tick to choose who sees you.'
      using errcode = 'insufficient_privilege', hint = 'verification_required';
  end if;

  update public.profiles set connect_mode = p_mode where id = me;

  return p_mode;
end;
$$;

revoke execute on function public.set_connect_mode(text) from public, anon;
grant execute on function public.set_connect_mode(text) to authenticated;

create or replace function public.connect_people(
  p_place text default null,
  p_gender text default null,
  p_online_only boolean default false,
  p_limit int default 60
)
returns table (
  id uuid,
  full_name text,
  profile_image_url text,
  home_city text,
  age int,
  verified_gender text,
  heading_to text,
  heading_from date,
  heading_until date,
  online boolean,
  connection text
)
language sql stable security definer set search_path = ''
as $$
  with me as (
    select p.id,
           coalesce(p.is_verified, false) as verified,
           p.verified_gender,
           coalesce(p.verified_gender, 'unspecified') as grp,
           p.connect_mode
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  wanted as (
    -- "Goa, India" looks for Goa; % and _ are letters here, not wildcards.
    select nullif(
             replace(replace(replace(lower(btrim(split_part(coalesce(p_place, ''), ',', 1))),
               '\', '\\'), '%', '\%'), '_', '\_'),
             '') as place
  ),
  people as (
    select p.*,
           case when p.heading_to is not null
                 and coalesce(p.heading_until, p.heading_from, current_date) >= current_date
                then p.heading_to end as going,
           (p.last_seen_at > now() - interval '5 minutes') as is_online,
           coalesce(p.verified_gender, 'unspecified') as grp
    from public.profiles p, me
    where p.id <> me.id
      and coalesce(p.is_verified, false)
      and p.searchable
      and not public.is_blocked_between(me.id, p.id)
      and not public.is_suspended(p.id)
      -- Their choice: in "own", only their group sees them.
      and (p.connect_mode = 'all'
           or (me.verified and coalesce(p.verified_gender, 'unspecified') = me.grp))
      -- Your choice: in "own", you see only your group.
      and (me.connect_mode = 'all'
           or coalesce(p.verified_gender, 'unspecified') = me.grp)
  )
  select pe.id,
         nullif(btrim(pe.full_name), ''),
         pe.profile_image_url,
         nullif(btrim(pe.home_city), ''),
         extract(year from age(pe.date_of_birth))::int,
         -- Not sent: the app only filters by it.
         null::text,
         pe.going,
         case when pe.going is not null then pe.heading_from end,
         case when pe.going is not null then pe.heading_until end,
         me.verified and coalesce(pe.is_online, false),
         coalesce((
           select case
                    when c.status = 'accepted' then 'connected'
                    when c.requester = me.id then 'sent'
                    else 'received'
                  end
           from public.connections c
           where least(c.requester, c.addressee) = least(me.id, pe.id)
             and greatest(c.requester, c.addressee) = greatest(me.id, pe.id)
         ), 'none')
  from people pe, me, wanted w
  where (p_gender is null
         or (p_gender in ('woman', 'man') and pe.verified_gender = p_gender)
         or (p_gender = 'unspecified' and pe.verified_gender is null))
    and (w.place is null or lower(pe.going) like '%' || w.place || '%')
    and (not coalesce(p_online_only, false) or (me.verified and coalesce(pe.is_online, false)))
    -- Without a place: people going somewhere, or online now.
    and (w.place is not null or pe.going is not null or (me.verified and coalesce(pe.is_online, false)))
  order by (me.verified and coalesce(pe.is_online, false)) desc,
           (pe.going is not null) desc,
           pe.heading_from asc nulls last,
           pe.last_seen_at desc nulls last
  limit least(greatest(coalesce(p_limit, 60), 1), 100);
$$;
