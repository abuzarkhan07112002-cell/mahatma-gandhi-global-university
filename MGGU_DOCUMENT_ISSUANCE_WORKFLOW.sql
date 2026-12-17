-- Admin-only document issuance with server-side eligibility checks.
CREATE OR REPLACE FUNCTION public.mggu_issue_student_document(
  p_request_id uuid,p_document_no text,p_remarks text DEFAULT NULL
)
RETURNS TABLE (
  issued_document_id uuid,issued_document_no text,verification_code text,
  issued_document_type text,issued_student_name text,issued_course_name text,
  issued_date date,document_valid_until date
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public'
AS $function$
DECLARE
  v_request public.student_document_requests%ROWTYPE;
  v_student public.student_profiles%ROWTYPE;
  v_registration public.registration_records%ROWTYPE;
  v_academic public.student_academic_records%ROWTYPE;
  v_doc_id uuid;
  v_verification_code text;
  v_valid_until date := NULL;
  v_passing_year integer := NULL;
  v_result_exists boolean := false;
BEGIN
  IF auth.uid() IS NULL OR NOT public.mggu_is_admin() THEN
    RAISE EXCEPTION 'Administrator access required.' USING ERRCODE='42501';
  END IF;
  IF p_document_no IS NULL OR length(trim(p_document_no)) < 5 OR length(trim(p_document_no)) > 80 THEN
    RAISE EXCEPTION 'Enter a valid document number (5–80 characters).';
  END IF;
  SELECT * INTO v_request FROM public.student_document_requests WHERE id=p_request_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Document request not found.'; END IF;
  IF v_request.status <> 'approved' THEN
    RAISE EXCEPTION 'Only an approved request can be issued. Current status: %.',v_request.status;
  END IF;
  SELECT * INTO v_student FROM public.student_profiles WHERE id=v_request.student_profile_id FOR SHARE;
  IF NOT FOUND OR v_student.user_id IS NULL OR v_student.academic_status <> 'active' THEN
    RAISE EXCEPTION 'Student must have a linked login and active academic status before document issue.';
  END IF;
  IF v_request.document_type='Registration Certificate' THEN
    SELECT * INTO v_registration FROM public.registration_records r
    WHERE r.roll_no=v_student.roll_no AND r.status='active' AND r.valid_until>=current_date
    ORDER BY r.valid_until DESC LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'No active, unexpired registration record exists for this student roll number.'; END IF;
    v_valid_until:=v_registration.valid_until;
  ELSIF v_request.document_type='Marksheet' THEN
    SELECT EXISTS(SELECT 1 FROM public.student_exam_results er
      WHERE er.student_profile_id=v_student.id AND er.result_status IN ('published','pass','fail'))
    INTO v_result_exists;
    IF NOT v_result_exists THEN RAISE EXCEPTION 'No published examination result exists for this student.'; END IF;
    SELECT max(ar.passing_year) INTO v_passing_year FROM public.student_academic_records ar
    WHERE ar.student_profile_id=v_student.id;
  ELSIF v_request.document_type='Diploma / Certificate' THEN
    SELECT * INTO v_academic FROM public.student_academic_records ar
    WHERE ar.student_profile_id=v_student.id AND ar.course_completion_date IS NOT NULL
      AND (ar.passing_date IS NOT NULL OR ar.passing_year IS NOT NULL) LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'Academic record must include course completion and passing date/year before diploma issue.'; END IF;
    IF NOT EXISTS(SELECT 1 FROM public.student_exam_results er
      WHERE er.student_profile_id=v_student.id AND er.result_status='pass') THEN
      RAISE EXCEPTION 'A passing examination result is required before diploma issue.';
    END IF;
    v_passing_year:=v_academic.passing_year;
  END IF;
  v_verification_code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,16));
  INSERT INTO public.issued_documents(
    student_id,student_profile_id,document_type,document_no,verification_code,
    issued_at,valid_until,status,created_by,student_name,course_name,
    passing_year,issue_date,remarks,issued_by
  ) VALUES (
    v_student.id,v_student.id,v_request.document_type,trim(p_document_no),v_verification_code,
    now(),v_valid_until,'issued',auth.uid(),v_student.full_name,v_student.course_name,
    v_passing_year,current_date,nullif(trim(coalesce(p_remarks,'')),''),auth.uid()
  ) RETURNING id INTO v_doc_id;
  UPDATE public.student_document_requests SET status='completed',
    admin_note=concat_ws(E'\n',nullif(admin_note,''),'Issued document: '||trim(p_document_no)),
    reviewed_at=now(),reviewed_by=auth.uid() WHERE id=v_request.id;
  RETURN QUERY SELECT v_doc_id,trim(p_document_no),v_verification_code,
    v_request.document_type,v_student.full_name,v_student.course_name,current_date,v_valid_until;
END;
$function$;
REVOKE ALL ON FUNCTION public.mggu_issue_student_document(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.mggu_issue_student_document(uuid,text,text) TO authenticated;
