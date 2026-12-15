-- MGGU registration module permission fix
-- Safe to run more than once. Does not expose registration records to anon/public users.
begin;

grant select, insert, update, delete
on table public.registration_records
to authenticated;

grant select
on table public.registration_renewal_history
to authenticated;

grant select, insert, update
on table public.registration_certificate_requests
to authenticated;

-- The public request form submits without requiring a student login.
grant insert
on table public.registration_certificate_requests
to anon;

-- Reassert the admin-only row policies. Table grants alone do not bypass RLS.
drop policy if exists mggu_registration_admin_all on public.registration_records;
create policy mggu_registration_admin_all
on public.registration_records
for all
to authenticated
using (public.mggu_is_admin())
with check (public.mggu_is_admin());

drop policy if exists mggu_registration_history_admin_read on public.registration_renewal_history;
create policy mggu_registration_history_admin_read
on public.registration_renewal_history
for select
to authenticated
using (public.mggu_is_admin());

drop policy if exists mggu_registration_requests_admin_read on public.registration_certificate_requests;
create policy mggu_registration_requests_admin_read
on public.registration_certificate_requests
for select
to authenticated
using (public.mggu_is_admin());

drop policy if exists mggu_registration_requests_admin_update on public.registration_certificate_requests;
create policy mggu_registration_requests_admin_update
on public.registration_certificate_requests
for update
to authenticated
using (public.mggu_is_admin())
with check (public.mggu_is_admin());

commit;
