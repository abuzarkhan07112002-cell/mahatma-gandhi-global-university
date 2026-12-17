-- MGGU CORPORATION / EXTERNAL REGISTRATION APPROVAL TRACKER
-- Additive-only migration. Creates an internal submission tracker.
-- It does NOT issue a Government/Corporation certificate or represent external approval.
begin;

create table if not exists public.external_registration_submissions (
  id uuid primary key default gen_random_uuid(),
  application_no text not null unique,
  corporation_name text not null,
  college_registration_no text not null,
  college_roll_no text not null,
  student_name text not null,
  course_name text,
  institution_name text not null,
  submitted_at date,
  external_reference_no text,
  external_status text not null default 'draft'
    check (external_status in ('draft','prepared','submitted','under_review','approved','rejected','needs_correction')),
  external_certificate_no text,
  external_approval_date date,
  external_certificate_storage_path text,
  admin_notes text,
  created_by uuid references auth.users(id),
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
 );

alter table public.external_registration_submissions
  drop constraint if exists external_approval_date_required;
alter table public.external_registration_submissions
  drop constraint if exists external_approval_evidence_required;
alter table public.external_registration_submissions
  add constraint external_approval_evidence_required check (
    external_status <> 'approved' or (
      external_approval_date is not null
      and nullif(btrim(external_certificate_no), '') is not null
      and nullif(btrim(external_certificate_storage_path), '') is not null
    )
  );

create index if not exists external_reg_submissions_status_idx
  on public.external_registration_submissions(external_status, created_at desc);
create index if not exists external_reg_submissions_regno_idx
  on public.external_registration_submissions(college_registration_no, college_roll_no);

alter table public.external_registration_submissions enable row level security;
drop policy if exists mggu_external_reg_admin_all on public.external_registration_submissions;
create policy mggu_external_reg_admin_all
on public.external_registration_submissions
for all to authenticated
using (public.mggu_is_admin())
with check (public.mggu_is_admin());

grant select, insert, update, delete on public.external_registration_submissions to authenticated;
commit;
