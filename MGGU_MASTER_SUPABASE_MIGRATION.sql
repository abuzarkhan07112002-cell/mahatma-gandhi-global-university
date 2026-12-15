-- MGGU MASTER SUPABASE MIGRATION
-- Consolidates the repository's existing additive modules into one ordered script.
-- BACK UP the Supabase database before running. Run only in the intended project.
-- This migration does not create Auth users or change existing student/admission tables.
begin;
-- MGGU additive registration module migration
-- Adds only new registration module objects. Does not drop or alter existing tables/data.
-- Apply only after taking a database backup and confirming this is the intended MGGU project.
create table if not exists public.registration_records (
  id uuid primary key default gen_random_uuid(),
  registration_no text not null unique,
  holder_name text not null,
  father_name text,
  mother_name text,
  institution_name text not null,
  course_name text not null,
  roll_no text,
  registration_date date not null,
  valid_from date not null,
  valid_until date not null,
  mobile text,
  status text not null default 'active' check (status in ('active','inactive','expired')),
  created_by uuid references auth.users(id),
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint registration_validity_order check (valid_until >= valid_from)
);

create table if not exists public.registration_renewal_history (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references public.registration_records(id) on delete cascade,
  previous_valid_from date,
  previous_valid_until date,
  new_valid_from date not null,
  new_valid_until date not null,
  changed_by uuid references auth.users(id),
  changed_at timestamptz not null default now()
);

create table if not exists public.registration_certificate_requests (
  id uuid primary key default gen_random_uuid(),
  registration_no text not null,
  student_name text not null,
  roll_no text not null,
  institution_name text not null,
  mobile text not null,
  reason text,
  status text not null default 'pending' check (status in ('pending','reviewed','approved','rejected')),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists registration_records_holder_idx on public.registration_records(holder_name);
create index if not exists registration_records_valid_until_idx on public.registration_records(valid_until);
create index if not exists registration_requests_status_idx on public.registration_certificate_requests(status, created_at desc);

alter table public.registration_records enable row level security;
alter table public.registration_renewal_history enable row level security;
alter table public.registration_certificate_requests enable row level security;

-- Admin-role helper used by the registration module RLS policies.
create or replace function public.mggu_is_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select exists (
    select 1
    from public.profiles p
    where p.user_id = auth.uid()
      and lower(p.role) = 'admin'
  );
$function$;

revoke all on function public.mggu_is_admin() from public;
grant execute on function public.mggu_is_admin() to authenticated;


drop policy if exists mggu_registration_admin_all on public.registration_records;
create policy mggu_registration_admin_all on public.registration_records
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());

drop policy if exists mggu_registration_history_admin_read on public.registration_renewal_history;
create policy mggu_registration_history_admin_read on public.registration_renewal_history
for select to authenticated using (public.mggu_is_admin());

drop policy if exists mggu_registration_requests_public_insert on public.registration_certificate_requests;
create policy mggu_registration_requests_public_insert on public.registration_certificate_requests
for insert to anon, authenticated with check (
  length(trim(registration_no)) between 1 and 80 and
  length(trim(student_name)) between 1 and 160 and
  length(trim(roll_no)) between 1 and 80 and
  length(trim(institution_name)) between 1 and 180 and
  length(trim(mobile)) between 5 and 25
);

drop policy if exists mggu_registration_requests_admin_read on public.registration_certificate_requests;
create policy mggu_registration_requests_admin_read on public.registration_certificate_requests
for select to authenticated using (public.mggu_is_admin());

drop policy if exists mggu_registration_requests_admin_update on public.registration_certificate_requests;
create policy mggu_registration_requests_admin_update on public.registration_certificate_requests
for update to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());

create or replace function public.mggu_log_registration_renewal()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if old.valid_from is distinct from new.valid_from or old.valid_until is distinct from new.valid_until then
    insert into public.registration_renewal_history(
      registration_id, previous_valid_from, previous_valid_until,
      new_valid_from, new_valid_until, changed_by
    ) values (
      new.id, old.valid_from, old.valid_until,
      new.valid_from, new.valid_until, auth.uid()
    );
  end if;
  new.updated_at := now();
  return new;
end;
$function$;

drop trigger if exists mggu_registration_renewal_audit on public.registration_records;
create trigger mggu_registration_renewal_audit
before update on public.registration_records
for each row execute function public.mggu_log_registration_renewal();

create or replace function public.mggu_public_registration_lookup(p_reg_no text)
returns table (
  registration_no text,
  valid_until date,
  status text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select r.registration_no,
         r.valid_until,
         case when r.valid_until < current_date then 'expired' else r.status end
  from public.registration_records r
  where upper(r.registration_no) = upper(trim(p_reg_no))
  limit 1;
$function$;

revoke all on function public.mggu_public_registration_lookup(text) from public;
grant execute on function public.mggu_public_registration_lookup(text) to anon, authenticated;

-- ============================================================
-- MGGU ADMISSION APPROVAL + STUDENT PROFILE LINKING
-- Additive migration; preserves existing rows and records.
-- ============================================================

create sequence if not exists public.mggu_student_no_seq start with 1;
create sequence if not exists public.mggu_roll_no_seq start with 1;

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
  if v_admission.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;

  -- Link the applicant to an existing student-auth account when the enquiry was submitted before login.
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

  -- Reuse an existing linked student on repeat approval.
  select * into v_student
  from public.student_profiles
  where admission_id = p_admission_id
  limit 1;

  if not found then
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
    'academic_status', v_student.academic_status
  );
