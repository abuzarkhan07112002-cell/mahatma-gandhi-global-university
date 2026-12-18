# MGGV Website Project Status — 17 December 2026

Repository: https://github.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university
Branch: main

## Repository modules
Source code includes public programme/admission pages, admin/student/college portals, student profiles, academic records, document requests, registration and renewal, public verification, fee invoices/receipts, college/franchise workflows, examination timetable, question papers, online MCQ exams, answer sheets, hall tickets and results.

These are source-code observations; they do not prove that every live workflow is operational.

## Owner-reported Supabase execution
- Owner reported the consolidated `MGGU_MASTER_SUPABASE_MIGRATION.sql` was executed in the intended project on 16 Dec 2026 and supplied a SQL Editor success screenshot and Table Editor screenshots. Do not rerun it.
- On 17 Dec 2026, owner reported running `MGGU_FIX_SHARED_LOGIN_ADMISSION_APPROVAL.sql`; screenshot showed `Success. No rows returned`.
- Owner confirmed running the full `MGGU_LIVE_PRIVILEGE_HARDENING.sql`; screenshot showed verification query `0 rows` for anon/authenticated TRUNCATE, REFERENCES and TRIGGER grants.
- These are owner-reported execution results. They do not replace live tests of Auth roles, RLS policies, RPCs, Storage or application workflows.

## Repository changes — 17 Dec 2026
- Updated shared-login admission approval function in Master SQL source and retained a focused live patch for the already-migrated database.
- Added documentation warning not to rerun Master SQL.
- Restored Ministry reference text in the common header placeholders with explicit disclaimer that cited references do not establish UGC recognition, university status, affiliation, statutory approval or degree-awarding authority.
- Aligned visible page branding with the requested “Mahatma Gandhi Global Vidyapeeth” wording.
- Homepage Important Information is placed after the main sections, immediately before footer, in compact styling.
- Admission form places Important Information at the end and requires applicant acknowledgement checkbox before submission.
- Updated page content across the main portal pages.

## Automated validation and deployment
Latest branding commit: `e3a3a3577e8e381f457fa353fe3b98d1edb83fb8`
- GitHub Actions project validation run 50241153975: success. SQL parsing, inline JavaScript syntax, and local HTML links/assets checks passed.
- GitHub Pages build/deployment run 50241152438: success. Build, artifact upload and Pages deploy steps passed.
- Static checks do not test live Supabase behaviour, mobile browser layout, external destinations, custom-domain HTTPS, or legal approval.

## Remaining before production
1. Owner-operated Admin, Student and College login/RLS isolation tests with dedicated test accounts.
2. Admission submission, approval and profile-linking end-to-end test.
3. Private student-photo/document storage and cross-user access-denial test.
4. Fee invoice and administrator-entered receipt workflow test.
5. Examination submission, answer-sheet review, results and hall-ticket workflow test.
6. Supabase Auth email confirmation and redirect allow-list verification.
7. Custom-domain DNS and HTTPS certificate verification.
8. Course names, durations and fees reconciliation against the approved prospectus.
9. Independent legal verification of institution status, programme approvals, affiliation and degree-awarding authority.
10. Online payment gateway/webhook integration if online payments are required; it is not implemented currently.

## Safety / limitations
- Do not rerun `MGGU_MASTER_SUPABASE_MIGRATION.sql`.
- Do not enter real student data, collect live fees or issue official qualification documents until the live security/workflow tests and legal checks pass.
- Current payment flow records administrator-entered receipts; it is not an online payment gateway.
- Timetable-to-hall-ticket prefill exists, but centre/room/seat details require administrator verification.
- Website code, branding, or generated certificates do not establish statutory recognition or degree-awarding authority.
- No passwords, OTPs, service_role keys or private student records should be shared in chat or committed to GitHub.

## Live security patch — 18 December 2026
- Audited public SECURITY DEFINER verification functions. `mggu_verify_college` previously returned college-application rows regardless of approval status.
- Applied a live migration so public lookup returns only active records from `public.colleges`; `PUBLIC` direct EXECUTE was revoked and intended `anon` / `authenticated` execute grants retained.
- Source SQL: `MGGU_PUBLIC_COLLEGE_VERIFICATION_HARDENING.sql`. Post-migration function definition and execute privileges were verified.

