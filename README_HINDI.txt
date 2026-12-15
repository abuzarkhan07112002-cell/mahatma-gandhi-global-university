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
- HOLD: the master migration contains legacy data/constraint changes and has NOT been approved for execution against the current live schema. Do not run it until the latest read-only live schema audit is compared and a reviewed migration is issued.
- Owner's only immediate action is documented in OWNER_FINAL_STEPS_HINDI.md: run MGGU_ONE_TIME_DATABASE_SCHEMA_AUDIT.sql (read-only) and upload the CSV result for review.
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