end;
$function$;

revoke all on function public.mggu_approve_admission(uuid, text) from public;
grant execute on function public.mggu_approve_admission(uuid, text) to authenticated;


-- MGGU academic record and document date fields (additive migration)
-- Run after confirming the MGGU project and taking a database backup.
create table if not exists public.student_academic_records (
  id uuid primary key default gen_random_uuid(),
  student_profile_id uuid not null unique references public.student_profiles(id) on delete cascade,
  academic_session text,
  admission_date date,
  course_start_date date,
  examination_start_date date,
  examination_end_date date,
  result_date date,
  passing_year integer check (passing_year is null or passing_year between 1900 and 2200),
  passing_date date,
  internship_start_date date,
  internship_end_date date,
  course_completion_date date,
  certificate_issue_date date,
  university_registration_no text,
  enrollment_no text,
  division_or_grade text,
  admin_remarks text,
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint mggu_exam_date_order check (
    examination_start_date is null or examination_end_date is null
    or examination_end_date >= examination_start_date
  ),
  constraint mggu_internship_date_order check (
    internship_start_date is null or internship_end_date is null
    or internship_end_date >= internship_start_date
  )
);

create index if not exists student_academic_records_passing_year_idx
  on public.student_academic_records(passing_year);

alter table public.student_academic_records enable row level security;

drop policy if exists mggu_academic_admin_all on public.student_academic_records;
create policy mggu_academic_admin_all on public.student_academic_records
for all to authenticated
using (exists (
  select 1 from public.profiles p
  where p.user_id = auth.uid() and lower(p.role) = 'admin'
))
with check (exists (
  select 1 from public.profiles p
  where p.user_id = auth.uid() and lower(p.role) = 'admin'
));

drop policy if exists mggu_academic_student_read on public.student_academic_records;
create policy mggu_academic_student_read on public.student_academic_records
for select to authenticated
using (exists (
  select 1 from public.student_profiles s
  where s.id = student_academic_records.student_profile_id
    and s.user_id = auth.uid()
));

grant select, insert, update, delete on public.student_academic_records to authenticated;


-- MGGU Student Document Request workflow
-- Additive migration: creates one new table and policies only.
create or replace function public.mggu_is_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1 from public.profiles p
    where p.user_id = auth.uid() and lower(p.role) = 'admin'
  );
$$;
revoke all on function public.mggu_is_admin() from public;
grant execute on function public.mggu_is_admin() to authenticated;

create table if not exists public.student_document_requests (
  id uuid primary key default gen_random_uuid(),
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  student_no text,
  roll_no text,
  student_name text not null,
  document_type text not null check (document_type in ('ID Card','Marksheet','Diploma / Certificate','Registration Certificate')),
  purpose text,
  status text not null default 'pending' check (status in ('pending','approved','rejected','completed')),
  admin_note text,
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

create index if not exists student_document_requests_user_idx
  on public.student_document_requests(user_id, requested_at desc);
create index if not exists student_document_requests_status_idx
  on public.student_document_requests(status, requested_at desc);

alter table public.student_document_requests enable row level security;

drop policy if exists mggu_document_requests_student_read on public.student_document_requests;
create policy mggu_document_requests_student_read
on public.student_document_requests for select to authenticated
using (user_id = auth.uid() or public.mggu_is_admin());

drop policy if exists mggu_document_requests_student_insert on public.student_document_requests;
create policy mggu_document_requests_student_insert
on public.student_document_requests for insert to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1 from public.student_profiles s
    where s.id = student_profile_id and s.user_id = auth.uid()
  )
  and status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
);

drop policy if exists mggu_document_requests_admin_update on public.student_document_requests;
create policy mggu_document_requests_admin_update
on public.student_document_requests for update to authenticated
using (public.mggu_is_admin())
with check (public.mggu_is_admin());

grant select, insert on public.student_document_requests to authenticated;
grant update (status, admin_note, reviewed_at, reviewed_by)
on public.student_document_requests to authenticated;


-- MGGU private student photograph storage
-- Run once in Supabase SQL Editor.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'mggu-student-photos',
  'mggu-student-photos',
  false,
  3145728,
  array['image/jpeg','image/png','image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = 3145728,
    allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "MGGU students read own photo" on storage.objects;
create policy "MGGU students read own photo"
on storage.objects for select to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "MGGU students upload own photo" on storage.objects;
create policy "MGGU students upload own photo"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "MGGU students update own photo" on storage.objects;
create policy "MGGU students update own photo"
on storage.objects for update to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "MGGU students delete own photo" on storage.objects;
create policy "MGGU students delete own photo"
on storage.objects for delete to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);



