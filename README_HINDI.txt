MGGU WEBSITE — PROJECT GUIDE (17 DECEMBER 2026)

Repository: https://github.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university
Branch: main
GitHub Pages preview: https://abuzarkhan07112002-cell.github.io/mahatma-gandhi-global-university/
Custom domain configured in repository: mahatmagandhiglobalvidhyapeeth.in

PROJECT STATUS
- Detailed current status and remaining owner-side tests: PROJECT_STATUS_HINDI.md
- Owner-side final test instructions: OWNER_FINAL_STEPS_HINDI.md

SUPABASE
- Browser client in app.js uses the project's publishable key only. Never put service_role/secret keys or passwords in frontend code or this public repository.
- Consolidated migration: MGGU_MASTER_SUPABASE_MIGRATION.sql.
- Owner reports the Master SQL was run successfully in the intended project on 16 Dec 2026. Do not rerun it.
- Owner reports the focused shared-login patch MGGU_FIX_SHARED_LOGIN_ADMISSION_APPROVAL.sql ran successfully on 17 Dec 2026.
- Owner reports the full MGGU_LIVE_PRIVILEGE_HARDENING.sql ran successfully; the verification query screenshot showed 0 rows for the targeted excess grants.
- These results do not prove live Auth/RLS/Storage or end-to-end workflow behaviour. Test those with dedicated dummy accounts before production use.
- Do not run old individual migration scripts separately.

WEBSITE CHANGES
- Header ministry-reference text and requested Mahatma Gandhi Global Vidyapeeth branding are in the portal pages; the reference text is accompanied by a disclaimer and is not proof of legal recognition.
- Homepage Important Information is at the bottom, before footer, in compact styling.
- Admission form shows Important Information at the end and requires the acknowledgement checkbox before submission.

VALIDATION / DEPLOYMENT
- Latest GitHub validation run is tracked in the repository Actions tab: success (SQL parser, inline JavaScript, local links/assets).
- Latest GitHub Pages build/deployment run is tracked in the repository Actions tab: success.
- These are static build checks, not live Supabase tests or custom-domain HTTPS verification.

PRODUCTION LIMITS
- Admin/student/college role isolation, private storage, admission, fees, documents and examination workflows still require live tests with test accounts.
- Student Auth email confirmation and redirect allow-list require owner-side verification.
- Custom-domain DNS and HTTPS require owner-side verification.
- Course names, durations and fees must be reconciled with the approved prospectus.
- Online payment gateway/webhook is not implemented; current fee workflow records administrator-entered receipts.
- Hall-ticket prefill exists; administrator must verify centre, room and seat.
- Website code does not establish statutory recognition or authority to award qualifications.

SAFETY
- Do not use real student data, collect live fees or issue official qualification documents until live security/workflow and legal checks pass.
- Never share passwords, OTPs, service_role keys or private student records in chat or GitHub.

BRANDING UPDATE — 18 DECEMBER 2026
- Visible name is Mahatma Gandhi Global Vidyapeeth.
- The old University-worded raster emblem was removed. Portal pages now use assets/mggv-emblem.svg.
- The GitHub repository slug remains unchanged to avoid breaking existing Pages URLs and integrations.
