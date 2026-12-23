-- Revoke direct client execution on the course-code trigger function.
-- The function remains attached to the courses trigger and runs as part of row writes.
REVOKE ALL ON FUNCTION public.mggv_generate_course_code() FROM PUBLIC, anon, authenticated;
