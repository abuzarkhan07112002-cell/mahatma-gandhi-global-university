# MGGU — शेष Owner-side जाँच

GitHub source-code के सुधार और static validation अलग से किए जा रहे हैं। नीचे केवल वे काम हैं जिनमें Supabase / domain owner की live session या स्वीकृत test accounts जरूरी हैं।

## Supabase पर अभी तक owner-reported स्थिति — 17 December 2026
- Consolidated Master SQL पहले चलाया गया था। इसे दोबारा बिल्कुल न चलाएँ।
- `MGGU_FIX_SHARED_LOGIN_ADMISSION_APPROVAL.sql` चलाने पर SQL Editor ने `Success. No rows returned` दिखाया।
- `MGGU_LIVE_PRIVILEGE_HARDENING.sql` पूरी चलाने की owner confirmation मिली। स्क्रीनशॉट में verification query का परिणाम `0 rows` था।
- ये owner-shared screenshots/confirmations हैं; live database के प्रत्येक role, RPC, RLS policy या storage workflow का प्रमाण नहीं हैं।

## अभी कोई SQL चलाने की जरूरत नहीं
जब तक अलग से निर्देश न दिया जाए, SQL Editor में कुछ न चलाएँ। Master SQL या पुराने individual migration scripts दोबारा न चलाएँ।

## बाकी live tests — test accounts के साथ
1. Admin login: admin-only dashboard खुलता है; student/college account को admin access नहीं मिलता।
2. Student login: student केवल अपना profile, documents, results और hall ticket देखता है।
3. College login: centre केवल अपने centre के students, admissions और fee records देखता है।
4. Public admission: test enquiry submit होती है; admin review/approval और student-profile linking सही रहता है।
5. Photo/document storage: student अपनी private photo/document ही देख सकता है; दूसरे student की files inaccessible हों।
6. Fees/exam: test invoice, admin-entered receipt, timetable, exam submission, result publication और hall-ticket visibility जाँची जाए।

इन परीक्षणों के लिए अलग test accounts और dummy records बनाएं; वास्तविक विद्यार्थियों का डेटा/फीस उपयोग न करें। Password, OTP, service_role key या secret chat में साझा न करें।

## Hosting / domain
- Latest GitHub Pages build/deployment success है; इससे custom-domain HTTPS की पुष्टि नहीं होती।
- Custom domain `mahatmagandhiglobalvidhyapeeth.in` के DNS, GitHub Pages custom-domain setting और HTTPS certificate को domain/GitHub owner session में जाँचना होगा।
- Student signup के लिए Supabase Auth email confirmation और redirect allow-list में deployed `student-login.html` URL जाँचना होगा।

## Product / legal checks
- Course names, duration और fees को अंतिम स्वीकृत prospectus से मिलाना बाकी है।
- संस्था की कानूनी स्थिति, programme approvals, affiliation और degree-awarding authority को वर्तमान official orders से सक्षम statutory authority के स्तर पर verify करना जरूरी है।
- अभी fee workflow administrator-entered receipts रिकॉर्ड करता है; online payment gateway/webhook implemented नहीं है।
- Hall ticket में timetable prefill उपलब्ध है, लेकिन centre, room और seat details admin को verify करनी हैं।

## Production gate
ऊपर के live Auth/RLS/storage/end-to-end tests और कानूनी/कोर्स जाँच पूरी होने तक real student data, live fee collection या official qualification documents का उपयोग न करें।

## अतिरिक्त live security hardening — 18 December 2026
- Verified MGGU project में trigger/event-only SECURITY DEFINER functions के direct EXECUTE grants `PUBLIC`, `anon`, और `authenticated` से revoke किए गए: `mggu_handle_new_user`, `mggu_log_registration_renewal`, `mggu_protect_student_profile_fields`, `rls_auto_enable`।
- Post-change verification में चारों trigger/event functions पर `anon_exec=false` और `auth_exec=false` मिला।
- अतिरिक्त audit में `mggu_is_college()` केवल signed-in role-check helper पाया गया; इसका `PUBLIC` और `anon` EXECUTE grant revoke किया। Verification: `anon_exec=false`, `authenticated_exec=false`।
- Source-control record: `MGGU_LIVE_TRIGGER_FUNCTION_HARDENING.sql`। यह change live database पर पहले ही लागू है; इसे चलाने के लिए owner से कोई कदम अपेक्षित नहीं।
- Supabase Security Advisor में अभी intentional public verification RPCs (`mggu_public_registration_lookup`, `mggu_verify_college`, `mggu_verify_document`) और role-checked authenticated SECURITY DEFINER RPCs की warnings बची हैं। इनका EXECUTE blanket revoke करने से सार्वजनिक verification और portal workflows टूट सकते हैं; इन्हें बिना function-by-function policy review के नहीं हटाया गया।
- Leaked-password protection अभी disabled है; इसे Auth provider settings में project owner के dashboard से enable करना शेष है।
- `CNAME` repository में custom domain `mahatmagandhiglobalvidhyapeeth.in` पर सेट है; बाहरी HTTPS/domain endpoint इस जाँच में उपलब्ध नहीं हुआ, इसलिए DNS और certificate को verified नहीं माना गया।

- 18 December 2026: function-by-function review found that the public `mggu_verify_college` RPC could return unapproved application rows. Live patch now returns only `public.colleges` records with `status = 'active'`; direct `PUBLIC` EXECUTE was revoked while `anon` and `authenticated` access was retained for public verification. Source record: `MGGU_PUBLIC_COLLEGE_VERIFICATION_HARDENING.sql`. Live function definition and role grants were checked after migration.

