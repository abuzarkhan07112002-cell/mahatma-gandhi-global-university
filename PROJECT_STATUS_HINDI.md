# MGGU Project Status — 15 December 2026

## Repository work reviewed

Repository: https://github.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university
Branch: main

### Code modules connected to Supabase (source inspection only)
- Public admission form: `admission_applications`.
- Admin admission review: `admission_applications` and RPC `mggu_approve_admission`.
- Student login/profile: Supabase Auth, `profiles`, `student_profiles`.
- College application and centre login: `college_applications`, `colleges`, RPCs `mggu_approve_college_application` and `mggu_link_college_user`.
- Registration lookup and requests: `registration_records`, `registration_certificate_requests`, `registration_renewal_history`, RPC `mggu_public_registration_lookup`.
- Examination pages: `exam_timetables`, `exam_question_papers`, `exam_questions`, `exam_answer_sheets`, `student_exam_results`, `exam_hall_tickets`, and online-exam RPCs.
- Fees: `fee_invoices`, `fee_payments`; the current implementation records administrator-entered payments, not gateway transactions.
- Student photograph and document request pages use private storage / student-owned request records.

These are source-code observations. They do not prove that the live database currently contains matching objects or that runtime requests succeed.

## Live database update — 16 December 2026

The owner reports that the consolidated Master SQL was run in the intended Supabase project. The SQL Editor screenshot showed “Success. No rows returned” at the final COMMIT. Follow-up Table Editor screenshots show the new module tables, including registration_records, registration_renewal_history, student_academic_records, student_document_requests, student_exam_results, exam_hall_tickets, exam_question_papers, exam_questions, fee_payments and college_applications. The student_profiles table visibly contains two records.

### Follow-up source fix — 17 December 2026
A source review found that the Master SQL's original `mggu_approve_admission` function did not safely handle an existing student login/profile already linked to another admission. It could attempt a duplicate `student_profiles.user_id` insert and fail approval. The Master SQL source has now been updated to match the safer shared-login implementation. This repository edit does not change the live database. For the already-migrated live project, apply only `MGGU_FIX_SHARED_LOGIN_ADMISSION_APPROVAL.sql` in the intended Supabase SQL Editor; do not rerun the Master SQL. The patch preserves existing student rows and avoids transferring a login already attached to a different admission.

This is evidence that the SQL execution completed and the listed tables are visible; it is not a substitute for runtime verification of each RPC, policy, storage rule, Auth role or user workflow. Do not rerun the Master SQL. Preserve the existing student/document/exam records.

## Production security blocker — live privilege hardening
The live schema audit used to prepare the project found TRUNCATE, REFERENCES and TRIGGER table privileges granted to `anon` and `authenticated` on 14 public tables. TRUNCATE can bypass row-level security. The repository contains `MGGU_LIVE_PRIVILEGE_HARDENING.sql`, which revokes only these three unnecessary privileges and includes a verification query. Current repository evidence does not prove that this script has been executed on the live project. Treat it as a production blocker: run it in the correct Supabase SQL Editor and confirm the verification query returns zero rows before using real student data or collecting fees.

## Next verification
- Test admin login and verify admin-only dashboard access.
- Test a student login and confirm only that student's profile, document requests, results and hall ticket are visible.
- Test college login and centre-specific admission/fee access.
- Test public admission and college application submission.
- Test document/registration verification and photo storage access.
- Check browser console/network errors on the deployed GitHub Pages site.
- Do not use real student data, collect live fees or issue official qualification documents until these checks pass.

## Critical database compatibility finding

The consolidated `MGGU_MASTER_SUPABASE_MIGRATION.sql` is not purely additive. It drops/recreates selected policies and constraints, alters selected legacy tables and includes UPDATE statements. The owner has since reported successful execution in the intended project and shared screenshots of the SQL Editor success state and created module tables. Therefore the previous pre-execution HOLD is historical and should not be treated as the current instruction. Do NOT rerun the Master SQL. Runtime testing of the live Auth roles, RLS, RPCs, storage and user workflows remains outstanding.

## Work completed in this review
- Added a live-schema compatibility warning at the top of the Master SQL and corrected its scope description.
- Updated the owner steps and README to prevent accidental execution of an unreviewed migration.
- Corrected the read-only audit query to exclude PostgreSQL aggregate/window routines from `pg_get_functiondef`, avoiding unsupported routine-definition lookups.
- Inspected key page-to-table and page-to-RPC references across admissions, students, colleges, registration, fees, and examinations.

## Not verified / not production-complete
- Live Supabase schema comparison and migration execution.
- Real Admin / Student / College Auth login and role isolation.
- Admission approval creating one student profile and unique student/roll numbers in the live database.
- Student photo upload, private storage access, and document downloads.
- Live fee receipt and payment balance workflow.
- Exam submission, evaluation, result publication, and hall-ticket visibility.
- End-to-end tests against the deployed GitHub Pages site and Supabase project.
- Custom domain, HTTPS, email redirect configuration, and online payment gateway.

## Runtime test boundary
The repository and GitHub Actions can be inspected remotely, and static validation has passed. The current browsing environment could not load the GitHub Pages deployment, and no authorized interactive browser session or Supabase admin connector is available here. Consequently no claim is made that an actual Admin login, private dashboard query, or live database mutation has been tested. To complete those authenticated checks, an authorized owner-operated browser session is required; never send passwords, OTPs, database credentials or secret keys in chat.

Do not use real student data, collect live fees, or issue official qualification documents until the database migration and role/RLS/storage tests are complete. Website code and generated templates do not establish statutory recognition or degree-awarding authority.