## Demo registration/document test module — 18 December 2026
- Added isolated demo tables and seeded 5 synthetic registrations plus 20 sample documents. No records were added to the live admission, student, registration or issued-document tables.
- Added admin-only `demo-records.html` linked from the admin dashboard; it lists demo registrations/documents and prints clearly watermarked sample layouts.
- Added public demo verification fallback with explicit `DEMO ONLY — NOT VALID` output. Demo verification function tested for sample diploma, degree and verification documents.
- Verified row counts and table grants: 5 students, 20 documents; anon cannot SELECT demo tables; authenticated SELECT is still subject to admin-only RLS; public verification RPC can only return demo-labelled records.
- Setup SQL is versioned at `MGGU_DEMO_RECORDS_SETUP.sql`. No demo Auth users were created.


## Updated document signature layout — 18 December 2026
- Owner-provided blue signature artwork for Dr Manish Jain (Vice Chancellor) and Dr Amol Kharale (Registrar) is stored in `assets/signatures/` as SVG assets with transparent backgrounds.
- The supplied signatures are linked in the student issued-document print view, demo document preview, degree/diploma/certificate draft preview and printable result/marksheet detail view.
- The institutional Gandhi/MGGV stamp remains a clearly marked placeholder pending the approved stamp artwork. It is not represented as a final official seal.
- The demo preview continues to carry its permanent `DEMO ONLY — NOT VALID` watermark.
- The latest GitHub Actions validation run 50158068327 completed successfully: SQL parser, shared JS, inline JS and local link/asset checks all passed. This is static validation, not browser E2E or deployment proof.
- Website address footer was added to the homepage, about/contact pages, admission, student/admin dashboards, verification, demo and student issued-document pages. Address: Sr. No. 88/C, Bahadura, Near Taram Lawn, Umred Road, Dighori Naka, Nagpur - 440024.

## Still required before calling the website production-ready
1. Approved Gandhi/MGGV institutional stamp artwork and authorization for use.
2. Actual browser testing of admin/student/college sessions, role isolation, admission, result publication, document issuance, and print-to-PDF output.
3. Supabase Auth email confirmation/redirect allow-list check, plus private storage cross-user isolation test.
4. Domain DNS and HTTPS check for `mahatmagandhiglobalvidhyapeeth.in` in GoDaddy/GitHub Pages owner settings.
5. Course and fee reconciliation against the final approved prospectus; legal/approval verification remains independent of website development.
6. Online payment gateway/webhook is not implemented; current fee workflow records admin-entered receipts only.


## Branding correction — 18 December 2026
- Audited all 50 HTML pages: no occurrence of the old full English or Hindi institution name remains in page source.
- Replaced every HTML reference to the old University-worded emblem with `assets/mggv-emblem.svg`.
- Removed the obsolete `assets/mggu-emblem.png` raster asset, which visibly contained “UNIVERSITY” and the old MGGU monogram.
- Updated the README and kept the existing repository slug and custom domain unchanged so published URLs are not broken.
- The new SVG emblem uses the exact display name “Mahatma Gandhi Global Vidyapeeth” and the MGGV monogram.


## Live Supabase read-only audit — 18 December 2026
- Connected to the existing `mggu-university-system` project; status is `ACTIVE_HEALTHY`. No new project or database was created, and no live SQL was changed during this audit.
- Public schema: 34 tables, all 34 have RLS enabled; 65 public RLS policies are present. The private student-photo bucket exists. Supabase health checks completed with no critical advisor findings.
- Migration history currently shows 14 applied migrations. Do not rerun the Master SQL or the focused live patches.
- Security Advisor still reports intended public verification RPCs and authenticated SECURITY DEFINER RPCs. The public functions reviewed return limited verification fields (registration status/expiry, active centre details, issued-document details, or DEMO ONLY data); selected administrative RPCs explicitly check `auth.uid()` and the admin role. Leaked-password protection is still disabled and requires owner-side Auth settings.
- Performance advisor warnings remain: RLS init-plan re-evaluation, multiple permissive policies, one duplicate index, and unindexed foreign keys. These were not changed because broad policy/index edits need a separately reviewed migration and regression tests.

## Final branding and release check — 18 December 2026
- All 50 HTML pages were scanned; the old full English and Hindi institution names were not found in page source.
- All page references to the old raster emblem were replaced with `assets/mggv-emblem.svg`; the obsolete `assets/mggu-emblem.png` was removed. The SVG carries the exact English name and MGGV monogram.
- README and project status now use Mahatma Gandhi Global Vidyapeeth. Existing repository slug and CNAME were deliberately preserved to avoid breaking URLs.
- Validation run `50241153975` and GitHub Pages deployment run `50241152438` both succeeded on branding commit `e3a3a3577e8e381f457fa353fe3b98d1edb83fb8`.
- Production readiness is not 100%: owner-controlled login/RLS/storage and end-to-end browser tests, Auth email/redirect settings, DNS/HTTPS verification, final approved course/fee reconciliation, legal recognition checks, and approved central stamp artwork remain pending. Online payment gateway/webhook is not implemented.


