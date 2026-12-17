-- Prevent public applicants from forging admin decisions or attaching another user's login.
-- Active college submissions remain governed by the separate centre_insert policy.
DROP POLICY IF EXISTS mggu_admissions_public_insert ON public.admission_applications;
CREATE POLICY mggu_admissions_public_insert
ON public.admission_applications
FOR INSERT
TO anon, authenticated
WITH CHECK (
  status = 'submitted'
  AND reviewed_at IS NULL
  AND reviewed_by IS NULL
  AND (applicant_user_id IS NULL OR applicant_user_id = auth.uid())
  AND college_id IS NULL
);
