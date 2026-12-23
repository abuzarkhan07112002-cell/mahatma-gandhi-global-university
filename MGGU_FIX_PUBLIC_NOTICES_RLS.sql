-- MGGV: avoid calling the admin-only helper in public notice SELECT policy.
-- Public visitors and students see only published notices addressed to the public.
-- Admins retain all-record access through the separate mggu_notices_admin_all policy.
drop policy if exists mggu_notices_public_read on public.notices;
create policy mggu_notices_public_read
on public.notices for select to anon, authenticated
using (is_published = true and audience = 'public');