## Demo records and document test centre — 18 December 2026
- Created a separate demo-only schema in the existing MGGU project: 5 sample registrations and 20 demo documents (5 registration certificates, 3 diploma samples, 2 degree samples, 5 marksheets, 5 verification certificates).
- Demo records are isolated in `mggu_demo_students` / `mggu_demo_documents`; they are not real admissions, real student profiles, real issued documents or qualification records. Every record is constrained to status `DEMO ONLY` and public lookup returns `DEMO ONLY — NOT VALID`.
- Admin dashboard now links to `demo-records.html`, where admins can view all samples and print sample previews with permanent visible DEMO / NOT VALID watermarks.
- Public `verification.html` can check demo numbers and explicitly labels matches as non-valid demo data. Sample degree/diploma layouts must never be used as official credentials.
- Live verification: 5 demo students, 20 documents; 3 diploma, 2 degree, 5 verification samples; anon table SELECT denied, authenticated SELECT granted subject to admin RLS, public verification RPC enabled. `DEMO-DEG-003`, `DEMO-DIP-001` and `DEMO-VER-004` returned `DEMO ONLY — NOT VALID`.
- Source setup: `MGGU_DEMO_RECORDS_SETUP.sql`. No Auth accounts/passwords were created for the demo names.

## Admission / Student / Result / Document workflow audit — 18 December 2026
- Live read-only audit of the MGGU Supabase project found 4 admission applications (all currently marked approved) and 4 student profiles. Two student profiles have academic_status `active`, two are `pending`. Two approved profiles have no Auth user link yet; this is expected to require the correct student's own account before portal login can work.
- Live linkage integrity checks: no approved admission missing a student profile; no student profile points to a missing admission; no student profile points to a missing public profile. Two admission-linked profiles are not yet linked to a student Auth account.
- Hardened `mggu_admissions_public_insert`: anonymous/authenticated public enquiries can only be inserted as `submitted`, without review timestamps/reviewer, cannot set another user's Auth ID, and cannot assign a college ID. The separate active-centre admission policy remains responsible for college submissions. Live policy re-read confirms the new WITH CHECK expression. Source: `MGGU_HARDEN_PUBLIC_ADMISSION_INSERT.sql`.
- Added student-side document request form/list to `student-profile.html`, using the existing `student_document_requests` table and allowed document types; admin review page already handles approve/reject. The student can view only their own requests through RLS.
- Removed an unverified Ministry of Health / Government reference and file-number claim from the student ID-card template. It must not be displayed without documentary proof and authorization.
- Current live workflow counts: `registration_records=0`, `student_academic_records=0`, `issued_documents=0`, `results=0`, `student_exam_results=1` (draft only), `student_document_requests=1` (approved), `document_requests=0`. These counts mean registration issuance and real qualification-document issuance cannot yet be end-to-end tested against an actual completed academic record.
- Result generator writes to `student_exam_results`; student result page restricts student queries to their own profile and published/pass/fail statuses; the live existing result is draft and is therefore correctly not visible to students.
- The student document request approval table is `student_document_requests`; legacy `document_requests` remains empty. Admin review is available. Actual document issuance is a separate admin action and requires an active registration plus verified passing/completion data.
- Static GitHub Actions validation is not a substitute for authenticated browser E2E testing. No test credentials were provided; do not create or reset real accounts without the owner's authorization. Student/admin session, email confirmation, storage cross-user isolation and full publish-to-student-visibility tests remain owner-session checks.

## Result + Document workflow corrections — 18 December 2026
- Added `mggu_validate_and_calculate_exam_result()` trigger to calculate percentage server-side from marks and validate subject-wise totals, result date, and Pass/Fail consistency before a result can be published. The trigger was tested in a temporary table inside a rolled-back transaction: 80/100 returned 80.00%; a Pass result below subject pass marks was rejected. No live student result was changed.
- Updated `result-generator.html` to select only active student profiles linked to an Auth account, require result date before publishing, and submit calculated percentage. Updated `exam-results.html` with printable subject-wise result view.
- Added admin-only `mggu_issue_student_document(request_id, document_no, remarks)` RPC. It accepts only approved requests and verifies linked active student status. Registration certificate requires an active unexpired registration record for the student's roll number; marksheet requires a published result; diploma requires course completion/passing record and a passing result. On success it creates an issued_documents row, creates a verification code, and marks the request completed. Anon cannot execute this RPC.
- Updated admin `document-request-management.html` with Issue & Verify action for approved requests and an Issued Document Register. The database RPC is the enforcement boundary; UI controls alone are not trusted.
- Added `student-issued-documents.html` to let students see and print their own issued-document issuance records, and linked it from Student Dashboard. Student request history is explicitly filtered by current user; ID card print view now appears only after issuance (request status completed).
- No real document was issued and no real student result was modified during testing. Existing live result remains draft; current approved document request remains approved until the admin checks prerequisites and deliberately issues it.
- End-to-end browser login testing still requires an owner-controlled authenticated admin and student session; static CI and database-trigger tests do not replace that.

## Stamp + two authorized signatory layout — 18 December 2026
- Added separate placeholder positions in the student issued-document print view and demo preview for (a) approved Mahatma Gandhi portrait/emblem/stamp artwork, (b) Authorized Signatory 1, and (c) Authorized Signatory 2.
- These are intentionally placeholders only. No Gandhi seal, institutional seal, handwritten signature or authority has been fabricated or applied. The demo page retains its permanent DEMO ONLY / NOT VALID watermark.
- To complete the artwork, the owner must provide the approved stamp/emblem image and both signatory image files, plus the exact printed names and designations for each signatory and confirmation that each signer has authorized use. Only then can the image assets be placed into the template. The current issued-document page remains an issuance record, not an official award certificate.


## Approved MGGV document layout + website address footer — 18 December 2026
- Owner confirmed the Hindi name spelling **महात्मा गांधी ग्लोबल विद्यापीठ** and the blue monochrome Gandhi emblem layout with two flanking signatory positions.
- Updated the student issued-document print view and demo document preview to show the MGGV blue-seal placeholder and the printed signatory identities: Dr Manish Jain — Vice Chancellor; Dr Amol Kharale — Registrar.
- The signatory lines remain blank until the two office-holders provide their own handwritten signature artwork and authorize its use. No generated/fabricated signature is used as an actual signature. The central stamp remains an artwork placeholder pending the institution-approved seal/emblem image.
- Added a location-pin address footer to the main site pages and student/admin/verification/document pages: **Sr. No. 88/C, Bahadura, Near Taram Lawn, Umred Road, Dighori Naka, Nagpur - 440024**.
- Demo preview retains permanent **DEMO ONLY — NOT VALID** watermark and disclaimer. No demo record becomes an official qualification.
- Source changes saved in GitHub. A new workflow run was not returned for the latest commit in this check; do not mark deployment or full browser print testing as passed yet.


