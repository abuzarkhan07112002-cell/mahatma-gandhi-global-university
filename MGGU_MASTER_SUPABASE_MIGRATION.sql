-- MGGU MASTER SUPABASE MIGRATION
-- IMPORTANT LIVE-DATABASE COMPATIBILITY HOLD (15 DEC 2026):
-- This script is NOT a no-op/additive-only migration. It alters existing
-- issued_documents, colleges, fee_invoices and their policies/constraints,
-- and performs UPDATE statements to normalize legacy records.
-- It must NOT be run until MGGU_ONE_TIME_DATABASE_SCHEMA_AUDIT.sql has been
-- run against the exact live project, its output reviewed, and a backup taken.
-- LIVE SCHEMA PREFLIGHT HOLD (16 DEC 2026):
-- A fresh live schema audit confirms the referenced legacy columns and RLS are present,
-- but does NOT reveal row counts/status distributions. Before running this script,
-- run MGGU_MIGRATION_PREFLIGHT_READONLY.sql and review its aggregate output.
-- Do not run if any unexpected_status count is non-zero or if unexpected backfills
-- could overwrite meaningful legacy data. The Master SQL includes UPDATE statements.
-- The legacy columns referenced below (e.g. student_id, issued_at, created_by,
-- college_name, contact_person, phone, city, state, description, amount) may
-- differ between installations. Do not assume the earlier CSV snapshot is current.
-- Consolidates the repository's module migrations into one ordered script.
-- It creates new modules AND modifies selected existing tables, policies and records.
-- BACK UP the Supabase database before running. Run only after exact live-schema review.
-- This migration does not create Auth users.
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

-- Public certificate requests are allowed by the INSERT RLS policy above.
-- Grant the SQL privilege as well; RLS alone is not sufficient.
grant insert on table public.registration_certificate_requests to anon, authenticated;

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

-- Preserve existing numbering and honour the previously approved next roll serial 334.
-- The next generated value is max(existing serial, 333) + 1; no student rows are changed.
do $mggu_sequences$
declare
  v_student_max bigint;
  v_roll_max bigint;