## Latest validation and deployment correction — 18 December 2026
- Latest commit before this correction: `4268d109843b67db2ce1b5f52af4cad6542fd4cf`.
- GitHub Actions project validation run `50391564091`: **completed successfully** (not running).
- GitHub Pages deployment run `50391561859`: **completed successfully** for the same commit.
- These results confirm automated source checks and Pages deployment only. They do not constitute full live browser, account-role, Supabase workflow, custom-domain HTTPS, or legal/approval testing.
- Full live end-to-end testing remains pending; Production Ready status must remain **No / Not yet** until the production gates listed above are independently completed.
- Homepage header was corrected to remove unverified Ministry of Health & Family Welfare and government order references. Do not restore those claims without reviewed documentary authorization.


## विस्तृत लाइव ऑडिट और सुरक्षित सुधार — 18 दिसम्बर 2026
- पिछली queued जाँचों की पुष्टि: commit `a7202c74753ef247ead82d96350194541e91aeaa` पर GitHub Actions validation run `50392112212` **success** और Pages deployment run `50392111056` **success**।
- Homepage से अप्रमाणित Ministry of Health & Family Welfare / सरकारी आदेश-संबंधी दावे हटाए गए। इन्हें प्रमाणित सरकारी अनुमति की समीक्षा के बिना वापस न जोड़ें।
- Student Login browser-tab title को MGGV किया गया।
- Supabase live audit में project `ACTIVE_HEALTHY`; 551 courses, 4 admissions, 4 student profiles; 2 profiles unlinked पाए गए। Colleges 0, fee invoices/payments 0, exam timetables/question papers/hall tickets 0, issued documents 0 मिले।
- एक गंभीर account-linking logic defect मिला: admission approval function `applicant_user_id` को Student role जाँचे बिना स्वीकार कर सकती थी। इसे नई migration `20261218213115_guard_admission_student_account_role` से ठीक किया गया। अब केवल `profiles.role='student'` वाले Auth account को student profile से link किया जा सकता है; invalid Admin/College account id को छोड़कर verified student email match खोजा जाता है।
- Migration के बाद read-only verification: Student-role guard मौजूद; anon को function EXECUTE नहीं; authenticated को EXECUTE है। Course/admission/student-profile counts अपरिवर्तित रहे (551/4/4)। कोई course, admission, profile या payment record बदला/मिटाया नहीं गया।
- नया source patch `MGGU_GUARD_ADMISSION_STUDENT_ACCOUNT_ROLE.sql` जोड़ा गया। Master SQL source में भी यही guard शामिल किया गया है, लेकिन Master SQL को दोबारा चलाना नहीं है।
- Supabase Security Advisor में critical findings 0 हैं। Warning-level SECURITY DEFINER function exposure review, duplicate index और multiple permissive policy performance warnings अभी review backlog में हैं। Auth leaked-password protection को project owner settings में enable/verify करना बाकी है।
- Data audit में एक existing student profile Admin-role account से linked मिला और 2 profiles unlinked हैं। इन records को बिना identity verification/owner approval के बदलना सुरक्षित नहीं; इन्हें manual reconciliation के लिए pending रखा गया है।
- Live browser E2E परीक्षण अभी पूरा नहीं हुआ: dedicated test Student/College accounts, browser session testing और role-isolation evidence उपलब्ध नहीं है। College, invoice, payment, timetable, question-paper, hall-ticket और issued-document tables में live records शून्य हैं, इसलिए इनके वास्तविक workflows को सफल घोषित नहीं किया जा सकता।
- Custom-domain HTTPS इस environment से independently verify नहीं हो सका; DNS/network lookup उपलब्ध नहीं था। GitHub Pages workflow deployment success को custom-domain certificate proof न मानें।
- Online payment gateway/webhook अभी implemented नहीं है; वर्तमान fee receipt flow admin-entered payment है।
- Production Ready: **नहीं**। जब तक role-isolation, account-link reconciliation, browser E2E, Auth security settings, custom-domain HTTPS, prospectus fee reconciliation और कानूनी/approval verification पूर्ण न हों, इसे production-ready न बताएं।
- सुरक्षा: Master SQL दोबारा न चलाएँ; real student data/fees/official qualification documents का production use तब तक न करें जब तक संबंधित live और legal gates pass न हों।
