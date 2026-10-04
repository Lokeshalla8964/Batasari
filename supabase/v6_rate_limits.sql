-- ============================================================
-- SHARED RATE LIMITS (release 6, security audit P2)
-- ============================================================
--
-- The backend runs as several copies on Vercel, and each kept its own
-- count, so a script spreading requests got several times the limit.
-- The routes that cost money (the AI support chat, Google place photos)
-- and the ones open to abuse (contact form, traveller search) now also
-- count here, once for all copies.
--
-- Only the backend (service role) can call rate_limit_hit(); travellers
-- cannot read or reset the counts. The backend clears windows older than
-- a day now and then.

create table if not exists public.rate_limit_hits (
  bucket text not null,
  window_start timestamptz not null,
  hits integer not null default 0,
  primary key (bucket, window_start)
);

alter table public.rate_limit_hits enable row level security;
revoke all on public.rate_limit_hits from anon, authenticated;

-- Counts one hit on p_bucket in the current window of p_window_seconds
-- and says whether it is within p_limit.
create or replace function public.rate_limit_hit(
  p_bucket text,
  p_limit integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
security definer
set search_path to ''
as $function$
declare
  win timestamptz := to_timestamp(
    floor(extract(epoch from now()) / greatest(p_window_seconds, 1)) * greatest(p_window_seconds, 1)
  );
  n integer;
begin
  insert into public.rate_limit_hits as r (bucket, window_start, hits)
  values (left(p_bucket, 200), win, 1)
  on conflict (bucket, window_start) do update set hits = r.hits + 1
  returning hits into n;

  return n <= p_limit;
end;
$function$;

revoke execute on function public.rate_limit_hit(text, integer, integer) from public, anon, authenticated;
grant execute on function public.rate_limit_hit(text, integer, integer) to service_role;