-- Examination/result ledger. One row per student and examination sitting.
create table if not exists public.student_exam_results (
  id uuid primary key default gen_random_uuid(),
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  examination_name text not null,
  academic_session text,
  course_name text not null,
  semester_or_year text,
  exam_date date,
  result_date date,
  subjects jsonb not null default '[]'::jsonb,
  maximum_marks numeric(10,2) not null default 0 check (maximum_marks >= 0),
  marks_obtained numeric(10,2) not null default 0 check (marks_obtained >= 0),
  percentage numeric(6,2) generated always as (
    case when maximum_marks > 0 then round((marks_obtained / maximum_marks) * 100, 2) else 0 end
  ) stored,
  result_status text not null default 'draft'
    check (result_status in ('draft','published','withheld','pass','fail')),
  division_or_grade text,
  result_no text unique,
  remarks text,
  created_by uuid references auth.users(id),
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint mggu_result_marks_not_over_max check (marks_obtained <= maximum_marks)
);
create index if not exists mggu_exam_results_student_idx
  on public.student_exam_results(student_profile_id, created_at desc);
create index if not exists mggu_exam_results_status_idx
  on public.student_exam_results(result_status, result_date desc);
alter table public.student_exam_results enable row level security;
drop policy if exists mggu_exam_results_admin_all on public.student_exam_results;
create policy mggu_exam_results_admin_all on public.student_exam_results
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_exam_results_student_read on public.student_exam_results;
create policy mggu_exam_results_student_read on public.student_exam_results
for select to authenticated using (
  result_status in ('published','pass','fail')
  and exists (select 1 from public.student_profiles s
    where s.id = student_profile_id and s.user_id = auth.uid())
);
grant select, insert, update, delete on public.student_exam_results to authenticated;





-- MGGU examination hall tickets. Admin creates; each student can read only their own tickets.
create table if not exists public.exam_hall_tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_no text not null unique,
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  examination_name text not null,
  academic_session text,
  course_name text not null,
  roll_no text,
  exam_start_date date,
  exam_end_date date,
  exam_centre text not null,
  centre_address text,
  room_no text,
  seat_no text,
  subjects jsonb not null default '[]'::jsonb,
  instructions text,
  status text not null default 'published' check (status in ('draft','published','cancelled')),
  generated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint mggu_hall_ticket_date_order check (
    exam_start_date is null or exam_end_date is null or exam_end_date >= exam_start_date
  )
);
create index if not exists mggu_hall_ticket_student_idx
  on public.exam_hall_tickets(student_profile_id, created_at desc);
alter table public.exam_hall_tickets enable row level security;
drop policy if exists mggu_hall_ticket_admin_all on public.exam_hall_tickets;
create policy mggu_hall_ticket_admin_all on public.exam_hall_tickets
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_hall_ticket_student_read on public.exam_hall_tickets;
create policy mggu_hall_ticket_student_read on public.exam_hall_tickets
for select to authenticated using (
  status = 'published' and exists (
    select 1 from public.student_profiles s
    where s.id = student_profile_id and s.user_id = auth.uid()
  )
);
grant select, insert, update, delete on public.exam_hall_tickets to authenticated;




-- MGGU issued academic documents and limited public verification.
create table if not exists public.issued_documents (
  id uuid primary key default gen_random_uuid(),
  document_no text not null unique,
  document_type text not null check (document_type in ('Degree Certificate','Diploma Certificate','Course Completion Certificate','Provisional Certificate','Marksheet','ID Card','Registration Certificate')),
  student_profile_id uuid not null references public.student_profiles(id) on delete restrict,
  student_name text not null,
  course_name text not null,
  passing_year integer check (passing_year is null or passing_year between 1900 and 2200),
  issue_date date not null default current_date,
  status text not null default 'draft' check (status in ('draft','issued','cancelled')),
  remarks text,
  issued_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists mggu_issued_documents_student_idx
  on public.issued_documents(student_profile_id, issue_date desc);
alter table public.issued_documents enable row level security;
drop policy if exists mggu_issued_documents_admin_all on public.issued_documents;
create policy mggu_issued_documents_admin_all on public.issued_documents
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_issued_documents_student_read on public.issued_documents;
create policy mggu_issued_documents_student_read on public.issued_documents
for select to authenticated using (
  student_profile_id in (
    select s.id from public.student_profiles s where s.user_id = auth.uid()
  )
);
grant select, insert, update, delete on public.issued_documents to authenticated;

create or replace function public.mggu_verify_document(p_document_no text)
returns table (
  document_no text,
  document_type text,
  student_name text,
  course_name text,
  passing_year integer,
  issue_date date,
  status text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select d.document_no, d.document_type, d.student_name, d.course_name,
         d.passing_year, d.issue_date, d.status
  from public.issued_documents d
  where upper(d.document_no) = upper(trim(p_document_no))
    and d.status = 'issued'
  limit 1;
$function$;
revoke all on function public.mggu_verify_document(text) from public;
grant execute on function public.mggu_verify_document(text) to anon, authenticated;


commit;
