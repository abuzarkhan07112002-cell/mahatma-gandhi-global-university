# MGGU — Owner Final Steps (Hindi)

यह सूची केवल उन कार्रवाइयों के लिए है जिनमें अकाउंट-मालिक की अनुमति या live Supabase / hosting access आवश्यक है। GitHub source-code changes और repository checks में जो काम सम्भव है, वह पहले पूरा किया जाएगा।

## अभी
- जब तक अंतिम source-code validation और deployment status की पुष्टि न हो, कोई नई SQL file न चलाएँ।
- कोई password, Supabase secret/service_role key, OTP या private student record चैट या GitHub में साझा न करें।

## Live Supabase migration — अंतिम review के बाद
1. Supabase Dashboard में सही project खोलें। Project URL को website के `app.js` में configured project URL से मिलाएँ।
2. Database का backup/export लें।
3. SQL Editor में केवल `MGGU_MASTER_SUPABASE_MIGRATION.sql` चलाएँ। पुरानी individual module migration files अलग-अलग न चलाएँ।
4. यदि SQL में error आए, तो उसी error का screenshot/text साझा करें; उसमें email, phone, student data या secret token दिखाई दे तो पहले छिपाएँ।
5. Success मिलने पर केवल test accounts से anon, admin, student और college roles की जाँच करें। वास्तविक विद्यार्थियों का data अभी न डालें।

## Student and centre login setup
- Student self-signup is available on the Student Login page. Supabase Auth email confirmation must be configured, and the GitHub Pages `student-login.html` URL must be included in the Auth redirect allow-list.
- For each approved centre, create the owner’s Auth account in Supabase Dashboard → Authentication → Users using the centre email. Then open Admin Dashboard → Approved Centre Login Linking and link that email to the centre. Use a separate login account, never a student account.

## Hosting / Domain
1. GitHub Pages deployment के सफल होने की पुष्टि करें।
2. Custom domain चाहिए तो domain provider के DNS records और GitHub Pages custom-domain settings account owner को configure करने होंगे।
3. HTTPS सक्रिय होने और custom domain पर सभी pages खुलने की जाँच करें।

## व्यवसायिक / कानूनी पुष्टि
- Course names, duration और fees को अंतिम approved prospectus से मिलाना होगा।
- संस्था की कानूनी स्थिति, programme approvals, affiliation और degree-awarding authority के current official orders सक्षम statutory authority से स्वतंत्र रूप से verify कराएँ। Website code या generated certificate इसका प्रमाण नहीं है।
- Online payment gateway चाहिए तो payment provider account, merchant onboarding, webhook endpoint और production secrets owner को provider के साथ configure करने होंगे। अभी portal administrator-entered payment receipts record करता है; यह online payment gateway नहीं है।

## सुरक्षा
- Service-role key केवल server-side secret store में रखी जाए; कभी `app.js`, HTML, GitHub repository या public website में नहीं।
- Migration और role/RLS/storage tests pass होने तक real student data, live fees या official qualification documents जारी न करें।
