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
