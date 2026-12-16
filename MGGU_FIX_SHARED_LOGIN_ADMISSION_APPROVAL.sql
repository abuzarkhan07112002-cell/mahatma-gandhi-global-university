-- MGGU: safely reuse an existing student profile during admission approval.
-- Apply this patch once in Supabase SQL Editor. It does not alter or delete existing student records.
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
  v_admin_id uuid := auth.uid();
  v_admission public.admission_applications%rowtype;
  v_student public.student_profiles%rowtype;
  v_student_no text;
  v_roll_no text;
  v_linked_user_id uuid;
begin
  if v_admin_id is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin_id and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  select * into v_admission
  from public.admission_applications
  where id = p_admission_id
  for update;

  if not found then raise exception 'Admission application not found'; end if;
  if lower(coalesce(v_admission.status,'')) = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;

  v_linked_user_id := v_admission.applicant_user_id;
  if v_linked_user_id is null and nullif(trim(v_admission.email), '') is not null then
    select u.id into v_linked_user_id
    from auth.users u
    join public.profiles p on p.user_id = u.id
    where lower(u.email) = lower(trim(v_admission.email))
      and lower(p.role) = 'student'
    order by u.created_at desc
    limit 1;
  end if;

  -- First reuse a profile already linked to this application.
  select * into v_student
  from public.student_profiles
  where admission_id = p_admission_id
  limit 1
  for update;

  -- If this student account already has a profile, link that same row instead
  -- of inserting a second row with the same unique user_id.
  if not found and v_linked_user_id is not null then
    select * into v_student
    from public.student_profiles
    where user_id = v_linked_user_id
    limit 1
    for update;

    if found then
      if v_student.admission_id is not null
         and v_student.admission_id <> p_admission_id then
        -- The same login/email is already used by a different applicant.
        -- Never overwrite or transfer that existing student's admission.
        -- Create a separate profile for this application without attaching
        -- the other student's auth user; an admin can link the correct login later.
        v_linked_user_id := null;
        v_student := null;
      else
        update public.student_profiles
        set admission_id = p_admission_id,
            full_name = coalesce(nullif(trim(full_name),''), v_admission.full_name),
            father_name = coalesce(nullif(trim(father_name),''), v_admission.father_name),
            mother_name = coalesce(nullif(trim(mother_name),''), v_admission.mother_name),
            dob = coalesce(dob, v_admission.date_of_birth),
            mobile = coalesce(nullif(trim(mobile),''), v_admission.mobile),
            email = coalesce(nullif(trim(email),''), v_admission.email),
            course_id = coalesce(course_id, v_admission.course_id),
            course_name = coalesce(nullif(trim(course_name),''), v_admission.course_name),
            college_id = coalesce(college_id, v_admission.college_id)
        where id = v_student.id
        returning * into v_student;
      end if;
    end if;
  end if;

  -- Create a new profile only when no reusable profile exists.
  if v_student.id is null then
    v_student_no := 'MGGU-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_roll_no_seq')::text, 6, '0');

    insert into public.student_profiles (
      user_id, admission_id, student_no, roll_no, full_name,
      father_name, mother_name, dob, mobile, email, course_id,
      course_name, college_id, academic_status
    ) values (
      v_linked_user_id, v_admission.id, v_student_no, v_roll_no,
      v_admission.full_name, v_admission.father_name, v_admission.mother_name,
      v_admission.date_of_birth, v_admission.mobile, v_admission.email,
      v_admission.course_id, v_admission.course_name, v_admission.college_id,
      'pending'
    )
    returning * into v_student;
  end if;

  update public.admission_applications
  set status = 'approved',
      admin_note = nullif(trim(coalesce(p_admin_note, '')), ''),
      reviewed_at = now(),
      reviewed_by = v_admin_id
  where id = p_admission_id;

  return jsonb_build_object(
    'success', true,
    'admission_id', p_admission_id,
    'student_profile_id', v_student.id,
    'student_no', v_student.student_no,
    'roll_no', v_student.roll_no,
    'user_linked', v_student.user_id is not null,
    'academic_status', v_student.academic_status,
    'profile_reused', v_student.admission_id = p_admission_id
  );
end;
$function$;

revoke all on function public.mggu_approve_admission(uuid, text) from public;
grant execute on function public.mggu_approve_admission(uuid, text) to authenticated;