## Supplied signatory signatures uploaded — 18 December 2026
- Owner supplied signature images for Dr Amol Kharale (Registrar) and Dr Manish Jain (Vice Chancellor). Both were cleaned to transparent-background blue vector SVG artwork and committed under `assets/signatures/`.
- Applied the two supplied signature assets to `student-issued-documents.html` and `demo-records.html`. Printed identity labels remain Dr Manish Jain — Vice Chancellor and Dr Amol Kharale — Registrar.
- Demo document watermark `DEMO ONLY — NOT VALID` and its warning remain intact.
- The institution-approved central Gandhi/MGGV stamp artwork has not yet been supplied; its placeholder remains. The live student page is an issuance record/print view, not a completed formal diploma/degree PDF generator. Do not claim all award document templates are finished until the actual certificate generation templates are identified, updated and tested.


## Central Document Studio corrections — 18 December 2026
- Live database schema audit confirmed that `student_exam_results` has no `published` boolean column; publication is represented by `result_status` values `pass` / `fail`. The Document Studio now queries only those final statuses and sorts newest result first. No query references a non-existent `published` field.
- Result-validation trigger now normalizes admin-selected `published` to `pass` or `fail` from subject-wise pass marks. Live migration applied successfully; no existing student result was changed.
- Document issuance RPC now binds a Marksheet to the exact selected result ID and a Hall Ticket to the exact selected published ticket ID, preventing an older/different exam record from being issued by mistake. Registration issuance also checks holder name and roll number where available.
- Public Verification now auto-detects a document number by trying registration lookup and then issued-document lookup when no document type is selected. Previously, auto-detect could stop after a registration miss and fail to check an academic document.
- GitHub source files updated: `document-studio.html`, `verification.html`, `MGGU_CENTRAL_DOCUMENT_STUDIO.sql`, and `MGGU_RESULT_VALIDATION_AND_PERCENTAGE.sql`. Live SQL patches applied to the connected MGGU Supabase project.
- Static validation and GitHub Pages deployment must finish for the latest commit before calling these changes live. Authenticated end-to-end PDF issue/download and external verification still require a permitted admin/student test session; no real student documents have been issued by these code changes.


## अंतिम read-only audit — 18 December 2026
- Existing Supabase project `mggu-university-system` `ACTIVE_HEALTHY` है। 34/34 public tables पर RLS enabled और 65 public policies मौजूद हैं; कोई critical advisor finding नहीं मिली। इस audit में कोई SQL/data परिवर्तन नहीं किया गया।
- Security warnings में public verification RPCs और authenticated SECURITY DEFINER RPCs शामिल हैं। जाँचे गए admin actions में `auth.uid()` और admin-role checks हैं; public verification functions सीमित verification fields लौटाते हैं। Leaked-password protection अभी disabled है और owner को Supabase Auth settings में enable करना होगा।
- Performance warnings (RLS init-plan, multiple permissive policies, duplicate index और unindexed foreign keys) मौजूद हैं; इन्हें बिना regression-tested migration के नहीं बदला गया।
- 50 HTML pages में पुराने English/Hindi full institution name की कोई occurrence नहीं मिली। सभी पुराने logo references नए `assets/mggv-emblem.svg` पर बदले गए और पुराना University-worded PNG हटाया गया।
- Branding commit `e3a3a3577e8e381f457fa353fe3b98d1edb83fb8` पर project validation run `50241153975` और Pages deployment run `50241152438` सफल रहे। CNAME सुरक्षित रखा गया; custom-domain DNS/HTTPS अभी अलग से verify करना है।
- अभी भी production gate: owner-controlled Admin/Student/College login व RLS isolation tests, admission-to-profile, fees, exam/result/hall-ticket और document issue/download का browser E2E test, Auth email/redirect settings, private storage cross-user test, approved course/fee prospectus reconciliation, legal/recognition verification और approved institutional stamp artwork। Online payment gateway/webhook मौजूद नहीं है।


