-- MGGU LIVE DATABASE PRIVILEGE HARDENING
-- Prepared from the live schema audit CSV received on 15 Dec 2026.
-- This is a narrowly scoped privilege correction; it does NOT modify rows,
-- table definitions, RLS policies, Auth users, or Storage objects.
--
-- IMPORTANT:
-- 1. Take a current Supabase backup before applying any production SQL.
-- 2. Review the exact project and this script before execution.
-- 3. This revokes only TRUNCATE, REFERENCES, and TRIGGER table privileges
--    from anon/authenticated across existing public-schema tables.
-- 4. Ordinary SELECT/INSERT/UPDATE/DELETE grants are unchanged; RLS policies
--    continue to control row access.
--
-- Why: the live audit showed TRUNCATE/REFERENCES/TRIGGER granted to anon and
-- authenticated on 14 public tables. TRUNCATE bypasses row-level security.
-- The grants are unnecessary for the MGGU browser workflows reviewed.
--
-- Run as the Supabase SQL Editor database owner.

begin;

revoke truncate, references, trigger
on all tables in schema public
from anon, authenticated;

commit;

-- Verification: expected zero rows.
select
  table_schema,
  table_name,
  grantee,
  privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('anon', 'authenticated')
  and privilege_type in ('TRUNCATE', 'REFERENCES', 'TRIGGER')
order by grantee, table_name, privilege_type;
