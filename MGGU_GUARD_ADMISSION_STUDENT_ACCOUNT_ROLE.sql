-- Prevent an Admin or College account from being attached to a student profile
-- during admission approval. Function-only correction; existing records are untouched.
CREATE OR REPLACE FUNCTION public.mggu_approve_admission(
  p_admission_id uuid,
  p_admin_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_admin_id uuid := auth.uid();
  v_admission public.admission_applications%rowtype;
  v_student public.student_profiles%rowtype;
  v_student_no text;
  v_roll_no text;
  v_linked_user_id uuid;
BEGIN
  IF v_admin_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.user_id = v_admin_id AND lower(p.role) = 'admin'
  ) THEN
    RAISE EXCEPTION 'Administrator access required' USING errcode = '42501';
  END IF;

  SELECT * INTO v_admission FROM public.admission_applications
  WHERE id = p_admission_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Admission application not found'; END IF;
  IF lower(coalesce(v_admission.status,'')) = 'rejected' THEN
    RAISE EXCEPTION 'A rejected application cannot be approved';
  END IF;

  -- applicant_user_id is not sufficient proof of a student account.
  v_linked_user_id := v_admission.applicant_user_id;
  IF v_linked_user_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.user_id = v_linked_user_id AND lower(p.role) = 'student'
  ) THEN
    v_linked_user_id := NULL;
  END IF;

  IF v_linked_user_id IS NULL AND nullif(trim(v_admission.email), '') IS NOT NULL THEN
    SELECT u.id INTO v_linked_user_id
    FROM auth.users u JOIN public.profiles p ON p.user_id = u.id
    WHERE lower(u.email) = lower(trim(v_admission.email))
      AND lower(p.role) = 'student'
    ORDER BY u.created_at DESC LIMIT 1;
  END IF;

  SELECT * INTO v_student FROM public.student_profiles
  WHERE admission_id = p_admission_id LIMIT 1 FOR UPDATE;

  IF NOT FOUND AND v_linked_user_id IS NOT NULL THEN
    SELECT * INTO v_student FROM public.student_profiles
    WHERE user_id = v_linked_user_id LIMIT 1 FOR UPDATE;
    IF FOUND THEN
      IF v_student.admission_id IS NOT NULL AND v_student.admission_id <> p_admission_id THEN
        v_linked_user_id := NULL;
        v_student := NULL;
      ELSE
        UPDATE public.student_profiles
        SET admission_id = p_admission_id,
            full_name = coalesce(nullif(trim(full_name),''), v_admission.full_name),
            father_name = coalesce(nullif(trim(father_name),''), v_admission.father_name),
            mother_name = coalesce(nullif(trim(mother_name),''), v_admission.mother_name),
            dob = coalesce(dob, v_admission.date_of_birth),
            mobile = coalesce(nullif(trim(mobile),''), v_admission.mobile),
            email = coalesce(nullif(trim(email),''), v_admission.email),
            course_id = coalesce(course_id, v_admission.course_id),
            course_name = coalesce(nullif(trim(course_name),''), v_admission.course_name),
            college_id = coalesce(college_id, v_admission.college_id)
        WHERE id = v_student.id RETURNING * INTO v_student;
      END IF;
    END IF;
  END IF;

  IF v_student.id IS NULL THEN
    v_student_no := 'MGGV-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGV-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_roll_no_seq')::text, 6, '0');
    INSERT INTO public.student_profiles (
      user_id, admission_id, student_no, roll_no, full_name, father_name,
      mother_name, dob, mobile, email, course_id, course_name, college_id, academic_status
    ) VALUES (
      v_linked_user_id, v_admission.id, v_student_no, v_roll_no, v_admission.full_name,
      v_admission.father_name, v_admission.mother_name, v_admission.date_of_birth,
      v_admission.mobile, v_admission.email, v_admission.course_id, v_admission.course_name,
      v_admission.college_id, 'pending'
    ) RETURNING * INTO v_student;
  END IF;

  UPDATE public.admission_applications
  SET status = 'approved',
      admin_note = nullif(trim(coalesce(p_admin_note, '')), ''),
      reviewed_at = now(), reviewed_by = v_admin_id
  WHERE id = p_admission_id;

  RETURN jsonb_build_object(
    'success', true, 'admission_id', p_admission_id,
    'student_profile_id', v_student.id, 'student_no', v_student.student_no,
    'roll_no', v_student.roll_no, 'user_linked', v_student.user_id IS NOT NULL,
    'academic_status', v_student.academic_status,
    'profile_reused', v_student.admission_id = p_admission_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.mggu_approve_admission(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mggu_approve_admission(uuid, text) TO authenticated;
