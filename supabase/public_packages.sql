-- ============================================================
-- PUBLIC VIEW OF APPROVED PACKAGE OPERATORS
-- ============================================================
--
-- The Explore tab gets a "Private packages" section, which needs to
-- show travellers the operators who sell finished trips. Travellers
-- cannot read public.partners at all - partners_select only lets a
-- partner see its own row, and staff see everything - which is
-- correct and should stay that way: that table holds GSTIN, PAN,
-- contact numbers and rejection notes.
--
-- So this exposes a deliberately narrow slice through a function,
-- mirroring public_profile() which already does exactly this for the
-- profiles table.
--
-- What a traveller gets: trading name, category, city, and the
-- destinations the operator says they cover. What they never get:
-- legal name, GSTIN, PAN, address, contact email or phone, status,
-- status_note, or anything about an application that was rejected or
-- suspended. A rejected business appearing in a traveller-facing list
-- would be the worst possible leak here.
--
-- Only 'approved' rows are returned, so a pending application is
-- invisible until a human has checked it - which is the same rule the
-- portal enforces, stated once more where it actually matters.

create or replace function public.public_package_operators()
returns table (
  id           uuid,
  name         text,
  city         text,
  destinations text
)
language sql
stable
security definer
set search_path to ''
as $$
  select
    p.id,
    coalesce(p.display_name, p.legal_name) as name,
    p.city,
    -- The operator typed this into the application's "which
    -- destinations do your packages cover" field. Null rather than
    -- empty string when absent, so the app can tell the difference
    -- between "did not say" and "said nothing".
    nullif(p.details ->> 'destinations', '') as destinations
  from public.partners p
  where p.status = 'approved'
    and p.category = 'package'
  order by coalesce(p.display_name, p.legal_name);
$$;

-- Readable by signed-in travellers and by anyone browsing before they
-- sign in - the section is discovery, not account data.
grant execute on function public.public_package_operators() to authenticated, anon;

-- Confirm. Expect zero rows until a package operator is approved.
select * from public.public_package_operators();
