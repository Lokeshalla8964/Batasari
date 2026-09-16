-- ============================================================
-- PER-CATEGORY APPLICATION DETAILS
-- ============================================================
--
-- Run this whether or not partner_categories.sql was run - the
-- category widening is repeated here and is safe to re-apply, so this
-- one file brings the database fully up to date.
--
-- Why a details column
-- --------------------
-- Every applicant filled the same form: legal name, entity type,
-- GSTIN, address. True of any business, and useless for deciding
-- whether to approve this one. A bus operator's application should say
-- how many buses and on what permits; a hotel's should say how many
-- rooms and what kind of property. Without that, "verify the business"
-- means a phone call every single time.
--
-- One jsonb column rather than columns per category. Four categories
-- with three or four fields each would be fifteen mostly-null columns
-- on one table, and every new partner type would be another migration.
-- Nothing joins or filters on these - staff read them during review -
-- so the shape can live in the portal, next to the form that collects
-- it.
--
-- The database does not validate the shape on purpose. A check
-- constraint here would have to know every category's fields, which
-- means this file changes every time the form does, and a mismatch
-- rejects an application with a Postgres error the applicant cannot
-- act on. Required-ness is enforced in the portal, where it can say
-- which field is missing.

-- --- category list (repeat of partner_categories.sql, idempotent) ---

alter table public.partners
  drop constraint if exists partners_category_check;

alter table public.partners
  add constraint partners_category_check
  check (category in (
    'hotel', 'transport', 'package', 'activity', 'rental', 'other'
  ));

-- --- the column ---

alter table public.partners
  add column if not exists details jsonb not null default '{}'::jsonb;

-- --- partner_apply, now carrying details ---
--
-- Dropped and recreated rather than "create or replace": adding a
-- parameter changes the signature, and Postgres would keep the old
-- twelve-argument version alongside the new one. Two overloads
-- differing only by a defaulted trailing argument make every call
-- ambiguous, and the error arrives at runtime for the applicant, not
-- here.

drop function if exists public.partner_apply(
  text, text, text, text, text, text, text, text, text, text, text, text);

create or replace function public.partner_apply(
  p_legal_name    text,
  p_entity_type   text,
  p_category      text,
  p_contact_email text,
  p_contact_phone text default null,
  p_display_name  text default null,
  p_gstin         text default null,
  p_pan           text default null,
  p_address_line  text default null,
  p_city          text default null,
  p_state         text default null,
  p_pincode       text default null,
  p_details       jsonb default '{}'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_partner_id uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'sign in first';
  end if;

  if public.my_partner_id() is not null then
    raise exception 'this account already belongs to a partner';
  end if;

  insert into public.partners (
    legal_name, display_name, entity_type, category,
    gstin, pan, address_line, city, state, pincode,
    contact_email, contact_phone, status, details
  )
  values (
    p_legal_name, p_display_name, p_entity_type, p_category,
    p_gstin, p_pan, p_address_line, p_city, p_state, p_pincode,
    p_contact_email, p_contact_phone, 'pending',
    coalesce(p_details, '{}'::jsonb)
  )
  returning id into v_partner_id;

  -- Whoever applies runs the business until they say otherwise.
  insert into public.partner_users (user_id, partner_id, role)
  values ((select auth.uid()), v_partner_id, 'owner');

  return v_partner_id;
end;
$$;

grant execute on function public.partner_apply(
  text, text, text, text, text, text, text, text, text, text, text, text, jsonb
) to authenticated;

-- --- my_partner, now returning details so the portal can show them ---
--
-- Dropped first for the same reason as partner_apply above, but a
-- different rule: "create or replace" cannot change a function's
-- return type at all, and adding a column to the returns table
-- redefines the row type those OUT parameters describe. Postgres
-- rejects it outright rather than creating an overload.

drop function if exists public.my_partner();

create or replace function public.my_partner()
returns table (
  id           uuid,
  legal_name   text,
  display_name text,
  category     text,
  status       text,
  status_note  text,
  my_role      text,
  details      jsonb,
  created_at   timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select p.id, p.legal_name, p.display_name, p.category,
         p.status, p.status_note, pu.role, p.details, p.created_at
  from public.partners p
  join public.partner_users pu on pu.partner_id = p.id
  where pu.user_id = (select auth.uid());
$$;

grant execute on function public.my_partner() to authenticated;

-- Confirm. Expect the details column and the 13-argument partner_apply.
select
  (select count(*) from information_schema.columns
     where table_schema = 'public' and table_name = 'partners'
       and column_name = 'details') as details_column,
  (select count(*) from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'partner_apply') as partner_apply_versions;
