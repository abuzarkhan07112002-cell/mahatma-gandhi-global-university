-- HISTORICAL MODULE FILE — DO NOT RUN SEPARATELY.
-- Its contents are incorporated into MGGU_MASTER_SUPABASE_MIGRATION.sql.
-- Run only the single reviewed master migration after backup and schema confirmation.


begin;

create sequence if not exists public.mggu_student_number_seq;

create or replace function public.mggu_approve_admission(
  p_admission_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admission public.admission_applications%rowtype;
  v_student public.student_profiles%rowtype;
  v_serial text;
begin
  if auth.uid() is null or not public.mggu_is_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  select * into v_admission
  from public.admission_applications
  where id = p_admission_id
  for update;

  if not found then
    raise exception 'Admission application not found';
  end if;

  -- Idempotency: an existing student linked to this application is reused.
  select * into v_student
  from public.student_profiles
  where admission_id = p_admission_id
  limit 1;

  if not found then
    v_serial := lpad(nextval('public.mggu_student_number_seq')::text, 6, '0');

    insert into public.student_profiles (
      user_id, admission_id, student_no, roll_no,
      full_name, father_name, mother_name, dob, mobile, email,
      course_id, course_name, college_id, academic_status
    ) values (
      v_admission.applicant_user_id,
      v_admission.id,
      'MGGU-STU-' || to_char(current_date, 'YYYY') || '-' || v_serial,
      'MGGU-ROLL-' || to_char(current_date, 'YYYY') || '-' || v_serial,
      v_admission.full_name,
      v_admission.father_name,
      v_admission.mother_name,
      v_admission.date_of_birth,
      v_admission.mobile,
      v_admission.email,
      v_admission.course_id,
      v_admission.course_name,
      v_admission.college_id,
      'active'
    )
    returning * into v_student;
  end if;

  update public.admission_applications
  set status = 'approved',
      admin_note = coalesce(nullif(trim(p_admin_note), ''), admin_note),
      reviewed_at = now(),
      reviewed_by = auth.uid()
  where id = p_admission_id;

  return jsonb_build_object(
    'admission_id', v_admission.id,
    'student_profile_id', v_student.id,
    'student_no', v_student.student_no,
    'roll_no', v_student.roll_no,
    'created', v_student.created_at >= now() - interval '2 minutes'
  );
end;
$function$;

revoke all on function public.mggu_approve_admission(uuid, text) from public;
grant execute on function public.mggu_approve_admission(uuid, text) to authenticated;

commit;
