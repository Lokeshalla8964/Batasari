-- Sign-in codes on the staff and partner portals: at most 3 emails a day
-- for each address on each portal, counted per browser. The app is not
-- limited.
--
-- The portals call portal_code_request() before asking Supabase to send a
-- code. It counts today's sends (India time) and records this one, or says
-- no once 3 have gone out. Supabase's own /otp endpoint is shared with the
-- app and stays open; this limits what the portals will send.
--
-- Per browser (security check, 19 Dec 2026): counting per address alone let
-- anyone who knew a staff or partner email use up its 3 codes and lock that
-- person out until the next day. Each portal browser now keeps a random id
-- (p_device) and the 3 are counted for that browser, so someone else's
-- requests only ever use up their own. Pages opened before this change send
-- no id; those share one count per address, as before.
--
-- Safe to run again: every step checks what is already there.

create table if not exists public.portal_code_sends (
  id         bigserial primary key,
  email      text        not null,
  portal     text        not null check (portal in ('staff', 'partners')),
  sent_on    date        not null,
  created_at timestamptz not null default now()
);

alter table public.portal_code_sends add column if not exists device text;

create index if not exists portal_code_sends_lookup
  on public.portal_code_sends (email, portal, sent_on);

-- Only the function below reads or writes it.
alter table public.portal_code_sends enable row level security;
revoke all on public.portal_code_sends from anon, authenticated;

-- The first version took no browser id and counted per address only.
drop function if exists public.portal_code_request(text, text);

create or replace function public.portal_code_request(
  p_email text, p_portal text, p_device text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email  text := lower(btrim(p_email));
  v_device text := nullif(btrim(coalesce(p_device, '')), '');
  v_today  date := (now() at time zone 'Asia/Kolkata')::date;
  v_limit  int  := 3;
  v_used   int;
begin
  if p_portal is null or p_portal not in ('staff', 'partners') then
    raise exception 'unknown portal';
  end if;

  if v_email is null or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'invalid email';
  end if;

  -- A browser id is 16-64 letters, digits and dashes (the portals send a
  -- random UUID). Anything else counts as no id.
  if v_device is not null and v_device !~ '^[A-Za-z0-9-]{16,64}$' then
    v_device := null;
  end if;

  -- Two clicks at once must not both see "2 used" and both send.
  perform pg_advisory_xact_lock(
    hashtext(v_email || '|' || p_portal || '|' || coalesce(v_device, '')));

  select count(*) into v_used
    from public.portal_code_sends
   where email = v_email and portal = p_portal and sent_on = v_today
     and device is not distinct from v_device;

  if v_used >= v_limit then
    return jsonb_build_object('allowed', false, 'left', 0);
  end if;

  insert into public.portal_code_sends (email, portal, sent_on, device)
  values (v_email, p_portal, v_today, v_device);

  -- Old days are never read again.
  delete from public.portal_code_sends where sent_on < v_today - 7;

  return jsonb_build_object('allowed', true, 'left', v_limit - v_used - 1);
end;
$$;

revoke all on function public.portal_code_request(text, text, text) from public;
grant execute on function public.portal_code_request(text, text, text) to anon, authenticated;

-- Let the API see the changed function straight away.
notify pgrst, 'reload schema';
