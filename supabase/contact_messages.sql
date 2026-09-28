-- Applied as migration contact_messages.
--
-- Messages from the website's contact form. Visitors have no account,
-- so these can't be support tickets (which belong to a user). Written
-- only by the backend (service role); staff can read and mark handled.
create table public.contact_messages (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  email text not null check (char_length(email) between 3 and 200),
  topic text not null default 'general'
    check (topic in ('general', 'premium', 'payment', 'account', 'safety', 'partnership')),
  message text not null check (char_length(message) between 10 and 2000),
  handled boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.contact_messages enable row level security;

create policy contact_messages_staff_read on public.contact_messages
  for select to authenticated using (public.is_staff());

create policy contact_messages_staff_update on public.contact_messages
  for update to authenticated using (public.is_staff());

grant select, insert, update on table public.contact_messages to service_role;
grant select, update on table public.contact_messages to authenticated;
