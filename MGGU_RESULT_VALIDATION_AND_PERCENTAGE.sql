-- Enforce accurate subject totals and percentages before publishing results.
CREATE OR REPLACE FUNCTION public.mggu_validate_and_calculate_exam_result()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'pg_catalog','public'
AS $function$
DECLARE
  v_subject_count integer;
  v_subject_max numeric;
  v_subject_obtained numeric;
  v_has_failed boolean;
BEGIN
  IF NEW.maximum_marks > 0 THEN
    NEW.percentage := round((NEW.marks_obtained / NEW.maximum_marks) * 100, 2);
  ELSE
    NEW.percentage := NULL;
  END IF;
  IF NEW.result_status IN ('published','pass','fail') THEN
    IF NEW.maximum_marks <= 0 OR NEW.result_date IS NULL THEN
      RAISE EXCEPTION 'A published result requires positive maximum marks and a result date.';
    END IF;
    IF jsonb_typeof(NEW.subjects) <> 'array' OR jsonb_array_length(NEW.subjects)=0 THEN
      RAISE EXCEPTION 'A published result must contain subject-wise marks.';
    END IF;
    SELECT count(*),coalesce(sum((x->>'maximum')::numeric),0),
           coalesce(sum((x->>'obtained')::numeric),0),
           coalesce(bool_or((x->>'obtained')::numeric < (x->>'pass')::numeric),false)
    INTO v_subject_count,v_subject_max,v_subject_obtained,v_has_failed
    FROM jsonb_array_elements(NEW.subjects) x;
    IF v_subject_count=0 OR v_subject_max<>NEW.maximum_marks OR v_subject_obtained<>NEW.marks_obtained THEN
      RAISE EXCEPTION 'Subject totals must match the overall maximum and obtained marks.';
    END IF;
    IF NEW.result_status='pass' AND v_has_failed THEN
      RAISE EXCEPTION 'Result status cannot be Pass when a subject is below its pass marks.';
    ELSIF NEW.result_status='fail' AND NOT v_has_failed THEN
      RAISE EXCEPTION 'Result status cannot be Fail when all subjects meet pass marks.';
    ELSIF NEW.result_status='published' AND v_has_failed THEN
      RAISE EXCEPTION 'A failed subject must produce a Fail result, not Published.';
    END IF;
  END IF;
  NEW.updated_at:=now();
  RETURN NEW;
END;
$function$;
DROP TRIGGER IF EXISTS mggu_validate_and_calculate_exam_result ON public.student_exam_results;
CREATE TRIGGER mggu_validate_and_calculate_exam_result
BEFORE INSERT OR UPDATE OF subjects,maximum_marks,marks_obtained,result_status,result_date,percentage
ON public.student_exam_results
FOR EACH ROW EXECUTE FUNCTION public.mggu_validate_and_calculate_exam_result();
REVOKE ALL ON FUNCTION public.mggu_validate_and_calculate_exam_result() FROM PUBLIC,anon,authenticated;
