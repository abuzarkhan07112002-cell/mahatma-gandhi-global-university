# Mahatma Gandhi Global Vidyapeeth

Official website, admission enquiry, student services, college/centre portal, examination and administration modules.

Public website domain: https://mahatmagandhiglobalvidhyapeeth.in

## Course catalogue

The admission enquiry form reads published programmes from the Supabase `public.courses` table. The reproducible seed script is [MGGU_COURSE_CATALOG_SEED.sql](MGGU_COURSE_CATALOG_SEED.sql).

- Course variants retain category, level, eligibility and duration.
- Explicit total/flat fees are stored as total fees.
- Annual fees are retained as annual-fee notes and are not incorrectly converted into programme totals.
- Unknown fees remain blank until confirmed from an authoritative fee schedule.
- Vocational programme pages show only the final total fee; component exam and registration fees are not itemized.

## Portals and modules

- Public programme catalogue and admission enquiry
- Admin authentication, dashboard and course/fee catalogue manager
- Student login, profile, document requests, issued documents, results, online examination and hall tickets
- College/centre registration, login, admissions and fee reports
- Question paper management, answer sheets, timetable and result generation
- Registration and document verification

## Validation

GitHub Actions runs `.github/workflows/validate.yml` on pushes and pull requests. It parses all `MGGU_*.sql` files, checks shared and inline JavaScript syntax, and checks local links and assets.

## Security

The browser uses only the Supabase publishable key. Never add a Supabase `service_role` or secret key to public website files. Keep database Row Level Security enabled and verify authorization before issuing real student documents. Public college-admission submissions are restricted to `submitted` status; anonymous submissions cannot attach a college ID, and authenticated centre submissions must belong to their own active centre.
