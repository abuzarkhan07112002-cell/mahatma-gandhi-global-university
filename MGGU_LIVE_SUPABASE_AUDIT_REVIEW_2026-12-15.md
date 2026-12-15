# MGGU Live Supabase Audit Review — 15 December 2026

## Audit received
Reviewed the owner-exported CSV `Supabase Snippet Untitled query (13).csv` in this conversation. This is a schema/security metadata export, not a live application test and not a data-row export.

## Positive compatibility findings
- 32 tables in the `public` schema were listed; all 32 have Row Level Security enabled.
- 67 RLS policies were listed.
- 20 triggers were listed, including the Auth signup trigger `mggu_on_auth_user_created`.
- The private storage bucket `mggu-student-photos` exists.
- The live schema contains the expected compatibility columns used by the current master migration in `issued_documents`, `colleges`, and `fee_invoices`:
  - `issued_documents`: `student_id`, `student_profile_id`, `created_by`, `issued_at`, `document_type`, `status`, `issue_date`, `valid_until`.
  - `colleges`: `college_name`, `institution_name`, `contact_person`, `owner_name`, `phone`, `mobile`, `city`, `state`, `district_state`, `user_id`, `application_id`.
  - `fee_invoices`: `amount`, `amount_due`, `student_id`, `student_profile_id`, `description`, `fee_head`, `college_id`, `status`.
- All 16 public SECURITY DEFINER functions in the export have a `pg_catalog`-first `search_path` configuration.

## Critical privilege finding
The export shows `TRUNCATE`, `REFERENCES`, and `TRIGGER` privileges granted to both `anon` and `authenticated` on 14 public tables. `TRUNCATE` is not protected by row-level security. This is an unnecessary privilege for the website's browser workflows and should be revoked. The attached hardening SQL revokes only those three privileges from `anon` and `authenticated` on public tables; it leaves normal DML grants and RLS policies unchanged.

The export also lists anonymous DELETE privileges on selected internal `storage` tables. Do not manually alter Supabase-managed Storage table grants based solely on this report; Storage has its own API/policy integration and needs separate controlled review.

## Master migration compatibility status
The live schema's required legacy columns match the specific compatibility fields inspected in the current `MGGU_MASTER_SUPABASE_MIGRATION.sql`. The export does not include table row contents, so it cannot establish:
- whether legacy `issued_documents` rows contain `status='revoked'`;
- whether existing records need normalization;
- whether constraints will accept every update;
- whether RPCs and front-end flows execute correctly with real Auth users.

Therefore the Master migration remains on HOLD pending a database backup and a controlled execution plan. Do not treat this schema match as permission to run it immediately.

## Still unverified
- Actual row data and migration side effects.
- Runtime Auth sign-in and role isolation for admin/student/college users.
- Admission approval, student linking, unique number generation, document issuance/download.
- Fee payment RPC and receipt/balance calculations.
- Exam paper access, submission, evaluation, result publication, and hall tickets.
- Storage upload/download authorization.
- End-to-end tests against the deployed site.

## Next safe sequence
1. Take a fresh Supabase backup.
2. Review and apply `MGGU_LIVE_PRIVILEGE_HARDENING.sql`; confirm its verification query returns zero rows.
3. Reconcile the Master migration's data-normalization statements against live records before running the full migration.
4. Execute the migration only in a controlled maintenance window, then run runtime tests.

Never share service-role keys, database passwords, OTPs, or private student records in chat.
