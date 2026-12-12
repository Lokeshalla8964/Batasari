-- Every partner uploads its documents before it can submit. The list
-- depends on the kind of partner (the partner portal's docsFor):
--
--   Every business: Aadhaar, PAN, GST certificate, bank proof, address proof.
--   Packages:       tour operator registration, guest insurance, tie-ups,
--                   and vehicle papers if they use their own vehicles.
--   Buses:          vehicle RC, permit, insurance, driver licences.
--   Hotels:         trade licence, fire NOC, FSSAI, tourism registration.
--   Activities:     insurance, safety certificate, licences; for guided
--                   treks also route permission, emergency plan, trekker
--                   accident insurance, risk waiver, and for each guide
--                   Aadhaar, guide certificate, first-aid certificate.
--   A single guide: Aadhaar, PAN, guide and first-aid certificates, bank proof.
--
-- Files go to a private bucket, in a folder named after the uploader's
-- user id. Once the application exists, partner_add_documents() links
-- them to it as partner_documents rows (status 'pending'). The partner
-- team opens them from the staff portal through short signed links.

-- 1. The new kinds of document, and which guide a document belongs to.
alter table public.partner_documents
  drop constraint if exists partner_documents_doc_type_check;

alter table public.partner_documents
  add constraint partner_documents_doc_type_check check (doc_type in (
    'pan', 'gst_certificate', 'address_proof', 'trade_licence',
    'fire_noc', 'fssai', 'tourism_registration',
    'vehicle_permit', 'vehicle_insurance', 'driver_licence',
    'liability_insurance', 'safety_certificate', 'other',
    'aadhaar', 'guide_certificate', 'first_aid_certificate',
    'route_permission', 'emergency_plan', 'accident_insurance', 'risk_waiver',
    'bank_proof', 'operator_registration', 'tie_ups', 'vehicle_rc', 'activity_licence'
  ));

alter table public.partner_documents add column if not exists guide_name text;

-- 2. Private bucket: pictures or PDF, 5 MB each.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('partner-documents', 'partner-documents', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Uploads go into the uploader's own folder ...
drop policy if exists partner_docs_upload_own on storage.objects;
create policy partner_docs_upload_own on storage.objects
  for insert to authenticated
  with check (bucket_id = 'partner-documents'
              and (storage.foldername(name))[1] = ((select auth.uid()))::text);

drop policy if exists partner_docs_read_own on storage.objects;
create policy partner_docs_read_own on storage.objects
  for select to authenticated
  using (bucket_id = 'partner-documents'
         and (storage.foldername(name))[1] = ((select auth.uid()))::text);

-- ... can be swapped for another file while the form is still open, but
-- not once it is attached to an application the team is reviewing.
drop policy if exists partner_docs_delete_own on storage.objects;
create policy partner_docs_delete_own on storage.objects
  for delete to authenticated
  using (bucket_id = 'partner-documents'
         and (storage.foldername(name))[1] = ((select auth.uid()))::text
         and not exists (select 1 from public.partner_documents d
                         where d.storage_path = storage.objects.name));

-- ... and only the partner team can open everyone's.
drop policy if exists partner_docs_read_staff on storage.objects;
create policy partner_docs_read_staff on storage.objects
  for select to authenticated
  using (bucket_id = 'partner-documents' and public.staff_can('partners'));

-- 3. Link uploaded files to the caller's application.
create or replace function public.partner_add_documents(p_docs jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_partner uuid := public.my_partner_id();
  v_doc     jsonb;
  v_path    text;
  v_count   integer := 0;
begin
  if v_uid is null or v_partner is null then
    raise exception 'Apply first, then attach documents.';
  end if;

  if jsonb_typeof(p_docs) is distinct from 'array' or jsonb_array_length(p_docs) > 100 then
    raise exception 'A list of up to 100 documents is expected.';
  end if;

  for v_doc in select value from jsonb_array_elements(p_docs) loop
    v_path := v_doc->>'storage_path';

    -- Only files this person uploaded, and that really are there.
    if v_path is null or split_part(v_path, '/', 1) <> v_uid::text then
      raise exception 'That file was not uploaded by you.';
    end if;

    if not exists (select 1 from storage.objects o
                   where o.bucket_id = 'partner-documents' and o.name = v_path) then
      raise exception 'A file is missing - upload it again.';
    end if;

    if exists (select 1 from public.partner_documents d where d.storage_path = v_path) then
      continue;
    end if;

    insert into public.partner_documents (partner_id, doc_type, storage_path, guide_name, status)
    values (v_partner, v_doc->>'doc_type', v_path,
            nullif(left(btrim(coalesce(v_doc->>'guide_name', '')), 100), ''), 'pending');

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke all on function public.partner_add_documents(jsonb) from public;
grant execute on function public.partner_add_documents(jsonb) to authenticated;