begin
  select max(nullif(regexp_replace(student_no, '^.*-([0-9]{6})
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
  -- Never attach an Admin or College login to a student record.
  if v_linked_user_id is not null and not exists (
    select 1 from public.profiles p
    where p.user_id = v_linked_user_id and lower(p.role) = 'student'
  ) then
    v_linked_user_id := null;
  end if;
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
    v_student_no := 'MGGV-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGV-' || to_char(current_date, 'YYYY') || '-' ||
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
-- Legacy issued-document compatibility must precede SQL verification function creation.
alter table public.issued_documents
  add column if not exists student_profile_id uuid,
  add column if not exists student_name text,
  add column if not exists course_name text,
  add column if not exists passing_year integer,
  add column if not exists issue_date date,
  add column if not exists remarks text,
  add column if not exists issued_by uuid references auth.users(id);

-- Normalize the legacy status vocabulary before applying the current workflow constraint.
-- Older installations used 'revoked'; the current portal uses 'cancelled'.
do $mggu$
declare v_constraint record;
begin
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.issued_documents'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.issued_documents drop constraint %I', v_constraint.conname);
  end loop;
end
$mggu$;
update public.issued_documents set status='cancelled' where status='revoked';
alter table public.issued_documents
  add constraint mggu_issued_documents_status_check
  check (status in ('draft','issued','cancelled'));
update public.issued_documents d
set student_profile_id=coalesce(d.student_profile_id,d.student_id),
    student_name=coalesce(nullif(d.student_name,''),s.full_name,'Legacy student'),
    course_name=coalesce(nullif(d.course_name,''),s.course_name,'Not specified'),
    issue_date=coalesce(d.issue_date,d.issued_at::date,current_date),
    issued_by=coalesce(d.issued_by,d.created_by)
from public.student_profiles s where s.id=d.student_id;
update public.issued_documents
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    issue_date=coalesce(issue_date,issued_at::date,current_date);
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




-- ============================================================
-- MGGU COLLEGE / FRANCHISE CENTRES
-- Applications are public-submittable; only University admins approve.
-- Centre users must be provisioned in Supabase Auth and assigned role='college'
-- by an administrator before they can sign in to the centre portal.
-- ============================================================
create table if not exists public.college_applications (
  id uuid primary key default gen_random_uuid(),
  application_no text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text not null,
  mobile text not null,
  email text,
  address text not null,
  district_state text not null,
  proposed_courses text,
  legal_document_reference text,
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','needs_correction')),
  admin_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);
create index if not exists mggu_college_applications_status_idx
  on public.college_applications(status, submitted_at desc);

create table if not exists public.colleges (
  id uuid primary key default gen_random_uuid(),
  college_code text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text,
  mobile text,
  email text,
  address text,
  district_state text,
  user_id uuid unique references auth.users(id) on delete set null,
  application_id uuid unique references public.college_applications(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  approved_at timestamptz,
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Legacy college compatibility: keep old labels and preserve records.
alter table public.colleges
  add column if not exists institution_name text,
  add column if not exists institution_type text,
  add column if not exists owner_name text,
  add column if not exists mobile text,
  add column if not exists district_state text,
  add column if not exists application_id uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by uuid,
  add column if not exists updated_at timestamptz not null default now();
alter table public.colleges drop constraint if exists colleges_status_check;
update public.colleges
set institution_name=coalesce(nullif(institution_name,''),nullif(college_name,''),'Legacy centre'),
    owner_name=coalesce(nullif(owner_name,''),nullif(contact_person,''),'Not recorded'),
    mobile=coalesce(nullif(mobile,''),phone),
    district_state=coalesce(nullif(district_state,''),concat_ws(', ',nullif(city,''),nullif(state,''))),
    college_code=coalesce(nullif(college_code,''),'MGGU-LEGACY-'||upper(substr(replace(id::text,'-',''),1,8))),
    status=case status when 'approved' then 'active' when 'rejected' then 'closed' else status end;
alter table public.colleges add constraint colleges_status_check
 check(status in ('pending','active','suspended','closed'));
create index if not exists mggu_colleges_status_idx on public.colleges(status, institution_name);
alter table public.college_applications enable row level security;
alter table public.colleges enable row level security;
drop policy if exists mggu_college_applications_public_insert on public.college_applications;
create policy mggu_college_applications_public_insert on public.college_applications
for insert to anon, authenticated with check (
  length(trim(institution_name)) between 2 and 180
  and length(trim(owner_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and length(trim(address)) between 5 and 500
  and length(trim(district_state)) between 2 and 180
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_college_applications_admin_all on public.college_applications;
create policy mggu_college_applications_admin_all on public.college_applications
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_admin_all on public.colleges;
create policy mggu_colleges_admin_all on public.colleges
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_centre_read on public.colleges;
create policy mggu_colleges_centre_read on public.colleges
for select to authenticated using (user_id = auth.uid() and status = 'active');
grant insert on public.college_applications to anon, authenticated;
grant select, update on public.college_applications to authenticated;
grant select, insert, update, delete on public.colleges to authenticated;

-- Fee ledger: invoices and recorded receipts. Payment gateway is deliberately not
-- simulated; online gateway integration requires provider credentials/webhooks later.
create table if not exists public.fee_invoices (
  id uuid primary key default gen_random_uuid(),
  invoice_no text not null unique,
  student_profile_id uuid references public.student_profiles(id) on delete set null,
  college_id uuid references public.colleges(id) on delete set null,
  student_name text not null,
  roll_no text,
  course_name text not null,
  academic_session text,
  fee_head text not null,
  amount_due numeric(12,2) not null check (amount_due >= 0),
  due_date date,
  status text not null default 'unpaid' check (status in ('unpaid','part_paid','paid','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
-- Legacy invoice compatibility: retain amount/student_id/application_id.
alter table public.fee_invoices
  add column if not exists student_profile_id uuid,
  add column if not exists college_id uuid,
  add column if not exists student_name text,
  add column if not exists roll_no text,
  add column if not exists course_name text,
  add column if not exists academic_session text,
  add column if not exists fee_head text,
  add column if not exists amount_due numeric(12,2),
  add column if not exists created_by uuid;
update public.fee_invoices i
set student_profile_id=coalesce(i.student_profile_id,i.student_id),
    student_name=coalesce(nullif(i.student_name,''),s.full_name,'Legacy student'),
    roll_no=coalesce(i.roll_no,s.roll_no),
    course_name=coalesce(nullif(i.course_name,''),s.course_name,'Not specified'),
    fee_head=coalesce(nullif(i.fee_head,''),nullif(i.description,''),'Legacy fee'),
    amount_due=coalesce(i.amount_due,i.amount,0),
    status=case i.status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else i.status end
from public.student_profiles s where s.id=i.student_id;
update public.fee_invoices
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    fee_head=coalesce(nullif(fee_head,''),nullif(description,''),'Legacy fee'),
    amount_due=coalesce(amount_due,amount,0),
    status=case status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else status end;
alter table public.fee_invoices alter column student_name set not null;
alter table public.fee_invoices alter column course_name set not null;
alter table public.fee_invoices alter column fee_head set not null;
alter table public.fee_invoices alter column amount_due set not null;
alter table public.fee_invoices drop constraint if exists fee_invoices_status_check;
alter table public.fee_invoices add constraint fee_invoices_status_check
 check(status in ('unpaid','part_paid','paid','cancelled'));
create index if not exists mggu_fee_invoice_student_profile_idx
 on public.fee_invoices(student_profile_id,created_at desc);
DO $mggu$
begin
 if not exists (select 1 from pg_constraint where conname='mggu_fee_invoice_student_profile_fk') then
  alter table public.fee_invoices add constraint mggu_fee_invoice_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete set null;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_issued_document_student_profile_fk') then
  alter table public.issued_documents add constraint mggu_issued_document_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete restrict;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_colleges_application_fk') then
  alter table public.colleges add constraint mggu_colleges_application_fk
   foreign key(application_id) references public.college_applications(id) on delete set null;
 end if;
end
$mggu$;

create table if not exists public.fee_payments (
  id uuid primary key default gen_random_uuid(),
  receipt_no text not null unique,
  invoice_id uuid not null references public.fee_invoices(id) on delete restrict,
  amount_paid numeric(12,2) not null check (amount_paid > 0),
  payment_date date not null default current_date,
  payment_method text not null check (payment_method in ('cash','upi','bank_transfer','card','cheque','other')),
  transaction_reference text,
  received_by uuid references auth.users(id),
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists mggu_fee_invoice_student_idx on public.fee_invoices(student_profile_id, created_at desc);
create index if not exists mggu_fee_invoice_college_idx on public.fee_invoices(college_id, created_at desc);
create index if not exists mggu_fee_payment_invoice_idx on public.fee_payments(invoice_id, payment_date desc);
alter table public.fee_invoices enable row level security;
alter table public.fee_payments enable row level security;
drop policy if exists mggu_fee_invoices_admin_all on public.fee_invoices;
create policy mggu_fee_invoices_admin_all on public.fee_invoices
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_payments_admin_all on public.fee_payments;
create policy mggu_fee_payments_admin_all on public.fee_payments
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_invoices_student_read on public.fee_invoices;
create policy mggu_fee_invoices_student_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
drop policy if exists mggu_fee_payments_student_read on public.fee_payments;
create policy mggu_fee_payments_student_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.student_profiles s
    on s.id = i.student_profile_id
  where i.id = invoice_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.fee_invoices, public.fee_payments to authenticated;

-- Centre users can submit admission applications only for their own active centre.
drop policy if exists mggu_admissions_centre_insert on public.admission_applications;
create policy mggu_admissions_centre_insert on public.admission_applications
for insert to authenticated with check (
  college_id is not null
  and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_admissions_centre_read on public.admission_applications;
create policy mggu_admissions_centre_read on public.admission_applications
for select to authenticated using (
  college_id is not null and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
);


-- College staff can view centre-specific records only after centre profile is linked.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.colleges c
  where c.id = college_id and c.user_id = auth.uid() and c.status = 'active'
));
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.colleges c on c.id = i.college_id
  where i.id = invoice_id and c.user_id = auth.uid() and c.status = 'active'
));

-- Examination timetable, paper bank, MCQ questions and submitted answer sheets.
create table if not exists public.exam_timetables (
  id uuid primary key default gen_random_uuid(),
  examination_name text not null,
  academic_session text,
  course_name text not null,
  semester_or_year text,
  subject_name text not null,
  paper_code text,
  exam_date date not null,
  start_time time not null,
  end_time time not null,
  exam_centre text,
  status text not null default 'draft' check (status in ('draft','published','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  constraint mggu_timetable_time_order check (end_time > start_time)
);
create index if not exists mggu_timetable_course_date_idx
  on public.exam_timetables(course_name, exam_date, start_time);
alter table public.exam_timetables enable row level security;
drop policy if exists mggu_timetable_admin_all on public.exam_timetables;
create policy mggu_timetable_admin_all on public.exam_timetables
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_timetable_student_read on public.exam_timetables;
create policy mggu_timetable_student_read on public.exam_timetables
for select to authenticated using (
  status = 'published' and exists (
    select 1 from public.student_profiles s
    where s.user_id = auth.uid() and s.course_name = exam_timetables.course_name
  )
);
grant select, insert, update, delete on public.exam_timetables to authenticated;

create table if not exists public.exam_question_papers (
  id uuid primary key default gen_random_uuid(),
  paper_code text unique,
  paper_title text not null,
  examination_name text,
  course_name text not null,
  subject_name text not null,
  academic_session text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  total_marks numeric(10,2),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_questions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  question_text text not null,
  option_a text not null,
  option_b text not null,
  option_c text,
  option_d text,
  correct_option text not null check (correct_option in ('A','B','C','D')),
  marks numeric(8,2) not null default 1 check (marks > 0),
  question_order integer not null default 1
);
create table if not exists public.exam_answer_sheets (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete restrict,
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb,
  marks_obtained numeric(10,2),
  evaluated_by uuid references auth.users(id),
  evaluated_at timestamptz,
  status text not null default 'submitted' check (status in ('draft','submitted','evaluated','published')),
  submitted_at timestamptz not null default now(),
  unique (paper_id, student_profile_id)
);
alter table public.exam_question_papers enable row level security;
alter table public.exam_questions enable row level security;
alter table public.exam_answer_sheets enable row level security;
drop policy if exists mggu_question_papers_admin_all on public.exam_question_papers;
create policy mggu_question_papers_admin_all on public.exam_question_papers
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_questions_admin_all on public.exam_questions;
create policy mggu_questions_admin_all on public.exam_questions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_admin_all on public.exam_answer_sheets;
create policy mggu_answer_sheets_admin_all on public.exam_answer_sheets
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_student_read on public.exam_answer_sheets;
create policy mggu_answer_sheets_student_read on public.exam_answer_sheets
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.exam_question_papers, public.exam_questions, public.exam_answer_sheets to authenticated;

-- Student examination APIs: question keys are never exposed to student sessions.
create or replace function public.mggu_get_student_exam_papers()
returns table (id uuid, paper_title text, examination_name text, course_name text, subject_name text, academic_session text, duration_minutes integer, total_marks numeric)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select p.id,p.paper_title,p.examination_name,p.course_name,p.subject_name,p.academic_session,p.duration_minutes,p.total_marks
 from public.exam_question_papers p
 where p.status='published' and exists (
  select 1 from public.student_profiles s
  where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_get_student_exam_questions(p_paper_id uuid)
returns table (id uuid, question_text text, option_a text, option_b text, option_c text, option_d text, marks numeric, question_order integer)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select q.id,q.question_text,q.option_a,q.option_b,q.option_c,q.option_d,q.marks,q.question_order
 from public.exam_questions q join public.exam_question_papers p on p.id=q.paper_id
 where p.id=p_paper_id and p.status='published' and exists (
  select 1 from public.student_profiles s where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_submit_student_exam(p_paper_id uuid,p_answers jsonb)
returns uuid
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_student uuid;
 v_result uuid;
 v_key text;
 v_value jsonb;
begin
 if auth.uid() is null then
   raise exception 'Sign in required' using errcode='42501';
 end if;
 select s.id into v_student
 from public.student_profiles s
 join public.exam_question_papers p on p.course_name=s.course_name
 where s.user_id=auth.uid() and p.id=p_paper_id and p.status='published'
 limit 1;
 if v_student is null then raise exception 'No eligible student profile or published paper'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'object' then
   raise exception 'Answers must be a JSON object';
 end if;
 for v_key,v_value in select key,value from jsonb_each(p_answers) loop
   if v_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
     raise exception 'Invalid question identifier';
   end if;
   if jsonb_typeof(v_value) is distinct from 'string'
      or upper(v_value #>> '{}') not in ('A','B','C','D') then
     raise exception 'Each answer must be A, B, C or D';
   end if;
   if not exists (
     select 1 from public.exam_questions q
     where q.id=v_key::uuid and q.paper_id=p_paper_id
   ) then
     raise exception 'Answer contains a question not belonging to this paper';
   end if;
 end loop;
 insert into public.exam_answer_sheets(paper_id,student_profile_id,answers,status,submitted_at)
 values(p_paper_id,v_student,p_answers,'submitted',now())
 on conflict(paper_id,student_profile_id) do update
 set answers=excluded.answers,status='submitted',submitted_at=now(),
     marks_obtained=null,evaluated_by=null,evaluated_at=null
 where public.exam_answer_sheets.status='draft'
 returning id into v_result;
 if v_result is null then
   raise exception 'This examination has already been submitted';
 end if;
 return v_result;
end;
$function$;

revoke all on function public.mggu_get_student_exam_papers() from public;
revoke all on function public.mggu_get_student_exam_questions(uuid) from public;
revoke all on function public.mggu_submit_student_exam(uuid,jsonb) from public;
grant execute on function public.mggu_get_student_exam_papers() to authenticated;
grant execute on function public.mggu_get_student_exam_questions(uuid) to authenticated;
grant execute on function public.mggu_submit_student_exam(uuid,jsonb) to authenticated;





-- Examination paper distribution to approved centres.
create table if not exists public.exam_paper_distributions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  college_id uuid not null references public.colleges(id) on delete cascade,
  exam_date date,
  delivery_note text,
  status text not null default 'assigned' check (status in ('assigned','released','cancelled')),
  assigned_by uuid references auth.users(id),
  assigned_at timestamptz not null default now(),
  unique (paper_id, college_id)
);
alter table public.exam_paper_distributions enable row level security;
drop policy if exists mggu_exam_distribution_admin_all on public.exam_paper_distributions;
create policy mggu_exam_distribution_admin_all on public.exam_paper_distributions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_exam_distribution_centre_read on public.exam_paper_distributions;
create policy mggu_exam_distribution_centre_read on public.exam_paper_distributions
for select to authenticated using (exists (
 select 1 from public.colleges c where c.id=college_id and c.user_id=auth.uid() and c.status='active'
));
grant select, insert, update, delete on public.exam_paper_distributions to authenticated;

create sequence if not exists public.mggu_centre_code_seq start with 1;
create or replace function public.mggu_approve_college_application(
  p_application_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_app public.college_applications%rowtype;
  v_college public.colleges%rowtype;
  v_code text;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select * into v_app from public.college_applications
  where id = p_application_id for update;
  if not found then raise exception 'College application not found'; end if;
  if v_app.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;
  select * into v_college from public.colleges where application_id = p_application_id limit 1;
  if not found then
    v_code := 'MGGU-CENTRE-' || lpad(nextval('public.mggu_centre_code_seq')::text, 5, '0');
    insert into public.colleges (
      college_code, institution_name, institution_type, owner_name,
      mobile, email, address, district_state, application_id,
      status, approved_at, approved_by
    ) values (
      v_code, v_app.institution_name, v_app.institution_type, v_app.owner_name,
      v_app.mobile, v_app.email, v_app.address, v_app.district_state,
      v_app.id, 'active', now(), v_admin
    ) returning * into v_college;
  else
    update public.colleges set status='active', approved_at=now(), approved_by=v_admin,
      updated_at=now() where id=v_college.id returning * into v_college;
  end if;
  update public.college_applications set status='approved',
    admin_note=nullif(trim(coalesce(p_admin_note,'')),''),
    reviewed_at=now(), reviewed_by=v_admin
  where id=p_application_id;
  return jsonb_build_object('success',true,'application_id',p_application_id,
    'college_id',v_college.id,'college_code',v_college.college_code,
    'status',v_college.status,'user_linked',v_college.user_id is not null);
end;
$function$;
revoke all on function public.mggu_approve_college_application(uuid,text) from public;
grant execute on function public.mggu_approve_college_application(uuid,text) to authenticated;




create or replace function public.mggu_verify_college(p_reference text)
returns table (
  reference_no text,
  institution_name text,
  status text,
  district_state text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select a.application_no, a.institution_name, a.status, a.district_state
  from public.college_applications a
  where upper(a.application_no) = upper(trim(p_reference))
  union all
  select c.college_code, c.institution_name, c.status, c.district_state
  from public.colleges c
  where upper(c.college_code) = upper(trim(p_reference))
  limit 1;
$function$;
revoke all on function public.mggu_verify_college(text) from public;
grant execute on function public.mggu_verify_college(text) to anon, authenticated;



-- Allow approved centres to read only fee records assigned to their own centre.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (
 college_id is not null and exists (
  select 1 from public.colleges c
  where c.id=fee_invoices.college_id and c.user_id=auth.uid() and c.status='active'
 )
);
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
 select 1 from public.fee_invoices i join public.colleges c on c.id=i.college_id
 where i.id=fee_payments.invoice_id and c.user_id=auth.uid() and c.status='active'
));


-- Atomic fee payment recording: lock invoice, validate balance, insert receipt,
-- and update invoice status in one database transaction.
create or replace function public.mggu_record_fee_payment(
 p_invoice_id uuid,
 p_receipt_no text,
 p_amount_paid numeric,
 p_payment_date date,
 p_payment_method text,
 p_transaction_reference text default null,
 p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_invoice public.fee_invoices%rowtype;
 v_paid numeric(12,2);
 v_payment_id uuid;
 v_status text;
begin
 if auth.uid() is null or not public.mggu_is_admin() then
   raise exception 'Administrator access required' using errcode='42501';
 end if;
 if p_receipt_no is null or length(trim(p_receipt_no)) not between 5 and 80 then
   raise exception 'A valid receipt number is required';
 end if;
 if p_amount_paid is null or p_amount_paid<=0 then
   raise exception 'Payment amount must be greater than zero';
 end if;
 if p_payment_method not in ('cash','upi','bank_transfer','card','cheque','other') then
   raise exception 'Invalid payment method';
 end if;
 select * into v_invoice from public.fee_invoices
 where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if v_invoice.status='cancelled' then raise exception 'Cancelled invoices cannot receive payments'; end if;
 select coalesce(sum(amount_paid),0) into v_paid
 from public.fee_payments where invoice_id=p_invoice_id;
 if round(v_paid+p_amount_paid,2)>v_invoice.amount_due then
   raise exception 'Payment exceeds outstanding invoice balance';
 end if;
 insert into public.fee_payments(
   receipt_no,invoice_id,amount_paid,payment_date,payment_method,
   transaction_reference,received_by,notes
 ) values (
   trim(p_receipt_no),p_invoice_id,p_amount_paid,coalesce(p_payment_date,current_date),
   p_payment_method,nullif(trim(coalesce(p_transaction_reference,'')),''),
   auth.uid(),nullif(trim(coalesce(p_notes,'')),'')
 ) returning id into v_payment_id;
 v_status:=case when round(v_paid+p_amount_paid,2)>=v_invoice.amount_due then 'paid' else 'part_paid' end;
 update public.fee_invoices set status=v_status where id=p_invoice_id;
 return jsonb_build_object('success',true,'payment_id',v_payment_id,
   'receipt_no',trim(p_receipt_no),'status',v_status,
   'total_paid',round(v_paid+p_amount_paid,2),
   'balance',greatest(0,v_invoice.amount_due-(v_paid+p_amount_paid)));
end;
$function$;
revoke all on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) from public;
grant execute on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) to authenticated;



-- Bidirectional aliases satisfy legacy NOT NULL columns in pre-existing tables.
create or replace function public.mggu_sync_legacy_college_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.institution_name:=coalesce(nullif(new.institution_name,''),nullif(new.college_name,''));
 new.college_name:=coalesce(nullif(new.college_name,''),nullif(new.institution_name,''));
 new.owner_name:=coalesce(nullif(new.owner_name,''),nullif(new.contact_person,''));
 new.contact_person:=coalesce(nullif(new.contact_person,''),nullif(new.owner_name,''));
 new.mobile:=coalesce(nullif(new.mobile,''),nullif(new.phone,''));
 new.phone:=coalesce(nullif(new.phone,''),nullif(new.mobile,''));
 new.district_state:=coalesce(nullif(new.district_state,''),concat_ws(', ',nullif(new.city,''),nullif(new.state,'')));
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_college_fields_trg on public.colleges;
create trigger mggu_sync_legacy_college_fields_trg
before insert or update on public.colleges
for each row execute function public.mggu_sync_legacy_college_fields();

create or replace function public.mggu_sync_legacy_invoice_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.amount:=coalesce(new.amount,new.amount_due,0);
 new.amount_due:=coalesce(new.amount_due,new.amount,0);
 new.student_id:=coalesce(new.student_id,new.student_profile_id);
 new.student_profile_id:=coalesce(new.student_profile_id,new.student_id);
 new.description:=coalesce(nullif(new.description,''),nullif(new.fee_head,''));
 new.fee_head:=coalesce(nullif(new.fee_head,''),nullif(new.description,''),'Legacy fee');
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_invoice_fields_trg on public.fee_invoices;
create trigger mggu_sync_legacy_invoice_fields_trg
before insert or update on public.fee_invoices
for each row execute function public.mggu_sync_legacy_invoice_fields();

-- Repair legacy SECURITY DEFINER functions already present in this project.
-- These functions were identified by the pre-migration audit with search_path=public.
-- Put pg_catalog first before the final security verification.
alter function public.mggu_handle_new_user()
  set search_path = pg_catalog, public;
alter function public.mggu_is_college()
  set search_path = pg_catalog, public;

-- Fail closed if required module tables are missing RLS or privileged functions
-- were created without a controlled pg_catalog-first search_path.
do $mggu_verify$
declare
  v_unprotected text;
  v_unsafe_functions text;
begin
  select string_agg(c.relname, ', ' order by c.relname)
    into v_unprotected
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname = any(array[
      'registration_records','registration_renewal_history','registration_certificate_requests',
      'student_academic_records','student_document_requests','student_exam_results',
      'exam_hall_tickets','issued_documents','college_applications','colleges',
      'fee_invoices','fee_payments','exam_timetables','exam_question_papers',
      'exam_questions','exam_answer_sheets','exam_paper_distributions'
    ])
    and not c.relrowsecurity;
  if v_unprotected is not null then
    raise exception 'RLS is not enabled on required tables: %', v_unprotected;
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname)
    into v_unsafe_functions
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'mggu_%'
    and p.prosecdef
    and not exists (
      select 1 from unnest(coalesce(p.proconfig, array[]::text[])) cfg
      where cfg like 'search_path=pg_catalog%'
    );
  if v_unsafe_functions is not null then
    raise exception 'SECURITY DEFINER functions missing a pg_catalog-first search_path: %', v_unsafe_functions;
  end if;

  if exists (select 1 from public.issued_documents where status='revoked') then
    raise exception 'Legacy issued_documents status values were not normalized';
  end if;
end
$mggu_verify$;


-- Securely link a pre-created Auth account to an approved centre.
-- Auth account creation stays in Supabase Auth; no service-role key is exposed to the browser.
create or replace function public.mggu_link_college_user(
  p_college_id uuid,
  p_email text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_user_id uuid;
  v_college public.colleges%rowtype;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  if nullif(trim(coalesce(p_email,'')), '') is null then
    raise exception 'Enter the centre login email address';
  end if;

  select * into v_college
  from public.colleges
  where id = p_college_id
  for update;
  if not found then raise exception 'Centre record not found'; end if;
  if v_college.status <> 'active' then
    raise exception 'Only an approved active centre can be linked';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  order by u.created_at desc
  limit 1;
  if v_user_id is null then
    raise exception 'No Supabase Auth account found for this email. Create the centre login first.';
  end if;

  if exists (
    select 1 from public.student_profiles s where s.user_id = v_user_id
  ) then
    raise exception 'This account is already linked to a student profile. Create a separate centre login.';
  end if;

  if exists (
    select 1 from public.colleges c
    where c.user_id = v_user_id and c.id <> p_college_id
  ) then
    raise exception 'This account is already linked to another centre.';
  end if;

  if v_college.user_id is not null and v_college.user_id <> v_user_id then
    raise exception 'This centre is already linked to another login. Contact the administrator before changing it.';
  end if;

  update public.profiles
  set role = 'college',
      full_name = coalesce(nullif(full_name,''), v_college.owner_name),
      updated_at = now()
  where user_id = v_user_id;

  if not found then
    raise exception 'Auth account profile is missing. Recreate the account or contact support.';
  end if;

  update public.colleges
  set user_id = v_user_id, updated_at = now()
  where id = p_college_id;

  return jsonb_build_object(
    'success', true,
    'college_id', p_college_id,
    'college_code', v_college.college_code,
    'user_linked', true
  );
end;
$function$;

revoke all on function public.mggu_link_college_user(uuid,text) from public;
grant execute on function public.mggu_link_college_user(uuid,text) to authenticated;



-- Contact enquiry inbox: public may submit; only administrators may read or update.
alter table public.contact_messages enable row level security;
drop policy if exists mggu_contacts_public_insert on public.contact_messages;
create policy mggu_contacts_public_insert on public.contact_messages
for insert to anon, authenticated with check (
  length(trim(full_name)) between 2 and 160
  and length(trim(message)) between 2 and 5000
);
drop policy if exists mggu_contacts_admin_all on public.contact_messages;
create policy mggu_contacts_admin_all on public.contact_messages
for all to authenticated using (public.mggu_is_admin())
with check (public.mggu_is_admin());
grant insert on public.contact_messages to anon, authenticated;
grant select, update on public.contact_messages to authenticated;


commit;
, '\\1'), '')::bigint)
    into v_student_max
  from public.student_profiles
  where student_no ~ '-[0-9]{6}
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
  -- Never attach an Admin or College login to a student record.
  if v_linked_user_id is not null and not exists (
    select 1 from public.profiles p
    where p.user_id = v_linked_user_id and lower(p.role) = 'student'
  ) then
    v_linked_user_id := null;
  end if;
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
    v_student_no := 'MGGV-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGV-' || to_char(current_date, 'YYYY') || '-' ||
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
-- Legacy issued-document compatibility must precede SQL verification function creation.
alter table public.issued_documents
  add column if not exists student_profile_id uuid,
  add column if not exists student_name text,
  add column if not exists course_name text,
  add column if not exists passing_year integer,
  add column if not exists issue_date date,
  add column if not exists remarks text,
  add column if not exists issued_by uuid references auth.users(id);

-- Normalize the legacy status vocabulary before applying the current workflow constraint.
-- Older installations used 'revoked'; the current portal uses 'cancelled'.
do $mggu$
declare v_constraint record;
begin
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.issued_documents'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.issued_documents drop constraint %I', v_constraint.conname);
  end loop;
end
$mggu$;
update public.issued_documents set status='cancelled' where status='revoked';
alter table public.issued_documents
  add constraint mggu_issued_documents_status_check
  check (status in ('draft','issued','cancelled'));
update public.issued_documents d
set student_profile_id=coalesce(d.student_profile_id,d.student_id),
    student_name=coalesce(nullif(d.student_name,''),s.full_name,'Legacy student'),
    course_name=coalesce(nullif(d.course_name,''),s.course_name,'Not specified'),
    issue_date=coalesce(d.issue_date,d.issued_at::date,current_date),
    issued_by=coalesce(d.issued_by,d.created_by)
from public.student_profiles s where s.id=d.student_id;
update public.issued_documents
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    issue_date=coalesce(issue_date,issued_at::date,current_date);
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




-- ============================================================
-- MGGU COLLEGE / FRANCHISE CENTRES
-- Applications are public-submittable; only University admins approve.
-- Centre users must be provisioned in Supabase Auth and assigned role='college'
-- by an administrator before they can sign in to the centre portal.
-- ============================================================
create table if not exists public.college_applications (
  id uuid primary key default gen_random_uuid(),
  application_no text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text not null,
  mobile text not null,
  email text,
  address text not null,
  district_state text not null,
  proposed_courses text,
  legal_document_reference text,
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','needs_correction')),
  admin_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);
create index if not exists mggu_college_applications_status_idx
  on public.college_applications(status, submitted_at desc);

create table if not exists public.colleges (
  id uuid primary key default gen_random_uuid(),
  college_code text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text,
  mobile text,
  email text,
  address text,
  district_state text,
  user_id uuid unique references auth.users(id) on delete set null,
  application_id uuid unique references public.college_applications(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  approved_at timestamptz,
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Legacy college compatibility: keep old labels and preserve records.
alter table public.colleges
  add column if not exists institution_name text,
  add column if not exists institution_type text,
  add column if not exists owner_name text,
  add column if not exists mobile text,
  add column if not exists district_state text,
  add column if not exists application_id uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by uuid,
  add column if not exists updated_at timestamptz not null default now();
alter table public.colleges drop constraint if exists colleges_status_check;
update public.colleges
set institution_name=coalesce(nullif(institution_name,''),nullif(college_name,''),'Legacy centre'),
    owner_name=coalesce(nullif(owner_name,''),nullif(contact_person,''),'Not recorded'),
    mobile=coalesce(nullif(mobile,''),phone),
    district_state=coalesce(nullif(district_state,''),concat_ws(', ',nullif(city,''),nullif(state,''))),
    college_code=coalesce(nullif(college_code,''),'MGGU-LEGACY-'||upper(substr(replace(id::text,'-',''),1,8))),
    status=case status when 'approved' then 'active' when 'rejected' then 'closed' else status end;
alter table public.colleges add constraint colleges_status_check
 check(status in ('pending','active','suspended','closed'));
create index if not exists mggu_colleges_status_idx on public.colleges(status, institution_name);
alter table public.college_applications enable row level security;
alter table public.colleges enable row level security;
drop policy if exists mggu_college_applications_public_insert on public.college_applications;
create policy mggu_college_applications_public_insert on public.college_applications
for insert to anon, authenticated with check (
  length(trim(institution_name)) between 2 and 180
  and length(trim(owner_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and length(trim(address)) between 5 and 500
  and length(trim(district_state)) between 2 and 180
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_college_applications_admin_all on public.college_applications;
create policy mggu_college_applications_admin_all on public.college_applications
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_admin_all on public.colleges;
create policy mggu_colleges_admin_all on public.colleges
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_centre_read on public.colleges;
create policy mggu_colleges_centre_read on public.colleges
for select to authenticated using (user_id = auth.uid() and status = 'active');
grant insert on public.college_applications to anon, authenticated;
grant select, update on public.college_applications to authenticated;
grant select, insert, update, delete on public.colleges to authenticated;

-- Fee ledger: invoices and recorded receipts. Payment gateway is deliberately not
-- simulated; online gateway integration requires provider credentials/webhooks later.
create table if not exists public.fee_invoices (
  id uuid primary key default gen_random_uuid(),
  invoice_no text not null unique,
  student_profile_id uuid references public.student_profiles(id) on delete set null,
  college_id uuid references public.colleges(id) on delete set null,
  student_name text not null,
  roll_no text,
  course_name text not null,
  academic_session text,
  fee_head text not null,
  amount_due numeric(12,2) not null check (amount_due >= 0),
  due_date date,
  status text not null default 'unpaid' check (status in ('unpaid','part_paid','paid','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
-- Legacy invoice compatibility: retain amount/student_id/application_id.
alter table public.fee_invoices
  add column if not exists student_profile_id uuid,
  add column if not exists college_id uuid,
  add column if not exists student_name text,
  add column if not exists roll_no text,
  add column if not exists course_name text,
  add column if not exists academic_session text,
  add column if not exists fee_head text,
  add column if not exists amount_due numeric(12,2),
  add column if not exists created_by uuid;
update public.fee_invoices i
set student_profile_id=coalesce(i.student_profile_id,i.student_id),
    student_name=coalesce(nullif(i.student_name,''),s.full_name,'Legacy student'),
    roll_no=coalesce(i.roll_no,s.roll_no),
    course_name=coalesce(nullif(i.course_name,''),s.course_name,'Not specified'),
    fee_head=coalesce(nullif(i.fee_head,''),nullif(i.description,''),'Legacy fee'),
    amount_due=coalesce(i.amount_due,i.amount,0),
    status=case i.status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else i.status end
from public.student_profiles s where s.id=i.student_id;
update public.fee_invoices
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    fee_head=coalesce(nullif(fee_head,''),nullif(description,''),'Legacy fee'),
    amount_due=coalesce(amount_due,amount,0),
    status=case status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else status end;
alter table public.fee_invoices alter column student_name set not null;
alter table public.fee_invoices alter column course_name set not null;
alter table public.fee_invoices alter column fee_head set not null;
alter table public.fee_invoices alter column amount_due set not null;
alter table public.fee_invoices drop constraint if exists fee_invoices_status_check;
alter table public.fee_invoices add constraint fee_invoices_status_check
 check(status in ('unpaid','part_paid','paid','cancelled'));
create index if not exists mggu_fee_invoice_student_profile_idx
 on public.fee_invoices(student_profile_id,created_at desc);
DO $mggu$
begin
 if not exists (select 1 from pg_constraint where conname='mggu_fee_invoice_student_profile_fk') then
  alter table public.fee_invoices add constraint mggu_fee_invoice_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete set null;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_issued_document_student_profile_fk') then
  alter table public.issued_documents add constraint mggu_issued_document_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete restrict;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_colleges_application_fk') then
  alter table public.colleges add constraint mggu_colleges_application_fk
   foreign key(application_id) references public.college_applications(id) on delete set null;
 end if;
end
$mggu$;

create table if not exists public.fee_payments (
  id uuid primary key default gen_random_uuid(),
  receipt_no text not null unique,
  invoice_id uuid not null references public.fee_invoices(id) on delete restrict,
  amount_paid numeric(12,2) not null check (amount_paid > 0),
  payment_date date not null default current_date,
  payment_method text not null check (payment_method in ('cash','upi','bank_transfer','card','cheque','other')),
  transaction_reference text,
  received_by uuid references auth.users(id),
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists mggu_fee_invoice_student_idx on public.fee_invoices(student_profile_id, created_at desc);
create index if not exists mggu_fee_invoice_college_idx on public.fee_invoices(college_id, created_at desc);
create index if not exists mggu_fee_payment_invoice_idx on public.fee_payments(invoice_id, payment_date desc);
alter table public.fee_invoices enable row level security;
alter table public.fee_payments enable row level security;
drop policy if exists mggu_fee_invoices_admin_all on public.fee_invoices;
create policy mggu_fee_invoices_admin_all on public.fee_invoices
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_payments_admin_all on public.fee_payments;
create policy mggu_fee_payments_admin_all on public.fee_payments
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_invoices_student_read on public.fee_invoices;
create policy mggu_fee_invoices_student_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
drop policy if exists mggu_fee_payments_student_read on public.fee_payments;
create policy mggu_fee_payments_student_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.student_profiles s
    on s.id = i.student_profile_id
  where i.id = invoice_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.fee_invoices, public.fee_payments to authenticated;

-- Centre users can submit admission applications only for their own active centre.
drop policy if exists mggu_admissions_centre_insert on public.admission_applications;
create policy mggu_admissions_centre_insert on public.admission_applications
for insert to authenticated with check (
  college_id is not null
  and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_admissions_centre_read on public.admission_applications;
create policy mggu_admissions_centre_read on public.admission_applications
for select to authenticated using (
  college_id is not null and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
);


-- College staff can view centre-specific records only after centre profile is linked.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.colleges c
  where c.id = college_id and c.user_id = auth.uid() and c.status = 'active'
));
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.colleges c on c.id = i.college_id
  where i.id = invoice_id and c.user_id = auth.uid() and c.status = 'active'
));

-- Examination timetable, paper bank, MCQ questions and submitted answer sheets.
create table if not exists public.exam_timetables (
  id uuid primary key default gen_random_uuid(),
  examination_name text not null,
  academic_session text,
  course_name text not null,
  semester_or_year text,
  subject_name text not null,
  paper_code text,
  exam_date date not null,
  start_time time not null,
  end_time time not null,
  exam_centre text,
  status text not null default 'draft' check (status in ('draft','published','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  constraint mggu_timetable_time_order check (end_time > start_time)
);
create index if not exists mggu_timetable_course_date_idx
  on public.exam_timetables(course_name, exam_date, start_time);
alter table public.exam_timetables enable row level security;
drop policy if exists mggu_timetable_admin_all on public.exam_timetables;
create policy mggu_timetable_admin_all on public.exam_timetables
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_timetable_student_read on public.exam_timetables;
create policy mggu_timetable_student_read on public.exam_timetables
for select to authenticated using (
  status = 'published' and exists (
    select 1 from public.student_profiles s
    where s.user_id = auth.uid() and s.course_name = exam_timetables.course_name
  )
);
grant select, insert, update, delete on public.exam_timetables to authenticated;

create table if not exists public.exam_question_papers (
  id uuid primary key default gen_random_uuid(),
  paper_code text unique,
  paper_title text not null,
  examination_name text,
  course_name text not null,
  subject_name text not null,
  academic_session text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  total_marks numeric(10,2),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_questions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  question_text text not null,
  option_a text not null,
  option_b text not null,
  option_c text,
  option_d text,
  correct_option text not null check (correct_option in ('A','B','C','D')),
  marks numeric(8,2) not null default 1 check (marks > 0),
  question_order integer not null default 1
);
create table if not exists public.exam_answer_sheets (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete restrict,
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb,
  marks_obtained numeric(10,2),
  evaluated_by uuid references auth.users(id),
  evaluated_at timestamptz,
  status text not null default 'submitted' check (status in ('draft','submitted','evaluated','published')),
  submitted_at timestamptz not null default now(),
  unique (paper_id, student_profile_id)
);
alter table public.exam_question_papers enable row level security;
alter table public.exam_questions enable row level security;
alter table public.exam_answer_sheets enable row level security;
drop policy if exists mggu_question_papers_admin_all on public.exam_question_papers;
create policy mggu_question_papers_admin_all on public.exam_question_papers
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_questions_admin_all on public.exam_questions;
create policy mggu_questions_admin_all on public.exam_questions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_admin_all on public.exam_answer_sheets;
create policy mggu_answer_sheets_admin_all on public.exam_answer_sheets
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_student_read on public.exam_answer_sheets;
create policy mggu_answer_sheets_student_read on public.exam_answer_sheets
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.exam_question_papers, public.exam_questions, public.exam_answer_sheets to authenticated;

-- Student examination APIs: question keys are never exposed to student sessions.
create or replace function public.mggu_get_student_exam_papers()
returns table (id uuid, paper_title text, examination_name text, course_name text, subject_name text, academic_session text, duration_minutes integer, total_marks numeric)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select p.id,p.paper_title,p.examination_name,p.course_name,p.subject_name,p.academic_session,p.duration_minutes,p.total_marks
 from public.exam_question_papers p
 where p.status='published' and exists (
  select 1 from public.student_profiles s
  where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_get_student_exam_questions(p_paper_id uuid)
returns table (id uuid, question_text text, option_a text, option_b text, option_c text, option_d text, marks numeric, question_order integer)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select q.id,q.question_text,q.option_a,q.option_b,q.option_c,q.option_d,q.marks,q.question_order
 from public.exam_questions q join public.exam_question_papers p on p.id=q.paper_id
 where p.id=p_paper_id and p.status='published' and exists (
  select 1 from public.student_profiles s where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_submit_student_exam(p_paper_id uuid,p_answers jsonb)
returns uuid
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_student uuid;
 v_result uuid;
 v_key text;
 v_value jsonb;
begin
 if auth.uid() is null then
   raise exception 'Sign in required' using errcode='42501';
 end if;
 select s.id into v_student
 from public.student_profiles s
 join public.exam_question_papers p on p.course_name=s.course_name
 where s.user_id=auth.uid() and p.id=p_paper_id and p.status='published'
 limit 1;
 if v_student is null then raise exception 'No eligible student profile or published paper'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'object' then
   raise exception 'Answers must be a JSON object';
 end if;
 for v_key,v_value in select key,value from jsonb_each(p_answers) loop
   if v_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
     raise exception 'Invalid question identifier';
   end if;
   if jsonb_typeof(v_value) is distinct from 'string'
      or upper(v_value #>> '{}') not in ('A','B','C','D') then
     raise exception 'Each answer must be A, B, C or D';
   end if;
   if not exists (
     select 1 from public.exam_questions q
     where q.id=v_key::uuid and q.paper_id=p_paper_id
   ) then
     raise exception 'Answer contains a question not belonging to this paper';
   end if;
 end loop;
 insert into public.exam_answer_sheets(paper_id,student_profile_id,answers,status,submitted_at)
 values(p_paper_id,v_student,p_answers,'submitted',now())
 on conflict(paper_id,student_profile_id) do update
 set answers=excluded.answers,status='submitted',submitted_at=now(),
     marks_obtained=null,evaluated_by=null,evaluated_at=null
 where public.exam_answer_sheets.status='draft'
 returning id into v_result;
 if v_result is null then
   raise exception 'This examination has already been submitted';
 end if;
 return v_result;
end;
$function$;

revoke all on function public.mggu_get_student_exam_papers() from public;
revoke all on function public.mggu_get_student_exam_questions(uuid) from public;
revoke all on function public.mggu_submit_student_exam(uuid,jsonb) from public;
grant execute on function public.mggu_get_student_exam_papers() to authenticated;
grant execute on function public.mggu_get_student_exam_questions(uuid) to authenticated;
grant execute on function public.mggu_submit_student_exam(uuid,jsonb) to authenticated;





-- Examination paper distribution to approved centres.
create table if not exists public.exam_paper_distributions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  college_id uuid not null references public.colleges(id) on delete cascade,
  exam_date date,
  delivery_note text,
  status text not null default 'assigned' check (status in ('assigned','released','cancelled')),
  assigned_by uuid references auth.users(id),
  assigned_at timestamptz not null default now(),
  unique (paper_id, college_id)
);
alter table public.exam_paper_distributions enable row level security;
drop policy if exists mggu_exam_distribution_admin_all on public.exam_paper_distributions;
create policy mggu_exam_distribution_admin_all on public.exam_paper_distributions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_exam_distribution_centre_read on public.exam_paper_distributions;
create policy mggu_exam_distribution_centre_read on public.exam_paper_distributions
for select to authenticated using (exists (
 select 1 from public.colleges c where c.id=college_id and c.user_id=auth.uid() and c.status='active'
));
grant select, insert, update, delete on public.exam_paper_distributions to authenticated;

create sequence if not exists public.mggu_centre_code_seq start with 1;
create or replace function public.mggu_approve_college_application(
  p_application_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_app public.college_applications%rowtype;
  v_college public.colleges%rowtype;
  v_code text;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select * into v_app from public.college_applications
  where id = p_application_id for update;
  if not found then raise exception 'College application not found'; end if;
  if v_app.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;
  select * into v_college from public.colleges where application_id = p_application_id limit 1;
  if not found then
    v_code := 'MGGU-CENTRE-' || lpad(nextval('public.mggu_centre_code_seq')::text, 5, '0');
    insert into public.colleges (
      college_code, institution_name, institution_type, owner_name,
      mobile, email, address, district_state, application_id,
      status, approved_at, approved_by
    ) values (
      v_code, v_app.institution_name, v_app.institution_type, v_app.owner_name,
      v_app.mobile, v_app.email, v_app.address, v_app.district_state,
      v_app.id, 'active', now(), v_admin
    ) returning * into v_college;
  else
    update public.colleges set status='active', approved_at=now(), approved_by=v_admin,
      updated_at=now() where id=v_college.id returning * into v_college;
  end if;
  update public.college_applications set status='approved',
    admin_note=nullif(trim(coalesce(p_admin_note,'')),''),
    reviewed_at=now(), reviewed_by=v_admin
  where id=p_application_id;
  return jsonb_build_object('success',true,'application_id',p_application_id,
    'college_id',v_college.id,'college_code',v_college.college_code,
    'status',v_college.status,'user_linked',v_college.user_id is not null);
end;
$function$;
revoke all on function public.mggu_approve_college_application(uuid,text) from public;
grant execute on function public.mggu_approve_college_application(uuid,text) to authenticated;




create or replace function public.mggu_verify_college(p_reference text)
returns table (
  reference_no text,
  institution_name text,
  status text,
  district_state text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select a.application_no, a.institution_name, a.status, a.district_state
  from public.college_applications a
  where upper(a.application_no) = upper(trim(p_reference))
  union all
  select c.college_code, c.institution_name, c.status, c.district_state
  from public.colleges c
  where upper(c.college_code) = upper(trim(p_reference))
  limit 1;
$function$;
revoke all on function public.mggu_verify_college(text) from public;
grant execute on function public.mggu_verify_college(text) to anon, authenticated;



-- Allow approved centres to read only fee records assigned to their own centre.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (
 college_id is not null and exists (
  select 1 from public.colleges c
  where c.id=fee_invoices.college_id and c.user_id=auth.uid() and c.status='active'
 )
);
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
 select 1 from public.fee_invoices i join public.colleges c on c.id=i.college_id
 where i.id=fee_payments.invoice_id and c.user_id=auth.uid() and c.status='active'
));


-- Atomic fee payment recording: lock invoice, validate balance, insert receipt,
-- and update invoice status in one database transaction.
create or replace function public.mggu_record_fee_payment(
 p_invoice_id uuid,
 p_receipt_no text,
 p_amount_paid numeric,
 p_payment_date date,
 p_payment_method text,
 p_transaction_reference text default null,
 p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_invoice public.fee_invoices%rowtype;
 v_paid numeric(12,2);
 v_payment_id uuid;
 v_status text;
begin
 if auth.uid() is null or not public.mggu_is_admin() then
   raise exception 'Administrator access required' using errcode='42501';
 end if;
 if p_receipt_no is null or length(trim(p_receipt_no)) not between 5 and 80 then
   raise exception 'A valid receipt number is required';
 end if;
 if p_amount_paid is null or p_amount_paid<=0 then
   raise exception 'Payment amount must be greater than zero';
 end if;
 if p_payment_method not in ('cash','upi','bank_transfer','card','cheque','other') then
   raise exception 'Invalid payment method';
 end if;
 select * into v_invoice from public.fee_invoices
 where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if v_invoice.status='cancelled' then raise exception 'Cancelled invoices cannot receive payments'; end if;
 select coalesce(sum(amount_paid),0) into v_paid
 from public.fee_payments where invoice_id=p_invoice_id;
 if round(v_paid+p_amount_paid,2)>v_invoice.amount_due then
   raise exception 'Payment exceeds outstanding invoice balance';
 end if;
 insert into public.fee_payments(
   receipt_no,invoice_id,amount_paid,payment_date,payment_method,
   transaction_reference,received_by,notes
 ) values (
   trim(p_receipt_no),p_invoice_id,p_amount_paid,coalesce(p_payment_date,current_date),
   p_payment_method,nullif(trim(coalesce(p_transaction_reference,'')),''),
   auth.uid(),nullif(trim(coalesce(p_notes,'')),'')
 ) returning id into v_payment_id;
 v_status:=case when round(v_paid+p_amount_paid,2)>=v_invoice.amount_due then 'paid' else 'part_paid' end;
 update public.fee_invoices set status=v_status where id=p_invoice_id;
 return jsonb_build_object('success',true,'payment_id',v_payment_id,
   'receipt_no',trim(p_receipt_no),'status',v_status,
   'total_paid',round(v_paid+p_amount_paid,2),
   'balance',greatest(0,v_invoice.amount_due-(v_paid+p_amount_paid)));
end;
$function$;
revoke all on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) from public;
grant execute on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) to authenticated;



-- Bidirectional aliases satisfy legacy NOT NULL columns in pre-existing tables.
create or replace function public.mggu_sync_legacy_college_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.institution_name:=coalesce(nullif(new.institution_name,''),nullif(new.college_name,''));
 new.college_name:=coalesce(nullif(new.college_name,''),nullif(new.institution_name,''));
 new.owner_name:=coalesce(nullif(new.owner_name,''),nullif(new.contact_person,''));
 new.contact_person:=coalesce(nullif(new.contact_person,''),nullif(new.owner_name,''));
 new.mobile:=coalesce(nullif(new.mobile,''),nullif(new.phone,''));
 new.phone:=coalesce(nullif(new.phone,''),nullif(new.mobile,''));
 new.district_state:=coalesce(nullif(new.district_state,''),concat_ws(', ',nullif(new.city,''),nullif(new.state,'')));
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_college_fields_trg on public.colleges;
create trigger mggu_sync_legacy_college_fields_trg
before insert or update on public.colleges
for each row execute function public.mggu_sync_legacy_college_fields();

create or replace function public.mggu_sync_legacy_invoice_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.amount:=coalesce(new.amount,new.amount_due,0);
 new.amount_due:=coalesce(new.amount_due,new.amount,0);
 new.student_id:=coalesce(new.student_id,new.student_profile_id);
 new.student_profile_id:=coalesce(new.student_profile_id,new.student_id);
 new.description:=coalesce(nullif(new.description,''),nullif(new.fee_head,''));
 new.fee_head:=coalesce(nullif(new.fee_head,''),nullif(new.description,''),'Legacy fee');
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_invoice_fields_trg on public.fee_invoices;
create trigger mggu_sync_legacy_invoice_fields_trg
before insert or update on public.fee_invoices
for each row execute function public.mggu_sync_legacy_invoice_fields();

-- Repair legacy SECURITY DEFINER functions already present in this project.
-- These functions were identified by the pre-migration audit with search_path=public.
-- Put pg_catalog first before the final security verification.
alter function public.mggu_handle_new_user()
  set search_path = pg_catalog, public;
alter function public.mggu_is_college()
  set search_path = pg_catalog, public;

-- Fail closed if required module tables are missing RLS or privileged functions
-- were created without a controlled pg_catalog-first search_path.
do $mggu_verify$
declare
  v_unprotected text;
  v_unsafe_functions text;
begin
  select string_agg(c.relname, ', ' order by c.relname)
    into v_unprotected
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname = any(array[
      'registration_records','registration_renewal_history','registration_certificate_requests',
      'student_academic_records','student_document_requests','student_exam_results',
      'exam_hall_tickets','issued_documents','college_applications','colleges',
      'fee_invoices','fee_payments','exam_timetables','exam_question_papers',
      'exam_questions','exam_answer_sheets','exam_paper_distributions'
    ])
    and not c.relrowsecurity;
  if v_unprotected is not null then
    raise exception 'RLS is not enabled on required tables: %', v_unprotected;
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname)
    into v_unsafe_functions
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'mggu_%'
    and p.prosecdef
    and not exists (
      select 1 from unnest(coalesce(p.proconfig, array[]::text[])) cfg
      where cfg like 'search_path=pg_catalog%'
    );
  if v_unsafe_functions is not null then
    raise exception 'SECURITY DEFINER functions missing a pg_catalog-first search_path: %', v_unsafe_functions;
  end if;

  if exists (select 1 from public.issued_documents where status='revoked') then
    raise exception 'Legacy issued_documents status values were not normalized';
  end if;
end
$mggu_verify$;


-- Securely link a pre-created Auth account to an approved centre.
-- Auth account creation stays in Supabase Auth; no service-role key is exposed to the browser.
create or replace function public.mggu_link_college_user(
  p_college_id uuid,
  p_email text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_user_id uuid;
  v_college public.colleges%rowtype;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  if nullif(trim(coalesce(p_email,'')), '') is null then
    raise exception 'Enter the centre login email address';
  end if;

  select * into v_college
  from public.colleges
  where id = p_college_id
  for update;
  if not found then raise exception 'Centre record not found'; end if;
  if v_college.status <> 'active' then
    raise exception 'Only an approved active centre can be linked';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  order by u.created_at desc
  limit 1;
  if v_user_id is null then
    raise exception 'No Supabase Auth account found for this email. Create the centre login first.';
  end if;

  if exists (
    select 1 from public.student_profiles s where s.user_id = v_user_id
  ) then
    raise exception 'This account is already linked to a student profile. Create a separate centre login.';
  end if;

  if exists (
    select 1 from public.colleges c
    where c.user_id = v_user_id and c.id <> p_college_id
  ) then
    raise exception 'This account is already linked to another centre.';
  end if;

  if v_college.user_id is not null and v_college.user_id <> v_user_id then
    raise exception 'This centre is already linked to another login. Contact the administrator before changing it.';
  end if;

  update public.profiles
  set role = 'college',
      full_name = coalesce(nullif(full_name,''), v_college.owner_name),
      updated_at = now()
  where user_id = v_user_id;

  if not found then
    raise exception 'Auth account profile is missing. Recreate the account or contact support.';
  end if;

  update public.colleges
  set user_id = v_user_id, updated_at = now()
  where id = p_college_id;

  return jsonb_build_object(
    'success', true,
    'college_id', p_college_id,
    'college_code', v_college.college_code,
    'user_linked', true
  );
end;
$function$;

revoke all on function public.mggu_link_college_user(uuid,text) from public;
grant execute on function public.mggu_link_college_user(uuid,text) to authenticated;



-- Contact enquiry inbox: public may submit; only administrators may read or update.
alter table public.contact_messages enable row level security;
drop policy if exists mggu_contacts_public_insert on public.contact_messages;
create policy mggu_contacts_public_insert on public.contact_messages
for insert to anon, authenticated with check (
  length(trim(full_name)) between 2 and 160
  and length(trim(message)) between 2 and 5000
);
drop policy if exists mggu_contacts_admin_all on public.contact_messages;
create policy mggu_contacts_admin_all on public.contact_messages
for all to authenticated using (public.mggu_is_admin())
with check (public.mggu_is_admin());
grant insert on public.contact_messages to anon, authenticated;
grant select, update on public.contact_messages to authenticated;


commit;
;
  select max(nullif(regexp_replace(roll_no, '^.*-([0-9]{6})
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
  -- Never attach an Admin or College login to a student record.
  if v_linked_user_id is not null and not exists (
    select 1 from public.profiles p
    where p.user_id = v_linked_user_id and lower(p.role) = 'student'
  ) then
    v_linked_user_id := null;
  end if;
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
    v_student_no := 'MGGV-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGV-' || to_char(current_date, 'YYYY') || '-' ||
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
-- Legacy issued-document compatibility must precede SQL verification function creation.
alter table public.issued_documents
  add column if not exists student_profile_id uuid,
  add column if not exists student_name text,
  add column if not exists course_name text,
  add column if not exists passing_year integer,
  add column if not exists issue_date date,
  add column if not exists remarks text,
  add column if not exists issued_by uuid references auth.users(id);

-- Normalize the legacy status vocabulary before applying the current workflow constraint.
-- Older installations used 'revoked'; the current portal uses 'cancelled'.
do $mggu$
declare v_constraint record;
begin
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.issued_documents'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.issued_documents drop constraint %I', v_constraint.conname);
  end loop;
end
$mggu$;
update public.issued_documents set status='cancelled' where status='revoked';
alter table public.issued_documents
  add constraint mggu_issued_documents_status_check
  check (status in ('draft','issued','cancelled'));
update public.issued_documents d
set student_profile_id=coalesce(d.student_profile_id,d.student_id),
    student_name=coalesce(nullif(d.student_name,''),s.full_name,'Legacy student'),
    course_name=coalesce(nullif(d.course_name,''),s.course_name,'Not specified'),
    issue_date=coalesce(d.issue_date,d.issued_at::date,current_date),
    issued_by=coalesce(d.issued_by,d.created_by)
from public.student_profiles s where s.id=d.student_id;
update public.issued_documents
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    issue_date=coalesce(issue_date,issued_at::date,current_date);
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




-- ============================================================
-- MGGU COLLEGE / FRANCHISE CENTRES
-- Applications are public-submittable; only University admins approve.
-- Centre users must be provisioned in Supabase Auth and assigned role='college'
-- by an administrator before they can sign in to the centre portal.
-- ============================================================
create table if not exists public.college_applications (
  id uuid primary key default gen_random_uuid(),
  application_no text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text not null,
  mobile text not null,
  email text,
  address text not null,
  district_state text not null,
  proposed_courses text,
  legal_document_reference text,
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','needs_correction')),
  admin_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);
create index if not exists mggu_college_applications_status_idx
  on public.college_applications(status, submitted_at desc);

create table if not exists public.colleges (
  id uuid primary key default gen_random_uuid(),
  college_code text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text,
  mobile text,
  email text,
  address text,
  district_state text,
  user_id uuid unique references auth.users(id) on delete set null,
  application_id uuid unique references public.college_applications(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  approved_at timestamptz,
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Legacy college compatibility: keep old labels and preserve records.
alter table public.colleges
  add column if not exists institution_name text,
  add column if not exists institution_type text,
  add column if not exists owner_name text,
  add column if not exists mobile text,
  add column if not exists district_state text,
  add column if not exists application_id uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by uuid,
  add column if not exists updated_at timestamptz not null default now();
alter table public.colleges drop constraint if exists colleges_status_check;
update public.colleges
set institution_name=coalesce(nullif(institution_name,''),nullif(college_name,''),'Legacy centre'),
    owner_name=coalesce(nullif(owner_name,''),nullif(contact_person,''),'Not recorded'),
    mobile=coalesce(nullif(mobile,''),phone),
    district_state=coalesce(nullif(district_state,''),concat_ws(', ',nullif(city,''),nullif(state,''))),
    college_code=coalesce(nullif(college_code,''),'MGGU-LEGACY-'||upper(substr(replace(id::text,'-',''),1,8))),
    status=case status when 'approved' then 'active' when 'rejected' then 'closed' else status end;
alter table public.colleges add constraint colleges_status_check
 check(status in ('pending','active','suspended','closed'));
create index if not exists mggu_colleges_status_idx on public.colleges(status, institution_name);
alter table public.college_applications enable row level security;
alter table public.colleges enable row level security;
drop policy if exists mggu_college_applications_public_insert on public.college_applications;
create policy mggu_college_applications_public_insert on public.college_applications
for insert to anon, authenticated with check (
  length(trim(institution_name)) between 2 and 180
  and length(trim(owner_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and length(trim(address)) between 5 and 500
  and length(trim(district_state)) between 2 and 180
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_college_applications_admin_all on public.college_applications;
create policy mggu_college_applications_admin_all on public.college_applications
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_admin_all on public.colleges;
create policy mggu_colleges_admin_all on public.colleges
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_centre_read on public.colleges;
create policy mggu_colleges_centre_read on public.colleges
for select to authenticated using (user_id = auth.uid() and status = 'active');
grant insert on public.college_applications to anon, authenticated;
grant select, update on public.college_applications to authenticated;
grant select, insert, update, delete on public.colleges to authenticated;

-- Fee ledger: invoices and recorded receipts. Payment gateway is deliberately not
-- simulated; online gateway integration requires provider credentials/webhooks later.
create table if not exists public.fee_invoices (
  id uuid primary key default gen_random_uuid(),
  invoice_no text not null unique,
  student_profile_id uuid references public.student_profiles(id) on delete set null,
  college_id uuid references public.colleges(id) on delete set null,
  student_name text not null,
  roll_no text,
  course_name text not null,
  academic_session text,
  fee_head text not null,
  amount_due numeric(12,2) not null check (amount_due >= 0),
  due_date date,
  status text not null default 'unpaid' check (status in ('unpaid','part_paid','paid','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
-- Legacy invoice compatibility: retain amount/student_id/application_id.
alter table public.fee_invoices
  add column if not exists student_profile_id uuid,
  add column if not exists college_id uuid,
  add column if not exists student_name text,
  add column if not exists roll_no text,
  add column if not exists course_name text,
  add column if not exists academic_session text,
  add column if not exists fee_head text,
  add column if not exists amount_due numeric(12,2),
  add column if not exists created_by uuid;
update public.fee_invoices i
set student_profile_id=coalesce(i.student_profile_id,i.student_id),
    student_name=coalesce(nullif(i.student_name,''),s.full_name,'Legacy student'),
    roll_no=coalesce(i.roll_no,s.roll_no),
    course_name=coalesce(nullif(i.course_name,''),s.course_name,'Not specified'),
    fee_head=coalesce(nullif(i.fee_head,''),nullif(i.description,''),'Legacy fee'),
    amount_due=coalesce(i.amount_due,i.amount,0),
    status=case i.status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else i.status end
from public.student_profiles s where s.id=i.student_id;
update public.fee_invoices
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    fee_head=coalesce(nullif(fee_head,''),nullif(description,''),'Legacy fee'),
    amount_due=coalesce(amount_due,amount,0),
    status=case status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else status end;
alter table public.fee_invoices alter column student_name set not null;
alter table public.fee_invoices alter column course_name set not null;
alter table public.fee_invoices alter column fee_head set not null;
alter table public.fee_invoices alter column amount_due set not null;
alter table public.fee_invoices drop constraint if exists fee_invoices_status_check;
alter table public.fee_invoices add constraint fee_invoices_status_check
 check(status in ('unpaid','part_paid','paid','cancelled'));
create index if not exists mggu_fee_invoice_student_profile_idx
 on public.fee_invoices(student_profile_id,created_at desc);
DO $mggu$
begin
 if not exists (select 1 from pg_constraint where conname='mggu_fee_invoice_student_profile_fk') then
  alter table public.fee_invoices add constraint mggu_fee_invoice_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete set null;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_issued_document_student_profile_fk') then
  alter table public.issued_documents add constraint mggu_issued_document_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete restrict;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_colleges_application_fk') then
  alter table public.colleges add constraint mggu_colleges_application_fk
   foreign key(application_id) references public.college_applications(id) on delete set null;
 end if;
end
$mggu$;

create table if not exists public.fee_payments (
  id uuid primary key default gen_random_uuid(),
  receipt_no text not null unique,
  invoice_id uuid not null references public.fee_invoices(id) on delete restrict,
  amount_paid numeric(12,2) not null check (amount_paid > 0),
  payment_date date not null default current_date,
  payment_method text not null check (payment_method in ('cash','upi','bank_transfer','card','cheque','other')),
  transaction_reference text,
  received_by uuid references auth.users(id),
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists mggu_fee_invoice_student_idx on public.fee_invoices(student_profile_id, created_at desc);
create index if not exists mggu_fee_invoice_college_idx on public.fee_invoices(college_id, created_at desc);
create index if not exists mggu_fee_payment_invoice_idx on public.fee_payments(invoice_id, payment_date desc);
alter table public.fee_invoices enable row level security;
alter table public.fee_payments enable row level security;
drop policy if exists mggu_fee_invoices_admin_all on public.fee_invoices;
create policy mggu_fee_invoices_admin_all on public.fee_invoices
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_payments_admin_all on public.fee_payments;
create policy mggu_fee_payments_admin_all on public.fee_payments
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_invoices_student_read on public.fee_invoices;
create policy mggu_fee_invoices_student_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
drop policy if exists mggu_fee_payments_student_read on public.fee_payments;
create policy mggu_fee_payments_student_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.student_profiles s
    on s.id = i.student_profile_id
  where i.id = invoice_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.fee_invoices, public.fee_payments to authenticated;

-- Centre users can submit admission applications only for their own active centre.
drop policy if exists mggu_admissions_centre_insert on public.admission_applications;
create policy mggu_admissions_centre_insert on public.admission_applications
for insert to authenticated with check (
  college_id is not null
  and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_admissions_centre_read on public.admission_applications;
create policy mggu_admissions_centre_read on public.admission_applications
for select to authenticated using (
  college_id is not null and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
);


-- College staff can view centre-specific records only after centre profile is linked.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.colleges c
  where c.id = college_id and c.user_id = auth.uid() and c.status = 'active'
));
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.colleges c on c.id = i.college_id
  where i.id = invoice_id and c.user_id = auth.uid() and c.status = 'active'
));

-- Examination timetable, paper bank, MCQ questions and submitted answer sheets.
create table if not exists public.exam_timetables (
  id uuid primary key default gen_random_uuid(),
  examination_name text not null,
  academic_session text,
  course_name text not null,
  semester_or_year text,
  subject_name text not null,
  paper_code text,
  exam_date date not null,
  start_time time not null,
  end_time time not null,
  exam_centre text,
  status text not null default 'draft' check (status in ('draft','published','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  constraint mggu_timetable_time_order check (end_time > start_time)
);
create index if not exists mggu_timetable_course_date_idx
  on public.exam_timetables(course_name, exam_date, start_time);
alter table public.exam_timetables enable row level security;
drop policy if exists mggu_timetable_admin_all on public.exam_timetables;
create policy mggu_timetable_admin_all on public.exam_timetables
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_timetable_student_read on public.exam_timetables;
create policy mggu_timetable_student_read on public.exam_timetables
for select to authenticated using (
  status = 'published' and exists (
    select 1 from public.student_profiles s
    where s.user_id = auth.uid() and s.course_name = exam_timetables.course_name
  )
);
grant select, insert, update, delete on public.exam_timetables to authenticated;

create table if not exists public.exam_question_papers (
  id uuid primary key default gen_random_uuid(),
  paper_code text unique,
  paper_title text not null,
  examination_name text,
  course_name text not null,
  subject_name text not null,
  academic_session text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  total_marks numeric(10,2),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_questions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  question_text text not null,
  option_a text not null,
  option_b text not null,
  option_c text,
  option_d text,
  correct_option text not null check (correct_option in ('A','B','C','D')),
  marks numeric(8,2) not null default 1 check (marks > 0),
  question_order integer not null default 1
);
create table if not exists public.exam_answer_sheets (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete restrict,
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb,
  marks_obtained numeric(10,2),
  evaluated_by uuid references auth.users(id),
  evaluated_at timestamptz,
  status text not null default 'submitted' check (status in ('draft','submitted','evaluated','published')),
  submitted_at timestamptz not null default now(),
  unique (paper_id, student_profile_id)
);
alter table public.exam_question_papers enable row level security;
alter table public.exam_questions enable row level security;
alter table public.exam_answer_sheets enable row level security;
drop policy if exists mggu_question_papers_admin_all on public.exam_question_papers;
create policy mggu_question_papers_admin_all on public.exam_question_papers
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_questions_admin_all on public.exam_questions;
create policy mggu_questions_admin_all on public.exam_questions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_admin_all on public.exam_answer_sheets;
create policy mggu_answer_sheets_admin_all on public.exam_answer_sheets
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_student_read on public.exam_answer_sheets;
create policy mggu_answer_sheets_student_read on public.exam_answer_sheets
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.exam_question_papers, public.exam_questions, public.exam_answer_sheets to authenticated;

-- Student examination APIs: question keys are never exposed to student sessions.
create or replace function public.mggu_get_student_exam_papers()
returns table (id uuid, paper_title text, examination_name text, course_name text, subject_name text, academic_session text, duration_minutes integer, total_marks numeric)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select p.id,p.paper_title,p.examination_name,p.course_name,p.subject_name,p.academic_session,p.duration_minutes,p.total_marks
 from public.exam_question_papers p
 where p.status='published' and exists (
  select 1 from public.student_profiles s
  where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_get_student_exam_questions(p_paper_id uuid)
returns table (id uuid, question_text text, option_a text, option_b text, option_c text, option_d text, marks numeric, question_order integer)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select q.id,q.question_text,q.option_a,q.option_b,q.option_c,q.option_d,q.marks,q.question_order
 from public.exam_questions q join public.exam_question_papers p on p.id=q.paper_id
 where p.id=p_paper_id and p.status='published' and exists (
  select 1 from public.student_profiles s where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_submit_student_exam(p_paper_id uuid,p_answers jsonb)
returns uuid
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_student uuid;
 v_result uuid;
 v_key text;
 v_value jsonb;
begin
 if auth.uid() is null then
   raise exception 'Sign in required' using errcode='42501';
 end if;
 select s.id into v_student
 from public.student_profiles s
 join public.exam_question_papers p on p.course_name=s.course_name
 where s.user_id=auth.uid() and p.id=p_paper_id and p.status='published'
 limit 1;
 if v_student is null then raise exception 'No eligible student profile or published paper'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'object' then
   raise exception 'Answers must be a JSON object';
 end if;
 for v_key,v_value in select key,value from jsonb_each(p_answers) loop
   if v_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
     raise exception 'Invalid question identifier';
   end if;
   if jsonb_typeof(v_value) is distinct from 'string'
      or upper(v_value #>> '{}') not in ('A','B','C','D') then
     raise exception 'Each answer must be A, B, C or D';
   end if;
   if not exists (
     select 1 from public.exam_questions q
     where q.id=v_key::uuid and q.paper_id=p_paper_id
   ) then
     raise exception 'Answer contains a question not belonging to this paper';
   end if;
 end loop;
 insert into public.exam_answer_sheets(paper_id,student_profile_id,answers,status,submitted_at)
 values(p_paper_id,v_student,p_answers,'submitted',now())
 on conflict(paper_id,student_profile_id) do update
 set answers=excluded.answers,status='submitted',submitted_at=now(),
     marks_obtained=null,evaluated_by=null,evaluated_at=null
 where public.exam_answer_sheets.status='draft'
 returning id into v_result;
 if v_result is null then
   raise exception 'This examination has already been submitted';
 end if;
 return v_result;
end;
$function$;

revoke all on function public.mggu_get_student_exam_papers() from public;
revoke all on function public.mggu_get_student_exam_questions(uuid) from public;
revoke all on function public.mggu_submit_student_exam(uuid,jsonb) from public;
grant execute on function public.mggu_get_student_exam_papers() to authenticated;
grant execute on function public.mggu_get_student_exam_questions(uuid) to authenticated;
grant execute on function public.mggu_submit_student_exam(uuid,jsonb) to authenticated;





-- Examination paper distribution to approved centres.
create table if not exists public.exam_paper_distributions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  college_id uuid not null references public.colleges(id) on delete cascade,
  exam_date date,
  delivery_note text,
  status text not null default 'assigned' check (status in ('assigned','released','cancelled')),
  assigned_by uuid references auth.users(id),
  assigned_at timestamptz not null default now(),
  unique (paper_id, college_id)
);
alter table public.exam_paper_distributions enable row level security;
drop policy if exists mggu_exam_distribution_admin_all on public.exam_paper_distributions;
create policy mggu_exam_distribution_admin_all on public.exam_paper_distributions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_exam_distribution_centre_read on public.exam_paper_distributions;
create policy mggu_exam_distribution_centre_read on public.exam_paper_distributions
for select to authenticated using (exists (
 select 1 from public.colleges c where c.id=college_id and c.user_id=auth.uid() and c.status='active'
));
grant select, insert, update, delete on public.exam_paper_distributions to authenticated;

create sequence if not exists public.mggu_centre_code_seq start with 1;
create or replace function public.mggu_approve_college_application(
  p_application_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_app public.college_applications%rowtype;
  v_college public.colleges%rowtype;
  v_code text;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select * into v_app from public.college_applications
  where id = p_application_id for update;
  if not found then raise exception 'College application not found'; end if;
  if v_app.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;
  select * into v_college from public.colleges where application_id = p_application_id limit 1;
  if not found then
    v_code := 'MGGU-CENTRE-' || lpad(nextval('public.mggu_centre_code_seq')::text, 5, '0');
    insert into public.colleges (
      college_code, institution_name, institution_type, owner_name,
      mobile, email, address, district_state, application_id,
      status, approved_at, approved_by
    ) values (
      v_code, v_app.institution_name, v_app.institution_type, v_app.owner_name,
      v_app.mobile, v_app.email, v_app.address, v_app.district_state,
      v_app.id, 'active', now(), v_admin
    ) returning * into v_college;
  else
    update public.colleges set status='active', approved_at=now(), approved_by=v_admin,
      updated_at=now() where id=v_college.id returning * into v_college;
  end if;
  update public.college_applications set status='approved',
    admin_note=nullif(trim(coalesce(p_admin_note,'')),''),
    reviewed_at=now(), reviewed_by=v_admin
  where id=p_application_id;
  return jsonb_build_object('success',true,'application_id',p_application_id,
    'college_id',v_college.id,'college_code',v_college.college_code,
    'status',v_college.status,'user_linked',v_college.user_id is not null);
end;
$function$;
revoke all on function public.mggu_approve_college_application(uuid,text) from public;
grant execute on function public.mggu_approve_college_application(uuid,text) to authenticated;




create or replace function public.mggu_verify_college(p_reference text)
returns table (
  reference_no text,
  institution_name text,
  status text,
  district_state text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select a.application_no, a.institution_name, a.status, a.district_state
  from public.college_applications a
  where upper(a.application_no) = upper(trim(p_reference))
  union all
  select c.college_code, c.institution_name, c.status, c.district_state
  from public.colleges c
  where upper(c.college_code) = upper(trim(p_reference))
  limit 1;
$function$;
revoke all on function public.mggu_verify_college(text) from public;
grant execute on function public.mggu_verify_college(text) to anon, authenticated;



-- Allow approved centres to read only fee records assigned to their own centre.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (
 college_id is not null and exists (
  select 1 from public.colleges c
  where c.id=fee_invoices.college_id and c.user_id=auth.uid() and c.status='active'
 )
);
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
 select 1 from public.fee_invoices i join public.colleges c on c.id=i.college_id
 where i.id=fee_payments.invoice_id and c.user_id=auth.uid() and c.status='active'
));


-- Atomic fee payment recording: lock invoice, validate balance, insert receipt,
-- and update invoice status in one database transaction.
create or replace function public.mggu_record_fee_payment(
 p_invoice_id uuid,
 p_receipt_no text,
 p_amount_paid numeric,
 p_payment_date date,
 p_payment_method text,
 p_transaction_reference text default null,
 p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_invoice public.fee_invoices%rowtype;
 v_paid numeric(12,2);
 v_payment_id uuid;
 v_status text;
begin
 if auth.uid() is null or not public.mggu_is_admin() then
   raise exception 'Administrator access required' using errcode='42501';
 end if;
 if p_receipt_no is null or length(trim(p_receipt_no)) not between 5 and 80 then
   raise exception 'A valid receipt number is required';
 end if;
 if p_amount_paid is null or p_amount_paid<=0 then
   raise exception 'Payment amount must be greater than zero';
 end if;
 if p_payment_method not in ('cash','upi','bank_transfer','card','cheque','other') then
   raise exception 'Invalid payment method';
 end if;
 select * into v_invoice from public.fee_invoices
 where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if v_invoice.status='cancelled' then raise exception 'Cancelled invoices cannot receive payments'; end if;
 select coalesce(sum(amount_paid),0) into v_paid
 from public.fee_payments where invoice_id=p_invoice_id;
 if round(v_paid+p_amount_paid,2)>v_invoice.amount_due then
   raise exception 'Payment exceeds outstanding invoice balance';
 end if;
 insert into public.fee_payments(
   receipt_no,invoice_id,amount_paid,payment_date,payment_method,
   transaction_reference,received_by,notes
 ) values (
   trim(p_receipt_no),p_invoice_id,p_amount_paid,coalesce(p_payment_date,current_date),
   p_payment_method,nullif(trim(coalesce(p_transaction_reference,'')),''),
   auth.uid(),nullif(trim(coalesce(p_notes,'')),'')
 ) returning id into v_payment_id;
 v_status:=case when round(v_paid+p_amount_paid,2)>=v_invoice.amount_due then 'paid' else 'part_paid' end;
 update public.fee_invoices set status=v_status where id=p_invoice_id;
 return jsonb_build_object('success',true,'payment_id',v_payment_id,
   'receipt_no',trim(p_receipt_no),'status',v_status,
   'total_paid',round(v_paid+p_amount_paid,2),
   'balance',greatest(0,v_invoice.amount_due-(v_paid+p_amount_paid)));
end;
$function$;
revoke all on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) from public;
grant execute on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) to authenticated;



-- Bidirectional aliases satisfy legacy NOT NULL columns in pre-existing tables.
create or replace function public.mggu_sync_legacy_college_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.institution_name:=coalesce(nullif(new.institution_name,''),nullif(new.college_name,''));
 new.college_name:=coalesce(nullif(new.college_name,''),nullif(new.institution_name,''));
 new.owner_name:=coalesce(nullif(new.owner_name,''),nullif(new.contact_person,''));
 new.contact_person:=coalesce(nullif(new.contact_person,''),nullif(new.owner_name,''));
 new.mobile:=coalesce(nullif(new.mobile,''),nullif(new.phone,''));
 new.phone:=coalesce(nullif(new.phone,''),nullif(new.mobile,''));
 new.district_state:=coalesce(nullif(new.district_state,''),concat_ws(', ',nullif(new.city,''),nullif(new.state,'')));
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_college_fields_trg on public.colleges;
create trigger mggu_sync_legacy_college_fields_trg
before insert or update on public.colleges
for each row execute function public.mggu_sync_legacy_college_fields();

create or replace function public.mggu_sync_legacy_invoice_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.amount:=coalesce(new.amount,new.amount_due,0);
 new.amount_due:=coalesce(new.amount_due,new.amount,0);
 new.student_id:=coalesce(new.student_id,new.student_profile_id);
 new.student_profile_id:=coalesce(new.student_profile_id,new.student_id);
 new.description:=coalesce(nullif(new.description,''),nullif(new.fee_head,''));
 new.fee_head:=coalesce(nullif(new.fee_head,''),nullif(new.description,''),'Legacy fee');
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_invoice_fields_trg on public.fee_invoices;
create trigger mggu_sync_legacy_invoice_fields_trg
before insert or update on public.fee_invoices
for each row execute function public.mggu_sync_legacy_invoice_fields();

-- Repair legacy SECURITY DEFINER functions already present in this project.
-- These functions were identified by the pre-migration audit with search_path=public.
-- Put pg_catalog first before the final security verification.
alter function public.mggu_handle_new_user()
  set search_path = pg_catalog, public;
alter function public.mggu_is_college()
  set search_path = pg_catalog, public;

-- Fail closed if required module tables are missing RLS or privileged functions
-- were created without a controlled pg_catalog-first search_path.
do $mggu_verify$
declare
  v_unprotected text;
  v_unsafe_functions text;
begin
  select string_agg(c.relname, ', ' order by c.relname)
    into v_unprotected
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname = any(array[
      'registration_records','registration_renewal_history','registration_certificate_requests',
      'student_academic_records','student_document_requests','student_exam_results',
      'exam_hall_tickets','issued_documents','college_applications','colleges',
      'fee_invoices','fee_payments','exam_timetables','exam_question_papers',
      'exam_questions','exam_answer_sheets','exam_paper_distributions'
    ])
    and not c.relrowsecurity;
  if v_unprotected is not null then
    raise exception 'RLS is not enabled on required tables: %', v_unprotected;
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname)
    into v_unsafe_functions
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'mggu_%'
    and p.prosecdef
    and not exists (
      select 1 from unnest(coalesce(p.proconfig, array[]::text[])) cfg
      where cfg like 'search_path=pg_catalog%'
    );
  if v_unsafe_functions is not null then
    raise exception 'SECURITY DEFINER functions missing a pg_catalog-first search_path: %', v_unsafe_functions;
  end if;

  if exists (select 1 from public.issued_documents where status='revoked') then
    raise exception 'Legacy issued_documents status values were not normalized';
  end if;
end
$mggu_verify$;


-- Securely link a pre-created Auth account to an approved centre.
-- Auth account creation stays in Supabase Auth; no service-role key is exposed to the browser.
create or replace function public.mggu_link_college_user(
  p_college_id uuid,
  p_email text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_user_id uuid;
  v_college public.colleges%rowtype;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  if nullif(trim(coalesce(p_email,'')), '') is null then
    raise exception 'Enter the centre login email address';
  end if;

  select * into v_college
  from public.colleges
  where id = p_college_id
  for update;
  if not found then raise exception 'Centre record not found'; end if;
  if v_college.status <> 'active' then
    raise exception 'Only an approved active centre can be linked';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  order by u.created_at desc
  limit 1;
  if v_user_id is null then
    raise exception 'No Supabase Auth account found for this email. Create the centre login first.';
  end if;

  if exists (
    select 1 from public.student_profiles s where s.user_id = v_user_id
  ) then
    raise exception 'This account is already linked to a student profile. Create a separate centre login.';
  end if;

  if exists (
    select 1 from public.colleges c
    where c.user_id = v_user_id and c.id <> p_college_id
  ) then
    raise exception 'This account is already linked to another centre.';
  end if;

  if v_college.user_id is not null and v_college.user_id <> v_user_id then
    raise exception 'This centre is already linked to another login. Contact the administrator before changing it.';
  end if;

  update public.profiles
  set role = 'college',
      full_name = coalesce(nullif(full_name,''), v_college.owner_name),
      updated_at = now()
  where user_id = v_user_id;

  if not found then
    raise exception 'Auth account profile is missing. Recreate the account or contact support.';
  end if;

  update public.colleges
  set user_id = v_user_id, updated_at = now()
  where id = p_college_id;

  return jsonb_build_object(
    'success', true,
    'college_id', p_college_id,
    'college_code', v_college.college_code,
    'user_linked', true
  );
end;
$function$;

revoke all on function public.mggu_link_college_user(uuid,text) from public;
grant execute on function public.mggu_link_college_user(uuid,text) to authenticated;



-- Contact enquiry inbox: public may submit; only administrators may read or update.
alter table public.contact_messages enable row level security;
drop policy if exists mggu_contacts_public_insert on public.contact_messages;
create policy mggu_contacts_public_insert on public.contact_messages
for insert to anon, authenticated with check (
  length(trim(full_name)) between 2 and 160
  and length(trim(message)) between 2 and 5000
);
drop policy if exists mggu_contacts_admin_all on public.contact_messages;
create policy mggu_contacts_admin_all on public.contact_messages
for all to authenticated using (public.mggu_is_admin())
with check (public.mggu_is_admin());
grant insert on public.contact_messages to anon, authenticated;
grant select, update on public.contact_messages to authenticated;


commit;
, '\\1'), '')::bigint)
    into v_roll_max
  from public.student_profiles
  where roll_no ~ '-[0-9]{6}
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
  -- Never attach an Admin or College login to a student record.
  if v_linked_user_id is not null and not exists (
    select 1 from public.profiles p
    where p.user_id = v_linked_user_id and lower(p.role) = 'student'
  ) then
    v_linked_user_id := null;
  end if;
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
    v_student_no := 'MGGV-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGV-' || to_char(current_date, 'YYYY') || '-' ||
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
-- Legacy issued-document compatibility must precede SQL verification function creation.
alter table public.issued_documents
  add column if not exists student_profile_id uuid,
  add column if not exists student_name text,
  add column if not exists course_name text,
  add column if not exists passing_year integer,
  add column if not exists issue_date date,
  add column if not exists remarks text,
  add column if not exists issued_by uuid references auth.users(id);

-- Normalize the legacy status vocabulary before applying the current workflow constraint.
-- Older installations used 'revoked'; the current portal uses 'cancelled'.
do $mggu$
declare v_constraint record;
begin
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.issued_documents'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.issued_documents drop constraint %I', v_constraint.conname);
  end loop;
end
$mggu$;
update public.issued_documents set status='cancelled' where status='revoked';
alter table public.issued_documents
  add constraint mggu_issued_documents_status_check
  check (status in ('draft','issued','cancelled'));
update public.issued_documents d
set student_profile_id=coalesce(d.student_profile_id,d.student_id),
    student_name=coalesce(nullif(d.student_name,''),s.full_name,'Legacy student'),
    course_name=coalesce(nullif(d.course_name,''),s.course_name,'Not specified'),
    issue_date=coalesce(d.issue_date,d.issued_at::date,current_date),
    issued_by=coalesce(d.issued_by,d.created_by)
from public.student_profiles s where s.id=d.student_id;
update public.issued_documents
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    issue_date=coalesce(issue_date,issued_at::date,current_date);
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




-- ============================================================
-- MGGU COLLEGE / FRANCHISE CENTRES
-- Applications are public-submittable; only University admins approve.
-- Centre users must be provisioned in Supabase Auth and assigned role='college'
-- by an administrator before they can sign in to the centre portal.
-- ============================================================
create table if not exists public.college_applications (
  id uuid primary key default gen_random_uuid(),
  application_no text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text not null,
  mobile text not null,
  email text,
  address text not null,
  district_state text not null,
  proposed_courses text,
  legal_document_reference text,
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','needs_correction')),
  admin_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);
create index if not exists mggu_college_applications_status_idx
  on public.college_applications(status, submitted_at desc);

create table if not exists public.colleges (
  id uuid primary key default gen_random_uuid(),
  college_code text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text,
  mobile text,
  email text,
  address text,
  district_state text,
  user_id uuid unique references auth.users(id) on delete set null,
  application_id uuid unique references public.college_applications(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  approved_at timestamptz,
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Legacy college compatibility: keep old labels and preserve records.
alter table public.colleges
  add column if not exists institution_name text,
  add column if not exists institution_type text,
  add column if not exists owner_name text,
  add column if not exists mobile text,
  add column if not exists district_state text,
  add column if not exists application_id uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by uuid,
  add column if not exists updated_at timestamptz not null default now();
alter table public.colleges drop constraint if exists colleges_status_check;
update public.colleges
set institution_name=coalesce(nullif(institution_name,''),nullif(college_name,''),'Legacy centre'),
    owner_name=coalesce(nullif(owner_name,''),nullif(contact_person,''),'Not recorded'),
    mobile=coalesce(nullif(mobile,''),phone),
    district_state=coalesce(nullif(district_state,''),concat_ws(', ',nullif(city,''),nullif(state,''))),
    college_code=coalesce(nullif(college_code,''),'MGGU-LEGACY-'||upper(substr(replace(id::text,'-',''),1,8))),
    status=case status when 'approved' then 'active' when 'rejected' then 'closed' else status end;
alter table public.colleges add constraint colleges_status_check
 check(status in ('pending','active','suspended','closed'));
create index if not exists mggu_colleges_status_idx on public.colleges(status, institution_name);
alter table public.college_applications enable row level security;
alter table public.colleges enable row level security;
drop policy if exists mggu_college_applications_public_insert on public.college_applications;
create policy mggu_college_applications_public_insert on public.college_applications
for insert to anon, authenticated with check (
  length(trim(institution_name)) between 2 and 180
  and length(trim(owner_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and length(trim(address)) between 5 and 500
  and length(trim(district_state)) between 2 and 180
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_college_applications_admin_all on public.college_applications;
create policy mggu_college_applications_admin_all on public.college_applications
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_admin_all on public.colleges;
create policy mggu_colleges_admin_all on public.colleges
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_centre_read on public.colleges;
create policy mggu_colleges_centre_read on public.colleges
for select to authenticated using (user_id = auth.uid() and status = 'active');
grant insert on public.college_applications to anon, authenticated;
grant select, update on public.college_applications to authenticated;
grant select, insert, update, delete on public.colleges to authenticated;

-- Fee ledger: invoices and recorded receipts. Payment gateway is deliberately not
-- simulated; online gateway integration requires provider credentials/webhooks later.
create table if not exists public.fee_invoices (
  id uuid primary key default gen_random_uuid(),
  invoice_no text not null unique,
  student_profile_id uuid references public.student_profiles(id) on delete set null,
  college_id uuid references public.colleges(id) on delete set null,
  student_name text not null,
  roll_no text,
  course_name text not null,
  academic_session text,
  fee_head text not null,
  amount_due numeric(12,2) not null check (amount_due >= 0),
  due_date date,
  status text not null default 'unpaid' check (status in ('unpaid','part_paid','paid','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
-- Legacy invoice compatibility: retain amount/student_id/application_id.
alter table public.fee_invoices
  add column if not exists student_profile_id uuid,
  add column if not exists college_id uuid,
  add column if not exists student_name text,
  add column if not exists roll_no text,
  add column if not exists course_name text,
  add column if not exists academic_session text,
  add column if not exists fee_head text,
  add column if not exists amount_due numeric(12,2),
  add column if not exists created_by uuid;
update public.fee_invoices i
set student_profile_id=coalesce(i.student_profile_id,i.student_id),
    student_name=coalesce(nullif(i.student_name,''),s.full_name,'Legacy student'),
    roll_no=coalesce(i.roll_no,s.roll_no),
    course_name=coalesce(nullif(i.course_name,''),s.course_name,'Not specified'),
    fee_head=coalesce(nullif(i.fee_head,''),nullif(i.description,''),'Legacy fee'),
    amount_due=coalesce(i.amount_due,i.amount,0),
    status=case i.status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else i.status end
from public.student_profiles s where s.id=i.student_id;
update public.fee_invoices
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    fee_head=coalesce(nullif(fee_head,''),nullif(description,''),'Legacy fee'),
    amount_due=coalesce(amount_due,amount,0),
    status=case status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else status end;
alter table public.fee_invoices alter column student_name set not null;
alter table public.fee_invoices alter column course_name set not null;
alter table public.fee_invoices alter column fee_head set not null;
alter table public.fee_invoices alter column amount_due set not null;
alter table public.fee_invoices drop constraint if exists fee_invoices_status_check;
alter table public.fee_invoices add constraint fee_invoices_status_check
 check(status in ('unpaid','part_paid','paid','cancelled'));
create index if not exists mggu_fee_invoice_student_profile_idx
 on public.fee_invoices(student_profile_id,created_at desc);
DO $mggu$
begin
 if not exists (select 1 from pg_constraint where conname='mggu_fee_invoice_student_profile_fk') then
  alter table public.fee_invoices add constraint mggu_fee_invoice_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete set null;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_issued_document_student_profile_fk') then
  alter table public.issued_documents add constraint mggu_issued_document_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete restrict;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_colleges_application_fk') then
  alter table public.colleges add constraint mggu_colleges_application_fk
   foreign key(application_id) references public.college_applications(id) on delete set null;
 end if;
end
$mggu$;

create table if not exists public.fee_payments (
  id uuid primary key default gen_random_uuid(),
  receipt_no text not null unique,
  invoice_id uuid not null references public.fee_invoices(id) on delete restrict,
  amount_paid numeric(12,2) not null check (amount_paid > 0),
  payment_date date not null default current_date,
  payment_method text not null check (payment_method in ('cash','upi','bank_transfer','card','cheque','other')),
  transaction_reference text,
  received_by uuid references auth.users(id),
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists mggu_fee_invoice_student_idx on public.fee_invoices(student_profile_id, created_at desc);
create index if not exists mggu_fee_invoice_college_idx on public.fee_invoices(college_id, created_at desc);
create index if not exists mggu_fee_payment_invoice_idx on public.fee_payments(invoice_id, payment_date desc);
alter table public.fee_invoices enable row level security;
alter table public.fee_payments enable row level security;
drop policy if exists mggu_fee_invoices_admin_all on public.fee_invoices;
create policy mggu_fee_invoices_admin_all on public.fee_invoices
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_payments_admin_all on public.fee_payments;
create policy mggu_fee_payments_admin_all on public.fee_payments
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_invoices_student_read on public.fee_invoices;
create policy mggu_fee_invoices_student_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
drop policy if exists mggu_fee_payments_student_read on public.fee_payments;
create policy mggu_fee_payments_student_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.student_profiles s
    on s.id = i.student_profile_id
  where i.id = invoice_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.fee_invoices, public.fee_payments to authenticated;

-- Centre users can submit admission applications only for their own active centre.
drop policy if exists mggu_admissions_centre_insert on public.admission_applications;
create policy mggu_admissions_centre_insert on public.admission_applications
for insert to authenticated with check (
  college_id is not null
  and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_admissions_centre_read on public.admission_applications;
create policy mggu_admissions_centre_read on public.admission_applications
for select to authenticated using (
  college_id is not null and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
);


-- College staff can view centre-specific records only after centre profile is linked.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.colleges c
  where c.id = college_id and c.user_id = auth.uid() and c.status = 'active'
));
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.colleges c on c.id = i.college_id
  where i.id = invoice_id and c.user_id = auth.uid() and c.status = 'active'
));

-- Examination timetable, paper bank, MCQ questions and submitted answer sheets.
create table if not exists public.exam_timetables (
  id uuid primary key default gen_random_uuid(),
  examination_name text not null,
  academic_session text,
  course_name text not null,
  semester_or_year text,
  subject_name text not null,
  paper_code text,
  exam_date date not null,
  start_time time not null,
  end_time time not null,
  exam_centre text,
  status text not null default 'draft' check (status in ('draft','published','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  constraint mggu_timetable_time_order check (end_time > start_time)
);
create index if not exists mggu_timetable_course_date_idx
  on public.exam_timetables(course_name, exam_date, start_time);
alter table public.exam_timetables enable row level security;
drop policy if exists mggu_timetable_admin_all on public.exam_timetables;
create policy mggu_timetable_admin_all on public.exam_timetables
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_timetable_student_read on public.exam_timetables;
create policy mggu_timetable_student_read on public.exam_timetables
for select to authenticated using (
  status = 'published' and exists (
    select 1 from public.student_profiles s
    where s.user_id = auth.uid() and s.course_name = exam_timetables.course_name
  )
);
grant select, insert, update, delete on public.exam_timetables to authenticated;

create table if not exists public.exam_question_papers (
  id uuid primary key default gen_random_uuid(),
  paper_code text unique,
  paper_title text not null,
  examination_name text,
  course_name text not null,
  subject_name text not null,
  academic_session text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  total_marks numeric(10,2),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_questions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  question_text text not null,
  option_a text not null,
  option_b text not null,
  option_c text,
  option_d text,
  correct_option text not null check (correct_option in ('A','B','C','D')),
  marks numeric(8,2) not null default 1 check (marks > 0),
  question_order integer not null default 1
);
create table if not exists public.exam_answer_sheets (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete restrict,
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb,
  marks_obtained numeric(10,2),
  evaluated_by uuid references auth.users(id),
  evaluated_at timestamptz,
  status text not null default 'submitted' check (status in ('draft','submitted','evaluated','published')),
  submitted_at timestamptz not null default now(),
  unique (paper_id, student_profile_id)
);
alter table public.exam_question_papers enable row level security;
alter table public.exam_questions enable row level security;
alter table public.exam_answer_sheets enable row level security;
drop policy if exists mggu_question_papers_admin_all on public.exam_question_papers;
create policy mggu_question_papers_admin_all on public.exam_question_papers
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_questions_admin_all on public.exam_questions;
create policy mggu_questions_admin_all on public.exam_questions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_admin_all on public.exam_answer_sheets;
create policy mggu_answer_sheets_admin_all on public.exam_answer_sheets
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_student_read on public.exam_answer_sheets;
create policy mggu_answer_sheets_student_read on public.exam_answer_sheets
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.exam_question_papers, public.exam_questions, public.exam_answer_sheets to authenticated;

-- Student examination APIs: question keys are never exposed to student sessions.
create or replace function public.mggu_get_student_exam_papers()
returns table (id uuid, paper_title text, examination_name text, course_name text, subject_name text, academic_session text, duration_minutes integer, total_marks numeric)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select p.id,p.paper_title,p.examination_name,p.course_name,p.subject_name,p.academic_session,p.duration_minutes,p.total_marks
 from public.exam_question_papers p
 where p.status='published' and exists (
  select 1 from public.student_profiles s
  where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_get_student_exam_questions(p_paper_id uuid)
returns table (id uuid, question_text text, option_a text, option_b text, option_c text, option_d text, marks numeric, question_order integer)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select q.id,q.question_text,q.option_a,q.option_b,q.option_c,q.option_d,q.marks,q.question_order
 from public.exam_questions q join public.exam_question_papers p on p.id=q.paper_id
 where p.id=p_paper_id and p.status='published' and exists (
  select 1 from public.student_profiles s where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_submit_student_exam(p_paper_id uuid,p_answers jsonb)
returns uuid
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_student uuid;
 v_result uuid;
 v_key text;
 v_value jsonb;
begin
 if auth.uid() is null then
   raise exception 'Sign in required' using errcode='42501';
 end if;
 select s.id into v_student
 from public.student_profiles s
 join public.exam_question_papers p on p.course_name=s.course_name
 where s.user_id=auth.uid() and p.id=p_paper_id and p.status='published'
 limit 1;
 if v_student is null then raise exception 'No eligible student profile or published paper'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'object' then
   raise exception 'Answers must be a JSON object';
 end if;
 for v_key,v_value in select key,value from jsonb_each(p_answers) loop
   if v_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
     raise exception 'Invalid question identifier';
   end if;
   if jsonb_typeof(v_value) is distinct from 'string'
      or upper(v_value #>> '{}') not in ('A','B','C','D') then
     raise exception 'Each answer must be A, B, C or D';
   end if;
   if not exists (
     select 1 from public.exam_questions q
     where q.id=v_key::uuid and q.paper_id=p_paper_id
   ) then
     raise exception 'Answer contains a question not belonging to this paper';
   end if;
 end loop;
 insert into public.exam_answer_sheets(paper_id,student_profile_id,answers,status,submitted_at)
 values(p_paper_id,v_student,p_answers,'submitted',now())
 on conflict(paper_id,student_profile_id) do update
 set answers=excluded.answers,status='submitted',submitted_at=now(),
     marks_obtained=null,evaluated_by=null,evaluated_at=null
 where public.exam_answer_sheets.status='draft'
 returning id into v_result;
 if v_result is null then
   raise exception 'This examination has already been submitted';
 end if;
 return v_result;
end;
$function$;

revoke all on function public.mggu_get_student_exam_papers() from public;
revoke all on function public.mggu_get_student_exam_questions(uuid) from public;
revoke all on function public.mggu_submit_student_exam(uuid,jsonb) from public;
grant execute on function public.mggu_get_student_exam_papers() to authenticated;
grant execute on function public.mggu_get_student_exam_questions(uuid) to authenticated;
grant execute on function public.mggu_submit_student_exam(uuid,jsonb) to authenticated;





-- Examination paper distribution to approved centres.
create table if not exists public.exam_paper_distributions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  college_id uuid not null references public.colleges(id) on delete cascade,
  exam_date date,
  delivery_note text,
  status text not null default 'assigned' check (status in ('assigned','released','cancelled')),
  assigned_by uuid references auth.users(id),
  assigned_at timestamptz not null default now(),
  unique (paper_id, college_id)
);
alter table public.exam_paper_distributions enable row level security;
drop policy if exists mggu_exam_distribution_admin_all on public.exam_paper_distributions;
create policy mggu_exam_distribution_admin_all on public.exam_paper_distributions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_exam_distribution_centre_read on public.exam_paper_distributions;
create policy mggu_exam_distribution_centre_read on public.exam_paper_distributions
for select to authenticated using (exists (
 select 1 from public.colleges c where c.id=college_id and c.user_id=auth.uid() and c.status='active'
));
grant select, insert, update, delete on public.exam_paper_distributions to authenticated;

create sequence if not exists public.mggu_centre_code_seq start with 1;
create or replace function public.mggu_approve_college_application(
  p_application_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_app public.college_applications%rowtype;
  v_college public.colleges%rowtype;
  v_code text;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select * into v_app from public.college_applications
  where id = p_application_id for update;
  if not found then raise exception 'College application not found'; end if;
  if v_app.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;
  select * into v_college from public.colleges where application_id = p_application_id limit 1;
  if not found then
    v_code := 'MGGU-CENTRE-' || lpad(nextval('public.mggu_centre_code_seq')::text, 5, '0');
    insert into public.colleges (
      college_code, institution_name, institution_type, owner_name,
      mobile, email, address, district_state, application_id,
      status, approved_at, approved_by
    ) values (
      v_code, v_app.institution_name, v_app.institution_type, v_app.owner_name,
      v_app.mobile, v_app.email, v_app.address, v_app.district_state,
      v_app.id, 'active', now(), v_admin
    ) returning * into v_college;
  else
    update public.colleges set status='active', approved_at=now(), approved_by=v_admin,
      updated_at=now() where id=v_college.id returning * into v_college;
  end if;
  update public.college_applications set status='approved',
    admin_note=nullif(trim(coalesce(p_admin_note,'')),''),
    reviewed_at=now(), reviewed_by=v_admin
  where id=p_application_id;
  return jsonb_build_object('success',true,'application_id',p_application_id,
    'college_id',v_college.id,'college_code',v_college.college_code,
    'status',v_college.status,'user_linked',v_college.user_id is not null);
end;
$function$;
revoke all on function public.mggu_approve_college_application(uuid,text) from public;
grant execute on function public.mggu_approve_college_application(uuid,text) to authenticated;




create or replace function public.mggu_verify_college(p_reference text)
returns table (
  reference_no text,
  institution_name text,
  status text,
  district_state text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select a.application_no, a.institution_name, a.status, a.district_state
  from public.college_applications a
  where upper(a.application_no) = upper(trim(p_reference))
  union all
  select c.college_code, c.institution_name, c.status, c.district_state
  from public.colleges c
  where upper(c.college_code) = upper(trim(p_reference))
  limit 1;
$function$;
revoke all on function public.mggu_verify_college(text) from public;
grant execute on function public.mggu_verify_college(text) to anon, authenticated;



-- Allow approved centres to read only fee records assigned to their own centre.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (
 college_id is not null and exists (
  select 1 from public.colleges c
  where c.id=fee_invoices.college_id and c.user_id=auth.uid() and c.status='active'
 )
);
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
 select 1 from public.fee_invoices i join public.colleges c on c.id=i.college_id
 where i.id=fee_payments.invoice_id and c.user_id=auth.uid() and c.status='active'
));


-- Atomic fee payment recording: lock invoice, validate balance, insert receipt,
-- and update invoice status in one database transaction.
create or replace function public.mggu_record_fee_payment(
 p_invoice_id uuid,
 p_receipt_no text,
 p_amount_paid numeric,
 p_payment_date date,
 p_payment_method text,
 p_transaction_reference text default null,
 p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_invoice public.fee_invoices%rowtype;
 v_paid numeric(12,2);
 v_payment_id uuid;
 v_status text;
begin
 if auth.uid() is null or not public.mggu_is_admin() then
   raise exception 'Administrator access required' using errcode='42501';
 end if;
 if p_receipt_no is null or length(trim(p_receipt_no)) not between 5 and 80 then
   raise exception 'A valid receipt number is required';
 end if;
 if p_amount_paid is null or p_amount_paid<=0 then
   raise exception 'Payment amount must be greater than zero';
 end if;
 if p_payment_method not in ('cash','upi','bank_transfer','card','cheque','other') then
   raise exception 'Invalid payment method';
 end if;
 select * into v_invoice from public.fee_invoices
 where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if v_invoice.status='cancelled' then raise exception 'Cancelled invoices cannot receive payments'; end if;
 select coalesce(sum(amount_paid),0) into v_paid
 from public.fee_payments where invoice_id=p_invoice_id;
 if round(v_paid+p_amount_paid,2)>v_invoice.amount_due then
   raise exception 'Payment exceeds outstanding invoice balance';
 end if;
 insert into public.fee_payments(
   receipt_no,invoice_id,amount_paid,payment_date,payment_method,
   transaction_reference,received_by,notes
 ) values (
   trim(p_receipt_no),p_invoice_id,p_amount_paid,coalesce(p_payment_date,current_date),
   p_payment_method,nullif(trim(coalesce(p_transaction_reference,'')),''),
   auth.uid(),nullif(trim(coalesce(p_notes,'')),'')
 ) returning id into v_payment_id;
 v_status:=case when round(v_paid+p_amount_paid,2)>=v_invoice.amount_due then 'paid' else 'part_paid' end;
 update public.fee_invoices set status=v_status where id=p_invoice_id;
 return jsonb_build_object('success',true,'payment_id',v_payment_id,
   'receipt_no',trim(p_receipt_no),'status',v_status,
   'total_paid',round(v_paid+p_amount_paid,2),
   'balance',greatest(0,v_invoice.amount_due-(v_paid+p_amount_paid)));
end;
$function$;
revoke all on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) from public;
grant execute on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) to authenticated;



-- Bidirectional aliases satisfy legacy NOT NULL columns in pre-existing tables.
create or replace function public.mggu_sync_legacy_college_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.institution_name:=coalesce(nullif(new.institution_name,''),nullif(new.college_name,''));
 new.college_name:=coalesce(nullif(new.college_name,''),nullif(new.institution_name,''));
 new.owner_name:=coalesce(nullif(new.owner_name,''),nullif(new.contact_person,''));
 new.contact_person:=coalesce(nullif(new.contact_person,''),nullif(new.owner_name,''));
 new.mobile:=coalesce(nullif(new.mobile,''),nullif(new.phone,''));
 new.phone:=coalesce(nullif(new.phone,''),nullif(new.mobile,''));
 new.district_state:=coalesce(nullif(new.district_state,''),concat_ws(', ',nullif(new.city,''),nullif(new.state,'')));
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_college_fields_trg on public.colleges;
create trigger mggu_sync_legacy_college_fields_trg
before insert or update on public.colleges
for each row execute function public.mggu_sync_legacy_college_fields();

create or replace function public.mggu_sync_legacy_invoice_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.amount:=coalesce(new.amount,new.amount_due,0);
 new.amount_due:=coalesce(new.amount_due,new.amount,0);
 new.student_id:=coalesce(new.student_id,new.student_profile_id);
 new.student_profile_id:=coalesce(new.student_profile_id,new.student_id);
 new.description:=coalesce(nullif(new.description,''),nullif(new.fee_head,''));
 new.fee_head:=coalesce(nullif(new.fee_head,''),nullif(new.description,''),'Legacy fee');
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_invoice_fields_trg on public.fee_invoices;
create trigger mggu_sync_legacy_invoice_fields_trg
before insert or update on public.fee_invoices
for each row execute function public.mggu_sync_legacy_invoice_fields();

-- Repair legacy SECURITY DEFINER functions already present in this project.
-- These functions were identified by the pre-migration audit with search_path=public.
-- Put pg_catalog first before the final security verification.
alter function public.mggu_handle_new_user()
  set search_path = pg_catalog, public;
alter function public.mggu_is_college()
  set search_path = pg_catalog, public;

-- Fail closed if required module tables are missing RLS or privileged functions
-- were created without a controlled pg_catalog-first search_path.
do $mggu_verify$
declare
  v_unprotected text;
  v_unsafe_functions text;
begin
  select string_agg(c.relname, ', ' order by c.relname)
    into v_unprotected
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname = any(array[
      'registration_records','registration_renewal_history','registration_certificate_requests',
      'student_academic_records','student_document_requests','student_exam_results',
      'exam_hall_tickets','issued_documents','college_applications','colleges',
      'fee_invoices','fee_payments','exam_timetables','exam_question_papers',
      'exam_questions','exam_answer_sheets','exam_paper_distributions'
    ])
    and not c.relrowsecurity;
  if v_unprotected is not null then
    raise exception 'RLS is not enabled on required tables: %', v_unprotected;
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname)
    into v_unsafe_functions
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'mggu_%'
    and p.prosecdef
    and not exists (
      select 1 from unnest(coalesce(p.proconfig, array[]::text[])) cfg
      where cfg like 'search_path=pg_catalog%'
    );
  if v_unsafe_functions is not null then
    raise exception 'SECURITY DEFINER functions missing a pg_catalog-first search_path: %', v_unsafe_functions;
  end if;

  if exists (select 1 from public.issued_documents where status='revoked') then
    raise exception 'Legacy issued_documents status values were not normalized';
  end if;
end
$mggu_verify$;


-- Securely link a pre-created Auth account to an approved centre.
-- Auth account creation stays in Supabase Auth; no service-role key is exposed to the browser.
create or replace function public.mggu_link_college_user(
  p_college_id uuid,
  p_email text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_user_id uuid;
  v_college public.colleges%rowtype;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  if nullif(trim(coalesce(p_email,'')), '') is null then
    raise exception 'Enter the centre login email address';
  end if;

  select * into v_college
  from public.colleges
  where id = p_college_id
  for update;
  if not found then raise exception 'Centre record not found'; end if;
  if v_college.status <> 'active' then
    raise exception 'Only an approved active centre can be linked';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  order by u.created_at desc
  limit 1;
  if v_user_id is null then
    raise exception 'No Supabase Auth account found for this email. Create the centre login first.';
  end if;

  if exists (
    select 1 from public.student_profiles s where s.user_id = v_user_id
  ) then
    raise exception 'This account is already linked to a student profile. Create a separate centre login.';
  end if;

  if exists (
    select 1 from public.colleges c
    where c.user_id = v_user_id and c.id <> p_college_id
  ) then
    raise exception 'This account is already linked to another centre.';
  end if;

  if v_college.user_id is not null and v_college.user_id <> v_user_id then
    raise exception 'This centre is already linked to another login. Contact the administrator before changing it.';
  end if;

  update public.profiles
  set role = 'college',
      full_name = coalesce(nullif(full_name,''), v_college.owner_name),
      updated_at = now()
  where user_id = v_user_id;

  if not found then
    raise exception 'Auth account profile is missing. Recreate the account or contact support.';
  end if;

  update public.colleges
  set user_id = v_user_id, updated_at = now()
  where id = p_college_id;

  return jsonb_build_object(
    'success', true,
    'college_id', p_college_id,
    'college_code', v_college.college_code,
    'user_linked', true
  );
end;
$function$;

revoke all on function public.mggu_link_college_user(uuid,text) from public;
grant execute on function public.mggu_link_college_user(uuid,text) to authenticated;



-- Contact enquiry inbox: public may submit; only administrators may read or update.
alter table public.contact_messages enable row level security;
drop policy if exists mggu_contacts_public_insert on public.contact_messages;
create policy mggu_contacts_public_insert on public.contact_messages
for insert to anon, authenticated with check (
  length(trim(full_name)) between 2 and 160
  and length(trim(message)) between 2 and 5000
);
drop policy if exists mggu_contacts_admin_all on public.contact_messages;
create policy mggu_contacts_admin_all on public.contact_messages
for all to authenticated using (public.mggu_is_admin())
with check (public.mggu_is_admin());
grant insert on public.contact_messages to anon, authenticated;
grant select, update on public.contact_messages to authenticated;


commit;
;
  perform setval('public.mggu_student_no_seq', greatest(coalesce(v_student_max,0), 333), true);
  perform setval('public.mggu_roll_no_seq', greatest(coalesce(v_roll_max,0), 333), true);
end
$mggu_sequences$;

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
  -- Never attach an Admin or College login to a student record.
  if v_linked_user_id is not null and not exists (
    select 1 from public.profiles p
    where p.user_id = v_linked_user_id and lower(p.role) = 'student'
  ) then
    v_linked_user_id := null;
  end if;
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
    v_student_no := 'MGGV-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGV-' || to_char(current_date, 'YYYY') || '-' ||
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
-- Legacy issued-document compatibility must precede SQL verification function creation.
alter table public.issued_documents
  add column if not exists student_profile_id uuid,
  add column if not exists student_name text,
  add column if not exists course_name text,
  add column if not exists passing_year integer,
  add column if not exists issue_date date,
  add column if not exists remarks text,
  add column if not exists issued_by uuid references auth.users(id);

-- Normalize the legacy status vocabulary before applying the current workflow constraint.
-- Older installations used 'revoked'; the current portal uses 'cancelled'.
do $mggu$
declare v_constraint record;
begin
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.issued_documents'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.issued_documents drop constraint %I', v_constraint.conname);
  end loop;
end
$mggu$;
update public.issued_documents set status='cancelled' where status='revoked';
alter table public.issued_documents
  add constraint mggu_issued_documents_status_check
  check (status in ('draft','issued','cancelled'));
update public.issued_documents d
set student_profile_id=coalesce(d.student_profile_id,d.student_id),
    student_name=coalesce(nullif(d.student_name,''),s.full_name,'Legacy student'),
    course_name=coalesce(nullif(d.course_name,''),s.course_name,'Not specified'),
    issue_date=coalesce(d.issue_date,d.issued_at::date,current_date),
    issued_by=coalesce(d.issued_by,d.created_by)
from public.student_profiles s where s.id=d.student_id;
update public.issued_documents
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    issue_date=coalesce(issue_date,issued_at::date,current_date);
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




-- ============================================================
-- MGGU COLLEGE / FRANCHISE CENTRES
-- Applications are public-submittable; only University admins approve.
-- Centre users must be provisioned in Supabase Auth and assigned role='college'
-- by an administrator before they can sign in to the centre portal.
-- ============================================================
create table if not exists public.college_applications (
  id uuid primary key default gen_random_uuid(),
  application_no text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text not null,
  mobile text not null,
  email text,
  address text not null,
  district_state text not null,
  proposed_courses text,
  legal_document_reference text,
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','needs_correction')),
  admin_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);
create index if not exists mggu_college_applications_status_idx
  on public.college_applications(status, submitted_at desc);

create table if not exists public.colleges (
  id uuid primary key default gen_random_uuid(),
  college_code text not null unique,
  institution_name text not null,
  institution_type text,
  owner_name text,
  mobile text,
  email text,
  address text,
  district_state text,
  user_id uuid unique references auth.users(id) on delete set null,
  application_id uuid unique references public.college_applications(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  approved_at timestamptz,
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Legacy college compatibility: keep old labels and preserve records.
alter table public.colleges
  add column if not exists institution_name text,
  add column if not exists institution_type text,
  add column if not exists owner_name text,
  add column if not exists mobile text,
  add column if not exists district_state text,
  add column if not exists application_id uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by uuid,
  add column if not exists updated_at timestamptz not null default now();
alter table public.colleges drop constraint if exists colleges_status_check;
update public.colleges
set institution_name=coalesce(nullif(institution_name,''),nullif(college_name,''),'Legacy centre'),
    owner_name=coalesce(nullif(owner_name,''),nullif(contact_person,''),'Not recorded'),
    mobile=coalesce(nullif(mobile,''),phone),
    district_state=coalesce(nullif(district_state,''),concat_ws(', ',nullif(city,''),nullif(state,''))),
    college_code=coalesce(nullif(college_code,''),'MGGU-LEGACY-'||upper(substr(replace(id::text,'-',''),1,8))),
    status=case status when 'approved' then 'active' when 'rejected' then 'closed' else status end;
alter table public.colleges add constraint colleges_status_check
 check(status in ('pending','active','suspended','closed'));
create index if not exists mggu_colleges_status_idx on public.colleges(status, institution_name);
alter table public.college_applications enable row level security;
alter table public.colleges enable row level security;
drop policy if exists mggu_college_applications_public_insert on public.college_applications;
create policy mggu_college_applications_public_insert on public.college_applications
for insert to anon, authenticated with check (
  length(trim(institution_name)) between 2 and 180
  and length(trim(owner_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and length(trim(address)) between 5 and 500
  and length(trim(district_state)) between 2 and 180
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_college_applications_admin_all on public.college_applications;
create policy mggu_college_applications_admin_all on public.college_applications
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_admin_all on public.colleges;
create policy mggu_colleges_admin_all on public.colleges
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_colleges_centre_read on public.colleges;
create policy mggu_colleges_centre_read on public.colleges
for select to authenticated using (user_id = auth.uid() and status = 'active');
grant insert on public.college_applications to anon, authenticated;
grant select, update on public.college_applications to authenticated;
grant select, insert, update, delete on public.colleges to authenticated;

-- Fee ledger: invoices and recorded receipts. Payment gateway is deliberately not
-- simulated; online gateway integration requires provider credentials/webhooks later.
create table if not exists public.fee_invoices (
  id uuid primary key default gen_random_uuid(),
  invoice_no text not null unique,
  student_profile_id uuid references public.student_profiles(id) on delete set null,
  college_id uuid references public.colleges(id) on delete set null,
  student_name text not null,
  roll_no text,
  course_name text not null,
  academic_session text,
  fee_head text not null,
  amount_due numeric(12,2) not null check (amount_due >= 0),
  due_date date,
  status text not null default 'unpaid' check (status in ('unpaid','part_paid','paid','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
-- Legacy invoice compatibility: retain amount/student_id/application_id.
alter table public.fee_invoices
  add column if not exists student_profile_id uuid,
  add column if not exists college_id uuid,
  add column if not exists student_name text,
  add column if not exists roll_no text,
  add column if not exists course_name text,
  add column if not exists academic_session text,
  add column if not exists fee_head text,
  add column if not exists amount_due numeric(12,2),
  add column if not exists created_by uuid;
update public.fee_invoices i
set student_profile_id=coalesce(i.student_profile_id,i.student_id),
    student_name=coalesce(nullif(i.student_name,''),s.full_name,'Legacy student'),
    roll_no=coalesce(i.roll_no,s.roll_no),
    course_name=coalesce(nullif(i.course_name,''),s.course_name,'Not specified'),
    fee_head=coalesce(nullif(i.fee_head,''),nullif(i.description,''),'Legacy fee'),
    amount_due=coalesce(i.amount_due,i.amount,0),
    status=case i.status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else i.status end
from public.student_profiles s where s.id=i.student_id;
update public.fee_invoices
set student_profile_id=coalesce(student_profile_id,student_id),
    student_name=coalesce(nullif(student_name,''),'Legacy student'),
    course_name=coalesce(nullif(course_name,''),'Not specified'),
    fee_head=coalesce(nullif(fee_head,''),nullif(description,''),'Legacy fee'),
    amount_due=coalesce(amount_due,amount,0),
    status=case status when 'pending_verification' then 'unpaid' when 'refunded' then 'cancelled' else status end;
alter table public.fee_invoices alter column student_name set not null;
alter table public.fee_invoices alter column course_name set not null;
alter table public.fee_invoices alter column fee_head set not null;
alter table public.fee_invoices alter column amount_due set not null;
alter table public.fee_invoices drop constraint if exists fee_invoices_status_check;
alter table public.fee_invoices add constraint fee_invoices_status_check
 check(status in ('unpaid','part_paid','paid','cancelled'));
create index if not exists mggu_fee_invoice_student_profile_idx
 on public.fee_invoices(student_profile_id,created_at desc);
DO $mggu$
begin
 if not exists (select 1 from pg_constraint where conname='mggu_fee_invoice_student_profile_fk') then
  alter table public.fee_invoices add constraint mggu_fee_invoice_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete set null;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_issued_document_student_profile_fk') then
  alter table public.issued_documents add constraint mggu_issued_document_student_profile_fk
   foreign key(student_profile_id) references public.student_profiles(id) on delete restrict;
 end if;
 if not exists (select 1 from pg_constraint where conname='mggu_colleges_application_fk') then
  alter table public.colleges add constraint mggu_colleges_application_fk
   foreign key(application_id) references public.college_applications(id) on delete set null;
 end if;
end
$mggu$;

create table if not exists public.fee_payments (
  id uuid primary key default gen_random_uuid(),
  receipt_no text not null unique,
  invoice_id uuid not null references public.fee_invoices(id) on delete restrict,
  amount_paid numeric(12,2) not null check (amount_paid > 0),
  payment_date date not null default current_date,
  payment_method text not null check (payment_method in ('cash','upi','bank_transfer','card','cheque','other')),
  transaction_reference text,
  received_by uuid references auth.users(id),
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists mggu_fee_invoice_student_idx on public.fee_invoices(student_profile_id, created_at desc);
create index if not exists mggu_fee_invoice_college_idx on public.fee_invoices(college_id, created_at desc);
create index if not exists mggu_fee_payment_invoice_idx on public.fee_payments(invoice_id, payment_date desc);
alter table public.fee_invoices enable row level security;
alter table public.fee_payments enable row level security;
drop policy if exists mggu_fee_invoices_admin_all on public.fee_invoices;
create policy mggu_fee_invoices_admin_all on public.fee_invoices
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_payments_admin_all on public.fee_payments;
create policy mggu_fee_payments_admin_all on public.fee_payments
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_fee_invoices_student_read on public.fee_invoices;
create policy mggu_fee_invoices_student_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
drop policy if exists mggu_fee_payments_student_read on public.fee_payments;
create policy mggu_fee_payments_student_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.student_profiles s
    on s.id = i.student_profile_id
  where i.id = invoice_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.fee_invoices, public.fee_payments to authenticated;

-- Centre users can submit admission applications only for their own active centre.
drop policy if exists mggu_admissions_centre_insert on public.admission_applications;
create policy mggu_admissions_centre_insert on public.admission_applications
for insert to authenticated with check (
  college_id is not null
  and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
  and status = 'submitted' and reviewed_at is null and reviewed_by is null
);
drop policy if exists mggu_admissions_centre_read on public.admission_applications;
create policy mggu_admissions_centre_read on public.admission_applications
for select to authenticated using (
  college_id is not null and exists (select 1 from public.colleges c
    where c.id = college_id and c.user_id = auth.uid() and c.status = 'active')
);


-- College staff can view centre-specific records only after centre profile is linked.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (exists (
  select 1 from public.colleges c
  where c.id = college_id and c.user_id = auth.uid() and c.status = 'active'
));
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
  select 1 from public.fee_invoices i join public.colleges c on c.id = i.college_id
  where i.id = invoice_id and c.user_id = auth.uid() and c.status = 'active'
));

-- Examination timetable, paper bank, MCQ questions and submitted answer sheets.
create table if not exists public.exam_timetables (
  id uuid primary key default gen_random_uuid(),
  examination_name text not null,
  academic_session text,
  course_name text not null,
  semester_or_year text,
  subject_name text not null,
  paper_code text,
  exam_date date not null,
  start_time time not null,
  end_time time not null,
  exam_centre text,
  status text not null default 'draft' check (status in ('draft','published','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  constraint mggu_timetable_time_order check (end_time > start_time)
);
create index if not exists mggu_timetable_course_date_idx
  on public.exam_timetables(course_name, exam_date, start_time);
alter table public.exam_timetables enable row level security;
drop policy if exists mggu_timetable_admin_all on public.exam_timetables;
create policy mggu_timetable_admin_all on public.exam_timetables
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_timetable_student_read on public.exam_timetables;
create policy mggu_timetable_student_read on public.exam_timetables
for select to authenticated using (
  status = 'published' and exists (
    select 1 from public.student_profiles s
    where s.user_id = auth.uid() and s.course_name = exam_timetables.course_name
  )
);
grant select, insert, update, delete on public.exam_timetables to authenticated;

create table if not exists public.exam_question_papers (
  id uuid primary key default gen_random_uuid(),
  paper_code text unique,
  paper_title text not null,
  examination_name text,
  course_name text not null,
  subject_name text not null,
  academic_session text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  total_marks numeric(10,2),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_questions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  question_text text not null,
  option_a text not null,
  option_b text not null,
  option_c text,
  option_d text,
  correct_option text not null check (correct_option in ('A','B','C','D')),
  marks numeric(8,2) not null default 1 check (marks > 0),
  question_order integer not null default 1
);
create table if not exists public.exam_answer_sheets (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete restrict,
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb,
  marks_obtained numeric(10,2),
  evaluated_by uuid references auth.users(id),
  evaluated_at timestamptz,
  status text not null default 'submitted' check (status in ('draft','submitted','evaluated','published')),
  submitted_at timestamptz not null default now(),
  unique (paper_id, student_profile_id)
);
alter table public.exam_question_papers enable row level security;
alter table public.exam_questions enable row level security;
alter table public.exam_answer_sheets enable row level security;
drop policy if exists mggu_question_papers_admin_all on public.exam_question_papers;
create policy mggu_question_papers_admin_all on public.exam_question_papers
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_questions_admin_all on public.exam_questions;
create policy mggu_questions_admin_all on public.exam_questions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_admin_all on public.exam_answer_sheets;
create policy mggu_answer_sheets_admin_all on public.exam_answer_sheets
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_answer_sheets_student_read on public.exam_answer_sheets;
create policy mggu_answer_sheets_student_read on public.exam_answer_sheets
for select to authenticated using (exists (
  select 1 from public.student_profiles s
  where s.id = student_profile_id and s.user_id = auth.uid()
));
grant select, insert, update, delete on public.exam_question_papers, public.exam_questions, public.exam_answer_sheets to authenticated;

-- Student examination APIs: question keys are never exposed to student sessions.
create or replace function public.mggu_get_student_exam_papers()
returns table (id uuid, paper_title text, examination_name text, course_name text, subject_name text, academic_session text, duration_minutes integer, total_marks numeric)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select p.id,p.paper_title,p.examination_name,p.course_name,p.subject_name,p.academic_session,p.duration_minutes,p.total_marks
 from public.exam_question_papers p
 where p.status='published' and exists (
  select 1 from public.student_profiles s
  where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_get_student_exam_questions(p_paper_id uuid)
returns table (id uuid, question_text text, option_a text, option_b text, option_c text, option_d text, marks numeric, question_order integer)
language sql stable security definer set search_path=pg_catalog,public as $function$
 select q.id,q.question_text,q.option_a,q.option_b,q.option_c,q.option_d,q.marks,q.question_order
 from public.exam_questions q join public.exam_question_papers p on p.id=q.paper_id
 where p.id=p_paper_id and p.status='published' and exists (
  select 1 from public.student_profiles s where s.user_id=auth.uid() and s.course_name=p.course_name
 );
$function$;
create or replace function public.mggu_submit_student_exam(p_paper_id uuid,p_answers jsonb)
returns uuid
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_student uuid;
 v_result uuid;
 v_key text;
 v_value jsonb;
begin
 if auth.uid() is null then
   raise exception 'Sign in required' using errcode='42501';
 end if;
 select s.id into v_student
 from public.student_profiles s
 join public.exam_question_papers p on p.course_name=s.course_name
 where s.user_id=auth.uid() and p.id=p_paper_id and p.status='published'
 limit 1;
 if v_student is null then raise exception 'No eligible student profile or published paper'; end if;
 if p_answers is null or jsonb_typeof(p_answers) is distinct from 'object' then
   raise exception 'Answers must be a JSON object';
 end if;
 for v_key,v_value in select key,value from jsonb_each(p_answers) loop
   if v_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
     raise exception 'Invalid question identifier';
   end if;
   if jsonb_typeof(v_value) is distinct from 'string'
      or upper(v_value #>> '{}') not in ('A','B','C','D') then
     raise exception 'Each answer must be A, B, C or D';
   end if;
   if not exists (
     select 1 from public.exam_questions q
     where q.id=v_key::uuid and q.paper_id=p_paper_id
   ) then
     raise exception 'Answer contains a question not belonging to this paper';
   end if;
 end loop;
 insert into public.exam_answer_sheets(paper_id,student_profile_id,answers,status,submitted_at)
 values(p_paper_id,v_student,p_answers,'submitted',now())
 on conflict(paper_id,student_profile_id) do update
 set answers=excluded.answers,status='submitted',submitted_at=now(),
     marks_obtained=null,evaluated_by=null,evaluated_at=null
 where public.exam_answer_sheets.status='draft'
 returning id into v_result;
 if v_result is null then
   raise exception 'This examination has already been submitted';
 end if;
 return v_result;
end;
$function$;

revoke all on function public.mggu_get_student_exam_papers() from public;
revoke all on function public.mggu_get_student_exam_questions(uuid) from public;
revoke all on function public.mggu_submit_student_exam(uuid,jsonb) from public;
grant execute on function public.mggu_get_student_exam_papers() to authenticated;
grant execute on function public.mggu_get_student_exam_questions(uuid) to authenticated;
grant execute on function public.mggu_submit_student_exam(uuid,jsonb) to authenticated;





-- Examination paper distribution to approved centres.
create table if not exists public.exam_paper_distributions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.exam_question_papers(id) on delete cascade,
  college_id uuid not null references public.colleges(id) on delete cascade,
  exam_date date,
  delivery_note text,
  status text not null default 'assigned' check (status in ('assigned','released','cancelled')),
  assigned_by uuid references auth.users(id),
  assigned_at timestamptz not null default now(),
  unique (paper_id, college_id)
);
alter table public.exam_paper_distributions enable row level security;
drop policy if exists mggu_exam_distribution_admin_all on public.exam_paper_distributions;
create policy mggu_exam_distribution_admin_all on public.exam_paper_distributions
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());
drop policy if exists mggu_exam_distribution_centre_read on public.exam_paper_distributions;
create policy mggu_exam_distribution_centre_read on public.exam_paper_distributions
for select to authenticated using (exists (
 select 1 from public.colleges c where c.id=college_id and c.user_id=auth.uid() and c.status='active'
));
grant select, insert, update, delete on public.exam_paper_distributions to authenticated;

create sequence if not exists public.mggu_centre_code_seq start with 1;
create or replace function public.mggu_approve_college_application(
  p_application_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_app public.college_applications%rowtype;
  v_college public.colleges%rowtype;
  v_code text;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select * into v_app from public.college_applications
  where id = p_application_id for update;
  if not found then raise exception 'College application not found'; end if;
  if v_app.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;
  select * into v_college from public.colleges where application_id = p_application_id limit 1;
  if not found then
    v_code := 'MGGU-CENTRE-' || lpad(nextval('public.mggu_centre_code_seq')::text, 5, '0');
    insert into public.colleges (
      college_code, institution_name, institution_type, owner_name,
      mobile, email, address, district_state, application_id,
      status, approved_at, approved_by
    ) values (
      v_code, v_app.institution_name, v_app.institution_type, v_app.owner_name,
      v_app.mobile, v_app.email, v_app.address, v_app.district_state,
      v_app.id, 'active', now(), v_admin
    ) returning * into v_college;
  else
    update public.colleges set status='active', approved_at=now(), approved_by=v_admin,
      updated_at=now() where id=v_college.id returning * into v_college;
  end if;
  update public.college_applications set status='approved',
    admin_note=nullif(trim(coalesce(p_admin_note,'')),''),
    reviewed_at=now(), reviewed_by=v_admin
  where id=p_application_id;
  return jsonb_build_object('success',true,'application_id',p_application_id,
    'college_id',v_college.id,'college_code',v_college.college_code,
    'status',v_college.status,'user_linked',v_college.user_id is not null);
end;
$function$;
revoke all on function public.mggu_approve_college_application(uuid,text) from public;
grant execute on function public.mggu_approve_college_application(uuid,text) to authenticated;




create or replace function public.mggu_verify_college(p_reference text)
returns table (
  reference_no text,
  institution_name text,
  status text,
  district_state text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select a.application_no, a.institution_name, a.status, a.district_state
  from public.college_applications a
  where upper(a.application_no) = upper(trim(p_reference))
  union all
  select c.college_code, c.institution_name, c.status, c.district_state
  from public.colleges c
  where upper(c.college_code) = upper(trim(p_reference))
  limit 1;
$function$;
revoke all on function public.mggu_verify_college(text) from public;
grant execute on function public.mggu_verify_college(text) to anon, authenticated;



-- Allow approved centres to read only fee records assigned to their own centre.
drop policy if exists mggu_fee_invoices_centre_read on public.fee_invoices;
create policy mggu_fee_invoices_centre_read on public.fee_invoices
for select to authenticated using (
 college_id is not null and exists (
  select 1 from public.colleges c
  where c.id=fee_invoices.college_id and c.user_id=auth.uid() and c.status='active'
 )
);
drop policy if exists mggu_fee_payments_centre_read on public.fee_payments;
create policy mggu_fee_payments_centre_read on public.fee_payments
for select to authenticated using (exists (
 select 1 from public.fee_invoices i join public.colleges c on c.id=i.college_id
 where i.id=fee_payments.invoice_id and c.user_id=auth.uid() and c.status='active'
));


-- Atomic fee payment recording: lock invoice, validate balance, insert receipt,
-- and update invoice status in one database transaction.
create or replace function public.mggu_record_fee_payment(
 p_invoice_id uuid,
 p_receipt_no text,
 p_amount_paid numeric,
 p_payment_date date,
 p_payment_method text,
 p_transaction_reference text default null,
 p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $function$
declare
 v_invoice public.fee_invoices%rowtype;
 v_paid numeric(12,2);
 v_payment_id uuid;
 v_status text;
begin
 if auth.uid() is null or not public.mggu_is_admin() then
   raise exception 'Administrator access required' using errcode='42501';
 end if;
 if p_receipt_no is null or length(trim(p_receipt_no)) not between 5 and 80 then
   raise exception 'A valid receipt number is required';
 end if;
 if p_amount_paid is null or p_amount_paid<=0 then
   raise exception 'Payment amount must be greater than zero';
 end if;
 if p_payment_method not in ('cash','upi','bank_transfer','card','cheque','other') then
   raise exception 'Invalid payment method';
 end if;
 select * into v_invoice from public.fee_invoices
 where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if v_invoice.status='cancelled' then raise exception 'Cancelled invoices cannot receive payments'; end if;
 select coalesce(sum(amount_paid),0) into v_paid
 from public.fee_payments where invoice_id=p_invoice_id;
 if round(v_paid+p_amount_paid,2)>v_invoice.amount_due then
   raise exception 'Payment exceeds outstanding invoice balance';
 end if;
 insert into public.fee_payments(
   receipt_no,invoice_id,amount_paid,payment_date,payment_method,
   transaction_reference,received_by,notes
 ) values (
   trim(p_receipt_no),p_invoice_id,p_amount_paid,coalesce(p_payment_date,current_date),
   p_payment_method,nullif(trim(coalesce(p_transaction_reference,'')),''),
   auth.uid(),nullif(trim(coalesce(p_notes,'')),'')
 ) returning id into v_payment_id;
 v_status:=case when round(v_paid+p_amount_paid,2)>=v_invoice.amount_due then 'paid' else 'part_paid' end;
 update public.fee_invoices set status=v_status where id=p_invoice_id;
 return jsonb_build_object('success',true,'payment_id',v_payment_id,
   'receipt_no',trim(p_receipt_no),'status',v_status,
   'total_paid',round(v_paid+p_amount_paid,2),
   'balance',greatest(0,v_invoice.amount_due-(v_paid+p_amount_paid)));
end;
$function$;
revoke all on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) from public;
grant execute on function public.mggu_record_fee_payment(uuid,text,numeric,date,text,text,text) to authenticated;



-- Bidirectional aliases satisfy legacy NOT NULL columns in pre-existing tables.
create or replace function public.mggu_sync_legacy_college_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.institution_name:=coalesce(nullif(new.institution_name,''),nullif(new.college_name,''));
 new.college_name:=coalesce(nullif(new.college_name,''),nullif(new.institution_name,''));
 new.owner_name:=coalesce(nullif(new.owner_name,''),nullif(new.contact_person,''));
 new.contact_person:=coalesce(nullif(new.contact_person,''),nullif(new.owner_name,''));
 new.mobile:=coalesce(nullif(new.mobile,''),nullif(new.phone,''));
 new.phone:=coalesce(nullif(new.phone,''),nullif(new.mobile,''));
 new.district_state:=coalesce(nullif(new.district_state,''),concat_ws(', ',nullif(new.city,''),nullif(new.state,'')));
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_college_fields_trg on public.colleges;
create trigger mggu_sync_legacy_college_fields_trg
before insert or update on public.colleges
for each row execute function public.mggu_sync_legacy_college_fields();

create or replace function public.mggu_sync_legacy_invoice_fields()
returns trigger language plpgsql set search_path=pg_catalog,public as $function$
begin
 new.amount:=coalesce(new.amount,new.amount_due,0);
 new.amount_due:=coalesce(new.amount_due,new.amount,0);
 new.student_id:=coalesce(new.student_id,new.student_profile_id);
 new.student_profile_id:=coalesce(new.student_profile_id,new.student_id);
 new.description:=coalesce(nullif(new.description,''),nullif(new.fee_head,''));
 new.fee_head:=coalesce(nullif(new.fee_head,''),nullif(new.description,''),'Legacy fee');
 return new;
end;
$function$;
drop trigger if exists mggu_sync_legacy_invoice_fields_trg on public.fee_invoices;
create trigger mggu_sync_legacy_invoice_fields_trg
before insert or update on public.fee_invoices
for each row execute function public.mggu_sync_legacy_invoice_fields();

-- Repair legacy SECURITY DEFINER functions already present in this project.
-- These functions were identified by the pre-migration audit with search_path=public.
-- Put pg_catalog first before the final security verification.
alter function public.mggu_handle_new_user()
  set search_path = pg_catalog, public;
alter function public.mggu_is_college()
  set search_path = pg_catalog, public;

-- Fail closed if required module tables are missing RLS or privileged functions
-- were created without a controlled pg_catalog-first search_path.
do $mggu_verify$
declare
  v_unprotected text;
  v_unsafe_functions text;
begin
  select string_agg(c.relname, ', ' order by c.relname)
    into v_unprotected
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname = any(array[
      'registration_records','registration_renewal_history','registration_certificate_requests',
      'student_academic_records','student_document_requests','student_exam_results',
      'exam_hall_tickets','issued_documents','college_applications','colleges',
      'fee_invoices','fee_payments','exam_timetables','exam_question_papers',
      'exam_questions','exam_answer_sheets','exam_paper_distributions'
    ])
    and not c.relrowsecurity;
  if v_unprotected is not null then
    raise exception 'RLS is not enabled on required tables: %', v_unprotected;
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname)
    into v_unsafe_functions
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'mggu_%'
    and p.prosecdef
    and not exists (
      select 1 from unnest(coalesce(p.proconfig, array[]::text[])) cfg
      where cfg like 'search_path=pg_catalog%'
    );
  if v_unsafe_functions is not null then
    raise exception 'SECURITY DEFINER functions missing a pg_catalog-first search_path: %', v_unsafe_functions;
  end if;

  if exists (select 1 from public.issued_documents where status='revoked') then
    raise exception 'Legacy issued_documents status values were not normalized';
  end if;
end
$mggu_verify$;


-- Securely link a pre-created Auth account to an approved centre.
-- Auth account creation stays in Supabase Auth; no service-role key is exposed to the browser.
create or replace function public.mggu_link_college_user(
  p_college_id uuid,
  p_email text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin uuid := auth.uid();
  v_user_id uuid;
  v_college public.colleges%rowtype;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  if nullif(trim(coalesce(p_email,'')), '') is null then
    raise exception 'Enter the centre login email address';
  end if;

  select * into v_college
  from public.colleges
  where id = p_college_id
  for update;
  if not found then raise exception 'Centre record not found'; end if;
  if v_college.status <> 'active' then
    raise exception 'Only an approved active centre can be linked';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  order by u.created_at desc
  limit 1;
  if v_user_id is null then
    raise exception 'No Supabase Auth account found for this email. Create the centre login first.';
  end if;

  if exists (
    select 1 from public.student_profiles s where s.user_id = v_user_id
  ) then
    raise exception 'This account is already linked to a student profile. Create a separate centre login.';
  end if;

  if exists (
    select 1 from public.colleges c
    where c.user_id = v_user_id and c.id <> p_college_id
  ) then
    raise exception 'This account is already linked to another centre.';
  end if;

  if v_college.user_id is not null and v_college.user_id <> v_user_id then
    raise exception 'This centre is already linked to another login. Contact the administrator before changing it.';
  end if;

  update public.profiles
  set role = 'college',
      full_name = coalesce(nullif(full_name,''), v_college.owner_name),
      updated_at = now()
  where user_id = v_user_id;

  if not found then
    raise exception 'Auth account profile is missing. Recreate the account or contact support.';
  end if;

  update public.colleges
  set user_id = v_user_id, updated_at = now()
  where id = p_college_id;

  return jsonb_build_object(
    'success', true,
    'college_id', p_college_id,
    'college_code', v_college.college_code,
    'user_linked', true
  );
end;
$function$;

revoke all on function public.mggu_link_college_user(uuid,text) from public;
grant execute on function public.mggu_link_college_user(uuid,text) to authenticated;



-- Contact enquiry inbox: public may submit; only administrators may read or update.
alter table public.contact_messages enable row level security;
drop policy if exists mggu_contacts_public_insert on public.contact_messages;
create policy mggu_contacts_public_insert on public.contact_messages
for insert to anon, authenticated with check (
  length(trim(full_name)) between 2 and 160
  and length(trim(message)) between 2 and 5000
);
drop policy if exists mggu_contacts_admin_all on public.contact_messages;
create policy mggu_contacts_admin_all on public.contact_messages
for all to authenticated using (public.mggu_is_admin())
with check (public.mggu_is_admin());
grant insert on public.contact_messages to anon, authenticated;
grant select, update on public.contact_messages to authenticated;


commit;
