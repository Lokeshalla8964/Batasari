-- Applied as migration service_role_grants_app_tables.
--
-- These tables were created without the usual Supabase grants, so the
-- backend's service role got "permission denied": ticket auto-replies,
-- bug reports and profile writes from the server all failed silently.
grant select, insert, update, delete on table
  public.profiles, public.support_tickets, public.ticket_messages,
  public.user_roles, public.bug_reports, public.companion_trips,
  public.companion_trip_requests, public.travel_posts, public.staff_allowlist,
  public.partners, public.partner_users, public.partner_invites,
  public.partner_documents
to service_role;
