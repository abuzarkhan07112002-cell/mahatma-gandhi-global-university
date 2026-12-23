-- MGGV: keep the public course catalogue readable without requiring admin RPC execution.
-- Admins retain full access through the separate mggu_courses_admin_all policy.
-- Public and student roles can read only published courses.
drop policy if exists mggu_courses_public_read on public.courses;
create policy mggu_courses_public_read
on public.courses for select to anon, authenticated
using (is_published = true);
