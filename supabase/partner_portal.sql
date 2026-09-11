-- ============================================================
-- PARTNER PORTAL
-- ============================================================
--
-- Hotels, transport operators and activity providers who list
-- inventory on Batasari. Modelled on the staff console rather than on
-- the traveller app, because the threat is the same one: a portal
-- whose URL is public, holding data that is not.
--
-- The rule the whole file is built around:
--
--   Registering and having access are two different events.
--
-- Anyone may apply. Applying creates an account that can see exactly
-- one thing - its own application. Inventory, bookings and pricing
-- exist only after a human at Batasari approves the business. That is
-- what stops "everyone" getting in: not a locked door, but an empty
-- room behind it until someone lets them through.
--
-- Every check here is duplicated in partner/index.html. The page is
-- the prompt; this file is the lock.

-- ============================================================
-- TABLES
-- ============================================================

create table if not exists public.partners (
  id uuid primary key default gen_random_uuid(),

  legal_name   text not null,
  display_name text,

  entity_type text not null check (entity_type in (
    'proprietorship', 'partnership', 'llp',
    'private_limited', 'public_limited', 'other'
  )),

  category text not null check (category in (
    'hotel', 'transport', 'activity', 'rental', 'other'
  )),

  -- Statutory identifiers. Not null-checked at the database level:
  -- a proprietorship below the GST threshold genuinely has no GSTIN,
  -- and refusing the application outright would be wrong. Staff decide
  -- during review whether what is present is enough.
  gstin text,
  pan   text,

  address_line text,
  city         text,
  state        text,
  pincode      text,

  contact_email text not null,
  contact_phone text,

  status text not null default 'pending' check (status in (
    'pending', 'under_review', 'approved', 'rejected', 'suspended'
  )),

  -- Shown to the partner. A rejection with no reason produces a
  -- support ticket every single time.
  status_note text,

  approved_by uuid references auth.users (id),
  approved_at timestamptz,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One row per person who can sign in for a partner.
--
-- unique(user_id) - a person belongs to at most one partner. Without
-- it, my_partner_id() below would have to pick one arbitrarily, and
-- every policy built on it would leak across businesses.
create table if not exists public.partner_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  partner_id uuid not null references public.partners (id) on delete cascade,

  role text not null default 'staff' check (role in ('owner', 'manager', 'staff')),

  invited_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);

create index if not exists partner_users_partner_id_idx
  on public.partner_users (partner_id);

-- Verification documents: trade licence, GST certificate, permits,
-- insurance. The file itself lives in Storage; this row is the record
-- of what was supplied and who checked it.
create table if not exists public.partner_documents (
  id uuid primary key default gen_random_uuid(),

  partner_id uuid not null references public.partners (id) on delete cascade,

  doc_type text not null check (doc_type in (
    'pan', 'gst_certificate', 'address_proof', 'trade_licence',
    'fire_noc', 'fssai', 'tourism_registration',
    'vehicle_permit', 'vehicle_insurance', 'driver_licence',
    'liability_insurance', 'safety_certificate', 'other'
  )),

  storage_path text not null,

  status text not null default 'pending'
    check (status in ('pending', 'verified', 'rejected')),

  note        text,
  verified_by uuid references auth.users (id),
  verified_at timestamptz,

  created_at timestamptz not null default now()
);

create index if not exists partner_documents_partner_id_idx
  on public.partner_documents (partner_id);

-- Invitations by email.
--
-- Nobody self-joins an existing partner. If they could, anyone who
-- knew a hotel's name could attach themselves to its bookings. The
-- owner names an email; only that address can accept.
create table if not exists public.partner_invites (
  id uuid primary key default gen_random_uuid(),

  partner_id uuid not null references public.partners (id) on delete cascade,

  email text not null,
  role  text not null default 'staff' check (role in ('manager', 'staff')),

  invited_by  uuid not null references auth.users (id),
  accepted_by uuid references auth.users (id),
  accepted_at timestamptz,

  created_at timestamptz not null default now()
);

create unique index if not exists partner_invites_open_email_idx
  on public.partner_invites (partner_id, lower(email))
  where accepted_at is null;

-- Deliberately absent: bank / payout accounts.
--
-- There is no payout flow yet, and a table of bank details with
-- nothing reading it is pure liability - the most attractive thing in
-- the database to steal and the least useful thing in it to have.
-- It arrives with payouts, together with re-authentication and staff
-- review on every change, because account-takeover in a payouts
-- system means stolen money.

-- ============================================================
-- HELPERS
-- ============================================================

