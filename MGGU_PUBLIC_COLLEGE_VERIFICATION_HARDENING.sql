-- Live security patch: public verification must expose approved active centres only.
-- Safe to reapply; does not alter college records or other portal permissions.

CREATE OR REPLACE FUNCTION public.mggu_verify_college(p_reference text)
RETURNS TABLE(reference_no text, institution_name text, status text, district_state text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT c.college_code, c.institution_name, c.status, c.district_state
  FROM public.colleges c
  WHERE upper(c.college_code) = upper(trim(p_reference))
    AND c.status = 'active'
  LIMIT 1;
$function$;

REVOKE EXECUTE ON FUNCTION public.mggu_verify_college(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mggu_verify_college(text) TO anon, authenticated;

-- Verify execution grants:
SELECT has_function_privilege('anon', 'public.mggu_verify_college(text)', 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', 'public.mggu_verify_college(text)', 'EXECUTE') AS authenticated_exec;
