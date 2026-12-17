MGGU WEBSITE — PROJECT GUIDE (15 DECEMBER 2026)

Repository: https://github.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university
Branch: main
Website preview: https://abuzarkhan07112002-cell.github.io/mahatma-gandhi-global-university/

PROJECT STATUS
- Detailed review and remaining verification items: PROJECT_STATUS_HINDI.md.

SUPABASE
- Browser client is configured in app.js with the project's publishable key.
- Never place service_role/secret keys or passwords in browser files or this public repository.
- One consolidated migration is maintained at MGGU_MASTER_SUPABASE_MIGRATION.sql.
- A read-only one-shot audit query is at MGGU_ONE_TIME_DATABASE_SCHEMA_AUDIT.sql.
- The owner supplied a 399-object schema audit CSV. It shows legacy fee_invoices, colleges and issued_documents structures already exist.
- LIVE UPDATE (16 Dec 2026): owner reports the consolidated Master SQL was run successfully; SQL Editor showed “Success. No rows returned” at COMMIT, and the owner’s Table Editor screenshots show the new module tables. Do not rerun the Master SQL. Runtime Auth/RLS/storage/workflow tests are still pending.
- FOLLOW-UP FIX (17 Dec 2026): the Master SQL source now includes the shared-login-safe `mggu_approve_admission` function. The already-executed live database is NOT changed by editing this repository file. To update the live database, run only `MGGU_FIX_SHARED_LOGIN_ADMISSION_APPROVAL.sql` in the correct Supabase SQL Editor after reviewing it; do not rerun the Master SQL. This patch changes the approval function only and preserves existing student rows.
- SECURITY BLOCKER: the supplied live schema audit reported TRUNCATE/REFERENCES/TRIGGER privileges for anon/authenticated on 14 public tables. `MGGU_LIVE_PRIVILEGE_HARDENING.sql` revokes only those unnecessary privileges and includes a verification query. Its execution on the live database is NOT verified. Before production data, run this script in the correct Supabase SQL Editor and confirm the verification query returns zero rows.
- Next verification: test admin, student and college logins plus admission, fees, documents, examination and storage workflows on the deployed site. See PROJECT_STATUS_HINDI.md.
- Do not run any older individual migration files separately.

PRODUCTION LIMITS
- Do not enter real student data or collect fees until migration succeeds and admin/student/college RLS and storage tests pass.
- Payment gateway/webhook is not implemented; fee receipt workflow records administrator-entered payments.
- Hall tickets can be prefilled from published course timetables; the administrator must verify centre, room and seat details.
- Auth account provisioning requires secure administrator action.
- Course catalogue and fees must be reconciled with the approved prospectus.
- Website code does not establish statutory recognition or authority to award qualifications.
- Hosting/domain and live database verification remain separate deployment steps.

VALIDATION
- GitHub Actions workflow `.github/workflows/validate.yml` checks SQL syntax and local HTML href/src targets on pushes and pull requests. The first workflow run passed. This is a static check, not a live Supabase security or end-to-end test.
