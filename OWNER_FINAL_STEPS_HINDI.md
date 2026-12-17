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