-- The caller's partner, or null. SECURITY DEFINER so it can read
-- partner_users from inside policies written against other tables
-- without those policies recursing into partner_users' own policy.
create or replace function public.my_partner_id()
returns uuid
language sql
stable
security definer
set search_path to ''
as $$
  select partner_id
  from public.partner_users
  where user_id = (select auth.uid());
$$;

-- Approved, and past the second factor.
--
-- The MFA clause is copied verbatim from is_staff(): a partner with no
-- authenticator enrolled may still sign in, so they can enrol; once
-- one is enrolled, the session must have cleared it. Partners change
-- prices and, later, bank details - that deserves the same bar staff
-- are held to.
create or replace function public.is_approved_partner()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
    select 1
    from public.partner_users pu
    join public.partners p on p.id = pu.partner_id
    where pu.user_id = (select auth.uid())
      and p.status = 'approved'
      and (
        not exists (
          select 1
          from auth.mfa_factors f
          where f.user_id = pu.user_id
            and f.status = 'verified'
        )
        or coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
      )
  );
$$;

create or replace function public.my_partner_role()
returns text
language sql
stable
security definer
set search_path to ''
as $$
  select role
  from public.partner_users
  where user_id = (select auth.uid());
$$;

-- ============================================================
-- RLS
-- ============================================================

alter table public.partners          enable row level security;
alter table public.partner_users     enable row level security;
alter table public.partner_documents enable row level security;
alter table public.partner_invites   enable row level security;

-- --- partners -------------------------------------------------

-- A partner sees its own row at every status, because the application
-- screen has to be able to say "rejected, and here is why". Staff see
-- all of them.
drop policy if exists partners_select on public.partners;
create policy partners_select on public.partners
  for select to authenticated
  using (id = public.my_partner_id() or public.is_staff());

-- No direct insert. Applications go through partner_apply() below, so
-- that status cannot be chosen by the client.
drop policy if exists partners_update_own on public.partners;
create policy partners_update_own on public.partners
  for update to authenticated
  using (id = public.my_partner_id() and public.my_partner_role() = 'owner')
  with check (id = public.my_partner_id());

drop policy if exists partners_staff_all on public.partners;
create policy partners_staff_all on public.partners
  for all to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- Status is staff-only, enforced here rather than trusted to the
-- update policy: without this a partner could approve itself with a
-- single PATCH, since partners_update_own necessarily allows it to
-- edit its own row.
create or replace function public.partners_guard_status()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if new.status is distinct from old.status
     or new.approved_by is distinct from old.approved_by
     or new.approved_at is distinct from old.approved_at
  then
    if not public.is_staff() then
      raise exception 'status is set by Batasari staff, not by the partner';
    end if;
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists partners_guard_status_trg on public.partners;
create trigger partners_guard_status_trg
  before update on public.partners
  for each row execute function public.partners_guard_status();

-- --- partner_users --------------------------------------------

drop policy if exists partner_users_select on public.partner_users;
create policy partner_users_select on public.partner_users
  for select to authenticated
  using (partner_id = public.my_partner_id() or public.is_staff());

drop policy if exists partner_users_staff_all on public.partner_users;
create policy partner_users_staff_all on public.partner_users
  for all to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- Owners may remove a colleague; nobody may add one directly (that is
-- what an invite is for), and nobody may remove themselves and orphan
-- the business.
drop policy if exists partner_users_owner_delete on public.partner_users;
create policy partner_users_owner_delete on public.partner_users
  for delete to authenticated
  using (
    partner_id = public.my_partner_id()
    and public.my_partner_role() = 'owner'
    and user_id <> (select auth.uid())
  );

-- --- partner_documents ----------------------------------------

drop policy if exists partner_documents_select on public.partner_documents;
create policy partner_documents_select on public.partner_documents
  for select to authenticated
  using (partner_id = public.my_partner_id() or public.is_staff());

drop policy if exists partner_documents_insert on public.partner_documents;
create policy partner_documents_insert on public.partner_documents
  for insert to authenticated
  with check (
    partner_id = public.my_partner_id()
    and status = 'pending'
    and verified_by is null
  );

drop policy if exists partner_documents_staff_all on public.partner_documents;
create policy partner_documents_staff_all on public.partner_documents
  for all to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- --- partner_invites ------------------------------------------

-- Readable by the partner's own team, by staff, and by the invitee -
-- who is not in partner_users yet, so the email match is the only
-- thing that can identify them.
drop policy if exists partner_invites_select on public.partner_invites;
create policy partner_invites_select on public.partner_invites
  for select to authenticated
  using (
    partner_id = public.my_partner_id()
    or public.is_staff()
    or lower(email) = lower((select auth.jwt() ->> 'email'))
  );

