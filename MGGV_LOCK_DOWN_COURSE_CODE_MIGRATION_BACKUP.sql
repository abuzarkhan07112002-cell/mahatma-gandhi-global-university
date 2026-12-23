-- This migration backup table is not part of the application API.
-- Remove non-owner table privileges; RLS alone does not protect TRUNCATE or TRIGGER privileges.
revoke all on table public.course_code_migration_backup from anon, authenticated, service_role;
