-- MGGU LIVE MIGRATION PREFLIGHT (READ ONLY)
-- Prepared against the live schema audit CSV supplied on 16 Dec 2026.
-- This query does NOT modify tables, rows, policies, functions, or storage.
-- Run in the exact MGGU production project's Supabase SQL Editor.
-- Export results as CSV. It returns aggregate counts only; no student PII.
--
-- Purpose:
-- 1. Quantify legacy rows the Master Migration would normalize.
-- 2. Detect unexpected status values and missing relationship targets.
-- 3. Check whether existing required module tables are populated.
-- 4. Provide evidence before deciding whether the Master Migration is safe.
--
-- Do NOT run MGGU_MASTER_SUPABASE_MIGRATION.sql until this report is reviewed.

with checks as (
  select 'issued_documents'::text as area,
         'rows_total'::text as check_name,
         count(*)::bigint as affected_rows,
         'Total issued document rows'::text as note
  from public.issued_documents

  union all
  select 'issued_documents','status_revoked_to_cancelled',count(*),
         'Rows whose status will change from revoked to cancelled'
  from public.issued_documents where status='revoked'

  union all
  select 'issued_documents','student_profile_id_to_backfill',count(*),
         'Rows with student_profile_id missing but student_id present'
  from public.issued_documents where student_profile_id is null and student_id is not null

  union all
  select 'issued_documents','student_profile_id_missing_both',count(*),
         'Rows with both student_profile_id and student_id missing'
  from public.issued_documents where student_profile_id is null and student_id is null

  union all
  select 'issued_documents','unexpected_status',count(*),
         'Statuses outside draft, issued, cancelled, revoked'
  from public.issued_documents
  where status is null or status not in ('draft','issued','cancelled','revoked')

  union all
  select 'fee_invoices','rows_total',count(*),
         'Total fee invoice rows'
  from public.fee_invoices

  union all
  select 'fee_invoices','status_normalization',count(*),
         'Rows whose status will change: pending_verification to unpaid, refunded to cancelled'
  from public.fee_invoices where status in ('pending_verification','refunded')

  union all
  select 'fee_invoices','unexpected_status',count(*),
         'Statuses outside unpaid, part_paid, paid, cancelled, pending_verification, refunded'
  from public.fee_invoices
  where status is null or status not in ('unpaid','part_paid','paid','cancelled','pending_verification','refunded')

  union all
  select 'fee_invoices','amount_due_backfill',count(*),
         'Rows where amount_due is null and legacy amount will be copied (or defaulted to zero)'
  from public.fee_invoices where amount_due is null

  union all
  select 'fee_invoices','student_name_backfill',count(*),
         'Rows where student_name is null or blank and migration will fill a fallback'
  from public.fee_invoices where student_name is null or btrim(student_name)=''

  union all
  select 'fee_invoices','course_name_backfill',count(*),
         'Rows where course_name is null or blank and migration will fill a fallback'
  from public.fee_invoices where course_name is null or btrim(course_name)=''

  union all
  select 'fee_invoices','fee_head_backfill',count(*),
         'Rows where fee_head is null or blank and migration will fill from description or Legacy fee'
  from public.fee_invoices where fee_head is null or btrim(fee_head)=''

  union all
  select 'fee_invoices','student_profile_id_backfill',count(*),
         'Rows with student_profile_id missing but student_id present'
  from public.fee_invoices where student_profile_id is null and student_id is not null

  union all
  select 'fee_invoices','student_profile_id_missing_both',count(*),
         'Rows with both student_profile_id and student_id missing'
  from public.fee_invoices where student_profile_id is null and student_id is null

  union all
  select 'colleges','rows_total',count(*),
         'Total college/centre rows'
  from public.colleges

  union all
  select 'colleges','status_approved_to_active',count(*),
         'Rows whose status will change from approved to active'
  from public.colleges where status='approved'

  union all
  select 'colleges','status_rejected_to_closed',count(*),
         'Rows whose status will change from rejected to closed'
  from public.colleges where status='rejected'

  union all
  select 'colleges','unexpected_status',count(*),
         'Statuses outside pending, active, suspended, closed, approved, rejected'
  from public.colleges
  where status is null or status not in ('pending','active','suspended','closed','approved','rejected')

  union all
  select 'colleges','institution_name_backfill',count(*),
         'Rows where institution_name is missing/blank and will be filled from legacy college_name or fallback'
  from public.colleges where institution_name is null or btrim(institution_name)=''

  union all
  select 'colleges','owner_name_backfill',count(*),
         'Rows where owner_name is missing/blank and will be filled from contact_person or fallback'
  from public.colleges where owner_name is null or btrim(owner_name)=''

  union all
  select 'colleges','mobile_backfill',count(*),
         'Rows where mobile is null and will be copied from legacy phone'
  from public.colleges where mobile is null and phone is not null

  union all
  select 'colleges','district_state_backfill',count(*),
         'Rows where district_state is missing and will be composed from city/state'
  from public.colleges where district_state is null or btrim(district_state)=''

  union all
  select 'registration_records','rows_total',count(*),
         'Existing registration records; table creation in Master SQL will be skipped'
  from public.registration_records

  union all
  select 'registration_certificate_requests','rows_total',count(*),
         'Existing certificate requests; table creation in Master SQL will be skipped'
  from public.registration_certificate_requests

  union all
  select 'student_academic_records','rows_total',count(*),
         'Existing academic records; table creation in Master SQL will be skipped'
  from public.student_academic_records

  union all
  select 'student_document_requests','rows_total',count(*),
         'Existing document requests; table creation in Master SQL will be skipped'
  from public.student_document_requests

  union all
  select 'student_exam_results','rows_total',count(*),
         'Existing exam results; table creation in Master SQL will be skipped'
  from public.student_exam_results

  union all
  select 'exam_hall_tickets','rows_total',count(*),
         'Existing hall tickets; table creation in Master SQL will be skipped'
  from public.exam_hall_tickets

  union all
  select 'exam_paper_distributions','rows_total',count(*),
         'Existing exam distributions; table creation in Master SQL will be skipped'
  from public.exam_paper_distributions
)
select area, check_name, affected_rows, note
from checks
order by area, check_name;
