-- Remove the duplicate unique index; the table's unique constraint already
-- provides the same index on student_profile_id.
DROP INDEX IF EXISTS public.student_academic_profile_uidx;
