-- HISTORICAL MODULE FILE — DO NOT RUN SEPARATELY.
-- Its contents are incorporated into MGGU_MASTER_SUPABASE_MIGRATION.sql.
-- Run only the single reviewed master migration after backup and schema confirmation.

begin;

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

commit;