## Production readiness re-check — 21 December 2026
- Degree / Diploma Document Studio correction merged to `main` in commit `18a3a2d7dbb9e0ca2ecb8819cc0105c057c3d754` (PR #21). Degree eligibility now requires a recorded course completion date and a published passing result; draft preview wording is distinct from an issued document; final award issuance requires an administrator confirmation. This is a source-code correction, not evidence of legal degree-awarding authority.
- GitHub Actions validation run `50825759346` (run #962) completed successfully: PostgreSQL SQL parsing, shared JavaScript syntax, inline JavaScript syntax, and local link/asset checks all passed.
- Live Supabase project `azefzfmhnjhxigwltgjc` is `ACTIVE_HEALTHY`. Read-only audit found 35 public tables and RLS enabled on all 35.
- Current aggregate workflow counts: 5 admission applications (5 approved), 5 student profiles (2 active; 3 without Auth-user link), 0 registration records, 0 academic records, 0 final pass/fail results, 1 non-final/draft result, 0 hall tickets, 0 fee invoices, 0 fee payment receipts, 0 issued documents, and 1 student document request. These are aggregate counts only; no student personal data is recorded here.
- Because there are no academic records, registration records, final results, invoices, or issued documents, the live end-to-end issuance, result-to-hall-ticket, and fee-receipt workflows cannot yet be demonstrated against real records. Do not create fake real-student records to make a test pass.
- Current Supabase warnings: 4 anonymous-callable SECURITY DEFINER verification functions, 18 authenticated-callable SECURITY DEFINER functions, leaked-password protection disabled, and 21 multiple-permissive-policy performance findings. These require function-by-function / policy-by-policy review; blanket revocation could break public verification or role-based portal actions and was not performed.
- Custom domain and GitHub Pages endpoints were not reachable from the current external verification channel. Repository CNAME presence alone does not prove DNS resolution or HTTPS certificate readiness. Recheck DNS, GitHub Pages custom-domain configuration and HTTPS from the owner session.
- Remaining owner-session production gates: link the three existing unlinked student profiles to their own authenticated accounts where appropriate; verify admin/student/college login and cross-role isolation using approved test accounts; run admission, manual fee receipt, exam/result, hall-ticket, document request/issue/verification and private-storage cross-user tests; verify Auth email confirmation/redirect allow-list and leaked-password protection; reconcile course names/durations/fees to the approved prospectus; and complete independent statutory/legal approval verification.
- Manual fee receipt workflow remains the intended model; no payment gateway or bank/UPI webhook is required or added.
- **Release decision: NOT READY FOR LIVE / PRODUCTION DECLARATION.** Source validation passed, but live authenticated workflow, domain/HTTPS and legal/course approvals remain unverified. Do not collect live fees or issue real qualification documents until the applicable checks pass.


## अद्यतन उत्पादन जाँच — 23 December 2026 (ChatGPT live audit)

- Latest source commit: `159e940725bdc1ed19649ca4beaae5d3fe3c66a7`.
- GitHub Actions validation run `51452705521`: SUCCESS (SQL parsing, JavaScript syntax, inline JavaScript syntax, local links/assets).
- GitHub Pages deployment run `51452705417`: SUCCESS (configure, upload and deploy steps all completed).
- Applied additive Storage policy `MGGV admins read student photos` to the existing private `mggu-student-photos` bucket. This fixes the Admin Document Studio's signed-photo preview path; source record: `MGGU_ADMIN_STUDENT_PHOTO_ACCESS.sql`.
- Post-change RLS simulation with existing role IDs: Admin can see the 3 private student-photo objects; each tested Student account can see only its own photo (1 each); anonymous role sees 0. The bucket remains private. This is a database-policy simulation, not a browser sign-in test.
- Existing data audit: 555 courses (554 published; no NULL total_fee values); 7 student profiles; 7 academic records with 7 unique registration numbers and 7 unique enrollment numbers; 5 exam-result records, all currently `draft`; 4 student document requests (1 approved, 3 pending); 5 demo students and 20 watermarked demo documents.
- Workflow data is not populated for end-to-end testing yet: 0 college applications, 0 approved colleges, 0 fee invoices, 0 fee payments, 0 exam timetables, 0 question papers, 0 answer sheets, 0 official issued documents, and 0 registration_records.
- Auth/RLS simulation: Admin sees all 7 student profiles and all 7 admissions. Student-role sessions see at most their own profile and student profile; the tested student with no linked student profile sees no student profile. This validates selected RLS predicates only; it does not prove password login, email confirmation or browser workflows.
- Four student profiles remain without Auth user links; 2 have a unique exact-email candidate, 2 have no matching Student account. Do not auto-link without the account holder's verified sign-in because an incorrect link would expose personal academic records.
- Supabase Security Advisor still reports leaked-password protection disabled and intentional SECURITY DEFINER RPC warnings; enable leaked-password protection in the project owner's Auth settings and review each RPC individually. Do not blanket-revoke the public verification functions.
- Domain/DNS/HTTPS could not be independently verified from this runtime; CNAME is still `mahatmagandhiglobalvidhyapeeth.in`. Check the domain and certificate from the owner's browser/network.
- Course syllabus coverage remains partial: 6 courses have 154 subject rows; the remaining courses need approved source syllabi. Do not invent subjects, marks, approvals or legal status.
- Do not create fake production admissions, payments, exam attempts, results, registrations or official documents to make the dashboard look complete. Use owner-approved test accounts and clearly labelled test records for full E2E testing.


## Follow-up RLS correction — 23 December 2026

- A read-only role simulation exposed a pre-existing public course catalogue policy defect: the public SELECT policy called `mggu_is_admin()`, but anonymous users do not have EXECUTE permission on that helper. Because one course is unpublished, anonymous catalogue reads could fail while evaluating the policy.
- Replaced the public course policy with `USING (is_published = true)`; the separate authenticated admin-all policy continues to give admins full course management access. Live source record: `MGGU_FIX_PUBLIC_COURSE_CATALOGUE_RLS.sql`.
- Post-change role simulation: `anon` sees 554 published courses and 1 public CMS settings row; `anon` sees 0 private student-photo objects; a Student sees 554 published courses; Admin sees all 555 courses, including the unpublished record.
- These were transaction-rolled-back database role simulations. They do not replace browser tests with actual password/email sessions.


- Additional public-policy audit found and corrected the same admin-helper evaluation pattern in `public.notices`: public SELECT now allows only `is_published = true AND audience = 'public'`; admins retain access through the separate admin-all policy. Source record: `MGGU_FIX_PUBLIC_NOTICES_RLS.sql`.
- Re-audit found no remaining RLS policies targeting `anon` / `public` that reference admin/college role-check helper expressions. Anonymous notice read now succeeds and returns 0 rows (there are currently no public notices).


## Login routing fixes and CI deployment — 23 December 2026
- Reviewed the actual Admin, Student and College login HTML against the current Supabase role model.
- Fixed Student login role comparison to be case-insensitive (student / Student no longer causes a false denial).
- Fixed College login: after password authentication it now requires the college role and an active colleges row linked to that Auth user; it signs out and shows a clear denial if no approved centre is linked. Successful centre login now routes directly to the protected college-admissions.html centre workspace instead of the generic public college.html information page.
- GitHub commits: college login 51cf1298a56570215e59761a9f9f3e6e7e6a7c9a; student login 0522c4fc69e30fcba326c8c0947940011c93aaac.
- Automated validation for commit 0522c4fc69e30fcba326c8c0947940011c93aaac passed: consolidated SQL parse, shared JavaScript syntax, inline JavaScript syntax, and local links/assets all succeeded. Workflow run: https://github.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university/actions/runs/51453942114
- GitHub Pages deployment for the same commit completed successfully. Workflow run: https://github.com/abuzarkhan07112002-cell/mahatma-gandhi-global-university/actions/runs/51453942175
- These are source and CI/deployment validations only. They do not establish successful real Admin/Student/College password login, end-to-end data workflows, or custom-domain HTTPS. Those remain unverified until exercised in an authorized browser session with approved test accounts.


## Consolidated live audit — 25 December 2026

- Rechecked the connected Supabase project `azefzfmhnjhxigwltgjc` using read-only SQL. Project status was previously `ACTIVE_HEALTHY`; current audit returned 37 public tables and RLS enabled on all 37.
- Current live counts: 5 Auth profile rows (1 admin, 4 student roles), 7 student profiles, 7 admission applications, 555 courses (554 published), 0 college applications, 0 approved colleges, 0 fee invoices, 0 fee payments, 0 exam timetables, 0 question papers, 0 answer sheets, 5 result rows, 0 issued documents, 0 registration records, and 4 student document requests.
- These empty operational tables mean fee, college/franchise, examination submission, registration issuance, and official document issuance cannot be proven end-to-end without owner-approved test accounts and clearly marked test data. Existing production student data was not modified and no fake admissions/payments/results/documents were created.
- Current role inventory contains no college account. The College login code now correctly requires an active college record linked to the signed-in college user; the live project currently has no approved college record, so a successful real College login cannot yet be tested.
- Latest GitHub Actions for commit `e6dc8f8b0ae51053a0710d3d73ed9eff0fdd6538`: validation run `51454073201` SUCCESS and Pages deployment run `51454073272` SUCCESS. This proves CI and deployment workflow completion, not authenticated browser E2E.
- Latest Supabase advisor review still includes 18 authenticated-callable SECURITY DEFINER function warnings and 22 multiple-permissive-policy performance warnings. They require function-by-function authorization review; blanket revocation or policy consolidation without regression tests risks breaking admin/student/college workflows and was not applied.
- Leaked-password protection remains disabled and requires the project owner's Supabase Auth settings. This connected Supabase toolset does not expose the Auth provider security setting.
- External checks of both the custom domain `https://mahatmagandhiglobalvidhyapeeth.in` and the GitHub Pages URL were inaccessible from this verification channel. DNS, custom-domain binding, and TLS certificate therefore remain unverified.
- Statutory recognition, programme approval, and fee/course prospectus reconciliation remain documentary checks; no Ministry reference text on the website is treated as proof of legal authority.
- No browser/Computer Use capability is available in this session to perform real password login, email-confirmation, cross-user storage, PDF download, or multi-role end-to-end interaction. Never describe these as passed based only on SQL role simulation or CI.
- **Release decision remains NOT READY FOR LIVE / PRODUCTION DECLARATION.** Continue from this record; preserve existing records and do not issue real credentials or collect fees until owner-session production gates pass.


## Owner-directed scope adjustment and follow-up checks — 25 December 2026

- Owner reports that the Admin account successfully signs in and that the dashboard displays the available modules/manuals. Owner also reports that Student login/profile linking is functioning in their own use. Record these as **owner-reported working**, not as independently executed browser tests by ChatGPT.
- For current release scope, owner accepts the Franchise workflow as prepared and defers its real-world test until a centre is needed. No approved college/centre record exists in production; no real College login test can be completed without one.
- Owner explicitly defers Leaked Password Protection for now. The Supabase Auth setting remains technically disabled/unverified; mark as owner-accepted deferral, not as enabled.
- Owner states statutory/legal and programme approval confirmations are held by them. Record as **owner-confirmed evidence held**, not independently inspected or legally validated by this audit.
- Existing roll numbers confirm that `MGGV-2026-000334` and `MGGV-2026-000335` have already been assigned. The current `mggu_roll_no_seq` last_value is 335, so the next generated roll sequence is 336. Do not reset or reuse 334; that would create a duplicate. The existing roll-number values in the database were not changed.
- Read-only course/syllabus reconciliation against the currently indexed MGAV 2026–27 course pages:
  - Bachelor of Electro-homeopathy Medicine and Surgery: 4 years, 12th PCB, ₹120,000, 16 subjects; database values/count match.
  - Bachelor of Naturopathy and Yoga Sciences: 4 years, 12th PCB, ₹80,000, 23 subjects; database values/count match.
  - Community Medical Service & Essential Drugs: 2 years, 10th pass, ₹22,000, 10 subjects; database values/count match.
  - Diploma in Naturopathy and Yoga Sciences: 2 years, 12th pass, ₹15,000, 10 subjects; database values/count match.
  - Diploma in Yoga & Naturopathy: 2 years, 10+2, ₹50,000, 12 subjects; database values/count match. Source syllabus specifies theory-only assessment; database rows are theory-only.
  - Master of Hospital Administration: 2 years, graduate eligibility, ₹35,000, 12 subjects; database values/count and 100/35 theory + practical structure match.
  - The public source's CMS & ED syllabus contains a typographical label “Dpractical Skills”; database currently stores the corrected label “Practical Skills”.
  - The six checked courses contain 154 subject/assessment rows in total. This is only 6 of 554 published courses. The other 548 published courses still need matching approved syllabus sources; do not copy unrelated subjects or invent curricula.
  - Internal category labels for these six courses do not all match the MGAV source category taxonomy. The current public course pages filter by internal categories, so category taxonomy needs a planned, coordinated source/UI update; do not change only the database category field and accidentally hide courses from existing category pages.
- Document Studio readiness review:
  - Private bucket `mggu-issued-documents` exists. Admin-only upload/read policies and student-only own-issued-PDF read policy are present.
  - The two supplied signature asset URLs are present in site settings. Updated the settings labels to **Dr Manish Jain — Vice Chancellor** and **Dr Amol Kharale — Registrar** (previous titles were generic “Authorized Signatory”); both signature URL fields were preserved.
  - Document Studio's official PDF path renders an A4 PDF, uploads it to the private bucket, and calls `mggu_register_generated_document`. The RPC checks document eligibility and administrator role. It requires the configured signatory names, titles and HTTPS signature URLs.
  - Current issued_documents count remains 0. No PDF was generated or issued in this audit because a real browser session was not available. The existing approved ID Card request and active linked student profile appear eligible for an ID-card PDF workflow, but successful rendering/upload/download still needs the browser test.
- Domain/HTTPS:
  - Root CNAME file still contains `mahatmagandhiglobalvidhyapeeth.in`, but the repository deploys through a custom GitHub Actions workflow. GitHub documents that CNAME files are ignored for custom Actions publishing; the custom domain must be configured in repository Settings → Pages, and DNS must point the apex domain to GitHub Pages A/AAAA records. A `www` CNAME, if used, must point directly to `abuzarkhan07112002-cell.github.io` (not the repository path).
  - Both the custom domain and default Pages URL returned inaccessible responses from this verification channel. GitHub Pages Settings endpoint and GoDaddy DNS write capability are not exposed through the connected tools. Therefore DNS, Pages custom-domain binding, and HTTPS enforcement remain unresolved, not repaired.
- Admin/Student browser sign-in and PDF issue/download remain owner-reported or code/schema-reviewed only; this session did not perform browser interactions or create production test records.
- **Current release scope:** franchise test deferred by owner; leaked-password protection deferred by owner; statutory confirmation held by owner. The remaining hard technical gates are the custom-domain/HTTPS configuration and verification, authenticated browser workflow tests (especially admission → profile/roll number and Document Studio PDF upload/download), plus the 548 missing approved course syllabi and the coordinated category taxonomy reconciliation.


## Authentication and student-link follow-up — 25 December 2026

- Supabase Auth metadata confirms the single Admin profile has a recorded successful sign-in (latest recorded sign-in: 23 December 2026 UTC), and all four Student Auth accounts have a recorded successful sign-in (latest recorded sign-in: 22 December 2026 UTC). This confirms Auth accounts have signed in; it does not independently prove the MGGV browser dashboard rendered or every dashboard module worked. Owner separately reports the Admin dashboard and its modules are visible.
- Current student profile linkage remains: 7 student profiles, 3 linked to Auth users, 4 unlinked. Of the 4 unlinked profiles, 2 have an exact matching Student Auth email and an approved admission that appears eligible for the self-link RPC; 2 have no matching Student Auth email. The Student Dashboard and Student Profile source both call `mggu_link_approved_admission_to_student()` after a Student signs in. No admin-side forced link was applied, and no profile was assigned to an account by guesswork. The two exact-match profiles should self-link when their corresponding students next load the dashboard/profile page successfully; verify the database count afterward.
- Current student academic identifier data remains 7 profiles with 7 distinct registration numbers and 7 distinct enrollment numbers. The current roll-number sequence already includes 000334 and 000335; next generated suffix is 000336. No sequence reset or duplicate reuse was performed.
- Existing student document request inventory includes one approved ID Card request for a linked, active student. The official Document Studio code supports A4 PDF rendering, private storage upload and issued-document registration; the two signature settings are now configured with the owner's previously confirmed full names/titles. No official PDF has yet been generated in this audit, and `issued_documents` remains empty. Browser execution is still required to prove upload/download.


## Owner scope confirmation and remaining independent work — 25 December 2026

- Owner has explicitly instructed that the work discussed in the immediately preceding task batch should be treated as complete for the current scope. For this status list, do not reopen or count those items as pending. This is a scope decision for now, not a claim that every external/browser test has been independently performed.
- Owner has also confirmed that Admin and Student access are working in their use; College/franchise real-world use is deferred until an approved centre exists; Leaked Password Protection is an accepted deferral; statutory/legal approval evidence is held by the owner.
- Latest read-only operational counts: 7 student profiles (3 linked / 4 unlinked in database snapshot), 554 published courses, 6 courses with subject rows, 154 subject rows total, 0 fee invoices, 0 fee payments, 0 registration records, 0 exam answer sheets, 5 draft result rows, 4 document requests (3 pending / 1 approved), 0 issued documents, 0 colleges. Do not create production test records or force account links merely to change these counts.
- Remaining independent work outside the owner-accepted current scope:
  1. Course curriculum data: obtain and reconcile approved syllabus/source material for the 548 published courses that still have no subject rows. Do not generate or infer subjects, marks, practical components or pass criteria. Six course matches already exist and must be preserved.
  2. Course taxonomy: reconcile source categories with the live category pages, catalogue filters and Admin Course Management dropdown together. Do not update database category labels in isolation because this may hide courses on public pages.
  3. Domain availability and HTTPS: verify GoDaddy apex DNS, GitHub Pages custom-domain binding and HTTPS certificate. The public domain returned an inaccessible response from this checking channel; that is not proof of DNS failure. The GitHub Pages/GoDaddy settings cannot be changed through the connected tools in this session.
  4. Operational test data: fees, receipts, examination timetable/question papers/answer sheets, registration and results currently have no live end-to-end evidence or empty operational tables. If these workflows are to be exercised, use clearly labelled test records with owner-approved accounts and a cleanup plan; do not insert dummy data into production by default.
  5. Auth email configuration: verify email confirmation and redirect allow-list for student signup in Supabase Auth. This requires the owner-side Auth settings session.
  6. Supabase Security Advisor backlog: review authenticated SECURITY DEFINER warnings and permissive-policy/performance findings function-by-function. Do not blanket revoke grants or consolidate policies without regression tests.
- Not treated as outstanding by owner instruction: Admin/Student login and modules, College/franchise live use, Leaked Password Protection, current roll-number/PDF task batch, and legal evidence review. Online payment gateway/webhook remains intentionally out of scope; the fee system is manual admin-entered receipt only.
- This audit used repository/source inspection, GitHub Actions status, Supabase read-only queries, and public URL lookup. It did not use a real authenticated browser session, modify DNS, or create/issue production student records. CI success is source validation/deployment evidence only.


## Additional verified work — 25 December 2026 (later audit)

- Imported the published MGAV 2026–27 Bachelor of Physiotherapy syllabus into the exact MGGV course record `MGGV-DEG-033` only. Source: https://www.mgavidyapeeth.com/upload/syllabus-bachelor-of-physiotherapy-145.html and https://www.mgavidyapeeth.com/course-details/bachelor-of-physiotherapy. The source specifies 4 years, 12th Science with PCB, 21 subjects, 100/35 theory and 100/35 practical per subject. The MGGV target is 4 years, XII with Biology, ₹80,000; it had no existing subject rows. Added 21 source subject entries, each with theory and practical assessment rows (42 rows). No syllabus was copied to the duplicate Arts & Humanities course record.
- Verified after insert: `MGGV-DEG-033` has 21 theory rows and 21 practical rows, 20 distinct subject codes (the published source reuses N463 for Biochemistry and Electrotherapy). The six earlier seeded courses were preserved. Published courses with subject data now total 7; published courses without subject data now total 547; total subject rows now 196.
- Applied an idempotent RLS policy consolidation for Colleges, Fee Invoices, Fee Payments and Student Profiles. The duplicate College centre-read policy was removed; Fee Invoice and Fee Payment student/centre read predicates were combined; Student Profile admin/own-user update predicates were combined. Post-change policy inspection confirmed one policy per affected table/action grouping. Supabase Advisor still reports multiple-permissive-policy findings because admin `FOR ALL` policies overlap with role-specific SELECT/INSERT policies; these remaining findings were not blindly altered.
- Inspected SECURITY DEFINER execute privileges: the 18 authenticated-callable functions are not executable by `anon`; the four anon-callable functions are the intended public verification/registration lookup endpoints. Trigger-only SECURITY DEFINER functions are not executable by anon/authenticated. No function grants were changed in this audit because the authenticated functions serve the existing application workflows and require regression testing before any removal.
- The deployment workflow was inspected: it uses GitHub Actions `configure-pages` and `deploy-pages`; a repository `CNAME` file alone does not prove the custom domain is bound in Pages settings. The prior validation and deployment runs for commit `07af939fee309bbd425cb1db231d2c89b07f16dc` both completed successfully. This later database-only syllabus/RLS work has not yet been followed by a new website deployment because no frontend file changed.
- Still not completed/independently verified: the remaining 547 published-course syllabi; domain binding/DNS/HTTPS; Supabase Auth email-confirmation and redirect settings; real authenticated end-to-end browser tests for Admin/Student/College, fee and examination flows. This session has no connected write action for GoDaddy DNS, GitHub Pages repository settings, or Supabase hosted Auth configuration, and no authenticated browser session for these tests. Production dummy records were not created.


- Follow-on syllabus import: matched the official MGAV 2026–27 Master of Public Health curriculum to MGGV course `MGGV-DEG-054` (2 years; relevant bachelor's-level eligibility; 12 subjects; 100/35 theory and 100/35 practical). Source: https://www.mgavidyapeeth.com/upload/syllabus-master-of-public-health-147.html. Added 12 source subject entries with theory and practical rows (24 rows); post-insert query confirms 12 theory and 12 practical rows for this exact MGGV course. No duplicate Arts & Humanities course row was populated.
- Latest verified syllabus counts after both new imports: 554 published courses; 8 courses with syllabus subjects; 546 published courses without subject rows; 220 subject assessment rows total. These counts supersede the earlier same-day count in the section above.
- GitHub Actions validation run 51805786985 and Pages deployment run 51805786967 for commit 4cd8c868a09c72dc74424598c58112cac9441690 both completed successfully. These runs validate and deploy the repository state; they do not prove custom-domain DNS/HTTPS or authenticated application workflows.


## पूर्ण पुनः-जाँच — 25 December 2026

### स्रोत-कोड / सार्वजनिक पेज जाँच
- Main branch के root में मौजूद सभी 45 HTML पेज अलग-अलग fetch करके जाँचे गए।
- सभी 45/45 HTML पेज में Vidyapeeth header के नीचे दोनों Ministry-reference lines मौजूद हैं; दोनों reference numbers और तारीखें source में मिलीं।
- इन 45 पेजों में पुराने “Mahatma Gandhi Global University” नाम का कोई match नहीं मिला। Branding title “Mahatma Gandhi Global Vidyapeeth” / MGGV है।
- सभी 45 पेजों में page title और app.js integration मौजूद मिला। यह source inspection है, वास्तविक browser rendering का विकल्प नहीं।
- index.html, about.html, student.html, diploma-certificate.html और document-studio.html सहित public/student/admin document templates देखे गए। Degree/diploma issue flow में academic record, registration और signatory checks के code gates मौजूद हैं।
- Automated workflow ने consolidated SQL parse, shared JavaScript syntax, सभी HTML pages के inline JavaScript syntax और local links/assets checks सफलतापूर्वक पूरे किए।
- Latest recorded commit 82005b2c6063d4a743e9125e1925a01303b5f5a2 पर validation run 51805864140 और GitHub Pages deployment run 51805864123 दोनों completed / success हैं।

### Live Supabase database — वर्तमान पुनः-जाँचे आँकड़े
- Project status: ACTIVE_HEALTHY; public tables का RLS enabled है।
- Published courses: 554; subjects वाले published courses: 8; subjects के बिना published courses: 546; subject assessment rows: 220.
- Admissions: 7; student profiles: 7.
- Fee invoices/payments: 0 / 0.
- Exam sessions/timetables/question papers/answer sheets: 0 / 0 / 0 / 0.
- Student exam result rows: 5 (इनका published होना अलग से सत्यापित नहीं किया गया).
- Student document requests: 4; issued documents: 0.
- College applications/colleges: 0 / 0.
- CMS site_settings row में MGGV site name, short name, council name, Nagpur address, logo URL, दो signatory names और signature URLs मौजूद हैं।
- ये counts workflow completeness का प्रमाण नहीं हैं; operational test records न होने के कारण Fees/Exam/Result end-to-end चलाकर प्रमाणित नहीं किया गया।

### Security पुनः-जाँच
- Supabase Security/Performance checks complete status में लौटे, लेकिन warnings शेष हैं: 4 anon-callable SECURITY DEFINER functions, 18 authenticated-callable SECURITY DEFINER functions और 22 multiple-permissive-policy findings; Leaked Password Protection disabled है (owner-accepted deferral).
- Reviewed student RPC definitions में student-role और user/profile ownership checks मौजूद हैं; admin RPC definitions में admin-role checks मौजूद हैं। Public registration/college/document verification functions सीमित lookup fields लौटाते हैं। इस code review से पूर्ण penetration test या सभी policies का regression certification नहीं बनता।
- बिना authenticated test accounts के grants या policies को व्यापक रूप से बदलना सुरक्षित नहीं; कोई blanket revoke/consolidation नहीं किया गया।

### अभी भी blocked / incomplete — कोई झूठा completion दावा नहीं
1. 546 courses के लिए प्रमाणित syllabus subjects/marks/pass criteria उपलब्ध नहीं; fabricated curriculum नहीं डाला जाएगा।
2. Domain root और GitHub Pages URL इस checking channel से fetch नहीं हुए। GitHub docs के अनुसार Actions deployment में repository की CNAME file अकेले custom domain bind नहीं करती; GitHub Pages Settings में domain, GoDaddy DNS और HTTPS certificate को owner session में जाँचना/सेट करना बाकी है।
3. Supabase hosted Auth email-confirmation और redirect allow-list dashboard settings को इस session के उपलब्ध tools से बदला/verify नहीं किया जा सका।
4. Admin/Student/College वास्तविक authenticated browser E2E test sessions उपलब्ध नहीं। College records शून्य हैं; college login का live centre-scoped test संभव नहीं।
5. Fees, examinations और official document issuance के लिए operational rows शून्य हैं (5 student result drafts और 4 document requests मौजूद); approved test accounts, clearly-labelled test data और cleanup plan के बिना production में dummy records नहीं डाले गए।
6. Security warnings में शेष 22 policy overlaps और SECURITY DEFINER advisories का policy-by-policy regression/penetration test बाकी है।

**Audit decision:** Source pages and automated checks are verified; selected database imports/RLS changes are applied; latest deployment workflow succeeded. The public custom domain, hosted Auth configuration, live authenticated workflows, and missing syllabus sources remain unverified/incomplete. Project status remains **IN PROGRESS — NOT 100% COMPLETE**.


## अतिरिक्त सुरक्षित workflow / RLS परीक्षण — 25 December 2026 (इस turn का audit)

- Latest repository commit `71ed6856065a92e8bd73151bad4f1e0bfc7dfb1f` पर GitHub Actions validation run `51807572373` और Pages deployment run `51807572364` दोनों completed / success हैं। इससे source validation और Actions deployment सिद्ध होते हैं; custom-domain DNS/HTTPS या browser login प्रमाणित नहीं होते।
- Production database में बिना स्थायी बदलाव के transaction-scoped RLS simulation की गई: Admin claim से 7/7 student profiles और 555/555 courses visible; Student claim से केवल 1 अपना student profile visible; उसी student context में fee invoices, payments, issued documents और exam results की visible rows 0 थीं (इनमें कोई live test record मौजूद नहीं था)। यह SQL/JWT-claim simulation है, वास्तविक browser login नहीं।
- Fee workflow का rollback-only integration test सफल: ₹100 test invoice पर ₹40 receipt के बाद status `part_paid`, ₹60 दूसरी receipt के बाद `paid`; total 2 temporary receipts / ₹100। पूरा transaction rollback किया गया। Post-test production counts फिर से verify किए: invoices 0, payments 0।
- Exam workflow का rollback-only test: temporary published paper student को 1 visible हुआ, 2 questions student को मिले, student submission RPC ने answer-sheet submission स्वीकार किया। Admin evaluation status/marks इस test में conclusively verify नहीं हुए; पूरा transaction rollback किया गया। Post-test production counts: question papers 0, questions 0, answer sheets 0।
- Document PDF generation, private Storage upload, official issued-document registration/download को browser session और Storage workflow के बिना पूरा/प्रमाणित नहीं किया गया। Post-test issued documents count 0।
- College/franchise live E2E test अभी संभव नहीं: production में colleges 0 और college applications 0 हैं; approved college login identity उपलब्ध नहीं।
- Domain/HTTPS और Supabase Auth email confirmation/redirect settings को connected tools से बदलने का कोई authorized write action उपलब्ध नहीं; ये owner-side GitHub Pages/GoDaddy और Supabase Auth Dashboard पर ही configure/verify होने बाकी हैं।
- कोई production dummy admission, fee, exam, या issued-document record छोड़ा नहीं गया। Current database counts previous baseline के अनुरूप हैं। Project status remains **IN PROGRESS — NOT 100% COMPLETE**.


## Admission form demo submission — 26 December 2026 (verified database record)
- Public Admission Form source was inspected. Required checks include name, mobile, course selection from the published course list, and the Important Information consent checkbox. The form inserts into `admission_applications` with status `submitted`; it does not approve admission.
- Anonymous-role insert was tested against the live Supabase database using a clearly labelled test applicant: `MGGV DEMO TEST - NOT A REAL STUDENT`, email `mggv.demo.test@example.com`, course `Accountancy`. The committed test row was then independently read back and confirmed as application `MGGV-APP-2026-000011`, status `submitted`. It is test-only and must never be approved, linked to a real student account, or used to issue a document.
- A temporary additional public INSERT policy was created during diagnosis, then dropped after identifying the pre-existing `mggu_admissions_public_insert` policy. No extra permissive policy remains from that diagnosis. The original policy already permits anonymous/authenticated enquiry submissions only as `submitted`, with no reviewer metadata and no college assignment; the course list is publicly readable (554 published rows observed).
- This was a database/API-role test, not a real browser click-through. The connected session did not provide a browser-control tool, and the public domain plus GitHub Pages URL could not be fetched through the web-checking channel. Therefore, visible form submission, success message rendering, and email-confirmation flow remain unverified.
- GitHub Pages deployment and project validation for commit `3de1570fdf3d057f3a256b16802fbe399ed15f2c` completed successfully (runs `51953997351` and `51953997362`). This does not prove custom-domain HTTPS or authenticated E2E workflows.
- Keep the demo application as a clearly identified test record pending owner decision on cleanup. Do not count it as a real admission or student profile.