drop policy if exists partner_invites_owner_write on public.partner_invites;
create policy partner_invites_owner_write on public.partner_invites
  for insert to authenticated
  with check (
    partner_id = public.my_partner_id()
    and public.my_partner_role() in ('owner', 'manager')
    and invited_by = (select auth.uid())
  );

drop policy if exists partner_invites_owner_delete on public.partner_invites;
create policy partner_invites_owner_delete on public.partner_invites
  for delete to authenticated
  using (
    partner_id = public.my_partner_id()
    and public.my_partner_role() in ('owner', 'manager')
    and accepted_at is null
  );

drop policy if exists partner_invites_staff_all on public.partner_invites;
create policy partner_invites_staff_all on public.partner_invites
  for all to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- ============================================================
-- RPCs
-- ============================================================

-- Apply to become a partner.
--
-- The only way a partners row is created. status is hardcoded to
-- 'pending' here rather than taken from the caller, which is the
-- entire reason this is a function and not an insert policy.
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
  p_pincode       text default null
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
    contact_email, contact_phone, status
  )
  values (
    p_legal_name, p_display_name, p_entity_type, p_category,
    p_gstin, p_pan, p_address_line, p_city, p_state, p_pincode,
    p_contact_email, p_contact_phone, 'pending'
  )
  returning id into v_partner_id;

  -- Whoever applies runs the business until they say otherwise.
  insert into public.partner_users (user_id, partner_id, role)
  values ((select auth.uid()), v_partner_id, 'owner');

  return v_partner_id;
end;
$$;

-- Accept an invitation.
--
-- Matches on the signed-in user's verified email, never on an id the
-- caller supplies - otherwise accepting someone else's invite would be
-- a matter of guessing a uuid.
create or replace function public.partner_accept_invite()
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_invite public.partner_invites%rowtype;
begin
  if public.my_partner_id() is not null then
    raise exception 'this account already belongs to a partner';
  end if;

  select * into v_invite
  from public.partner_invites
  where lower(email) = lower((select auth.jwt() ->> 'email'))
    and accepted_at is null
  order by created_at
  limit 1;

  if v_invite.id is null then
    raise exception 'no open invitation for this email';
  end if;

  insert into public.partner_users (user_id, partner_id, role, invited_by)
  values (
    (select auth.uid()), v_invite.partner_id,
    v_invite.role, v_invite.invited_by
  );

  update public.partner_invites
  set accepted_by = (select auth.uid()),
      accepted_at = now()
  where id = v_invite.id;

  return v_invite.partner_id;
end;
$$;

-- Staff decision. The only path that moves a partner between statuses.
create or replace function public.partner_set_status(
  p_partner_id uuid,
  p_status     text,
  p_note       text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $$
begin
  if not public.is_staff() then
    raise exception 'staff only';
  end if;

  if p_status not in ('pending', 'under_review', 'approved', 'rejected', 'suspended') then
    raise exception 'unknown status: %', p_status;
  end if;

  update public.partners
  set status      = p_status,
      status_note = p_note,
      approved_by = case when p_status = 'approved' then (select auth.uid()) else approved_by end,
      approved_at = case when p_status = 'approved' then now() else approved_at end,
      updated_at  = now()
  where id = p_partner_id;
end;
$$;

-- What the portal shows before it shows anything else. Returns one row
-- for the caller's own partner, or no rows for someone who has not
-- applied - which is how the page knows to render the form.
create or replace function public.my_partner()
returns table (
  id           uuid,
  legal_name   text,
  display_name text,
  category     text,
  status       text,
  status_note  text,
  my_role      text,
  created_at   timestamptz
)
language sql
stable
security definer
set search_path to ''
as $$
  select p.id, p.legal_name, p.display_name, p.category,
         p.status, p.status_note, pu.role, p.created_at
  from public.partners p
  join public.partner_users pu on pu.partner_id = p.id
  where pu.user_id = (select auth.uid());
$$;

grant execute on function public.partner_apply(
  text, text, text, text, text, text, text, text, text, text, text, text
) to authenticated;
grant execute on function public.partner_accept_invite() to authenticated;
grant execute on function public.partner_set_status(uuid, text, text) to authenticated;
grant execute on function public.my_partner() to authenticated;
grant execute on function public.my_partner_id() to authenticated;
grant execute on function public.my_partner_role() to authenticated;
grant execute on function public.is_approved_partner() to authenticated;
