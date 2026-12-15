# MGGU Website Audit — 15 December 2026

यह GitHub source-code audit summary है; live production verification नहीं।

## GitHub में connected modules
- Admission enquiry, admin approval and student profile linking
- Admin, student and college login role checks
- Student academic records and document requests
- Private student photograph storage policies
- Registration records, renewal history and public limited verification
- Fee invoices and atomic administrator-entered payment receipts
- College/franchise application, approval and centre-scoped records
- Timetable, question papers, online MCQ exam submission, paper distribution, hall tickets and results

## Remaining work before production
- Existing Supabase schema reconciliation with the consolidated migration
- Live migration and role/RLS/storage testing
- End-to-end workflows across admin, student and college accounts
- Automatic timetable-to-hall-ticket population
- Auth provisioning workflow for student and centre accounts
- Course/fee reconciliation against the approved prospectus
- Full navigation/link/mobile/browser audit

## Limitations
- The master SQL has not been executed in the live Supabase project.
- Online payment gateway/webhook is not implemented; payments are entered by an administrator.
- Hall tickets are currently generated manually.
- The website does not establish legal recognition or degree-awarding authority.

Do not enter real student data or collect fees until the live migration and security tests pass. Never commit service_role keys, passwords or private student data.
