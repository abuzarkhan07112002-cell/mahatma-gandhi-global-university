-- MGGU LIVE SECURITY FOLLOW-UP
-- Applied directly to the verified MGGU Supabase project on 18 Dec 2026.
-- This script records the narrowly scoped change for source-control traceability.
-- It is safe to re-run; it only removes direct EXECUTE grants from trigger/event
-- functions that are invoked by database triggers, not by browser RPC calls.

REVOKE EXECUTE ON FUNCTION public.mggu_handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.mggu_log_registration_renewal() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.mggu_protect_student_profile_fields() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.mggu_is_college() FROM PUBLIC, anon;

-- Verification: all five rows should report false for anon_exec/auth_exec.
SELECT p.proname,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_exec
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'mggu_handle_new_user',
    'mggu_log_registration_renewal',
    'mggu_protect_student_profile_fields',
    'rls_auto_enable',
    'mggu_is_college'
  )
ORDER BY p.proname;
