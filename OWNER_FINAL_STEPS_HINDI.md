# MGGU — Owner Final Steps (Hindi)

यह सूची केवल उन कार्रवाइयों के लिए है जिनमें अकाउंट-मालिक की अनुमति या live Supabase / hosting access आवश्यक है। GitHub source-code review और repository checks अलग से किए जा रहे हैं।

## अभी आपकी तरफ़ से केवल एक काम

1. Supabase Dashboard में वही project खोलें जिसका URL website के `app.js` में है: `https://azefzfmhnjhxigwltgjc.supabase.co`।
2. SQL Editor में repository की `MGGU_ONE_TIME_DATABASE_SCHEMA_AUDIT.sql` फाइल का पूरा code चलाएँ। यह केवल schema/security inventory पढ़ता है; tables या student records में बदलाव नहीं करता।
3. Result को CSV में export करें। Upload करने से पहले CSV में यदि कोई password, token, API secret या निजी जानकारी दिखाई दे तो उसे हटाएँ/छिपाएँ; फिर CSV इसी chat में upload करें।

**अभी `MGGU_MASTER_SUPABASE_MIGRATION.sql`, पुराने setup scripts या `MGGU-Database-Final-Patch-v1.sql` न चलाएँ।** मौजूदा Master SQL में पुराने records/constraints पर बदलाव हैं; पहले live schema से हर बदलाव का मिलान जरूरी है। पुरानी CSV snapshot अकेली live database की आज की स्थिति साबित नहीं करती।

## CSV मिलने के बाद मेरी तरफ़ से
- Live schema, table columns, grants, RLS policies, triggers और functions का code से मिलान।
- Existing data सुरक्षित रखते हुए आवश्यक SQL का final review।
- Website modules के queries/RPC names और database columns का cross-check।
- GitHub static validation दोबारा चलाना और जो source-code fixes सुरक्षित हों उन्हें repository में commit करना।
- उसके बाद आपको केवल एक reviewed SQL script और बहुत छोटे test steps देना।

## जब तक migration और tests पूरे नहीं होते
- Real student data, live fee collection या official qualification documents जारी न करें।
- कोई password, OTP, Supabase secret/service_role key या private student record चैट/GitHub में साझा न करें।
- Database migration से पहले Supabase backup/export लें।

## Student and centre login — migration के बाद
- Student self-signup के लिए Supabase Auth email confirmation चालू होना चाहिए और GitHub Pages का `student-login.html` URL Auth redirect allow-list में होना चाहिए।
- Approved centre के लिए अलग Auth user बनाकर Admin Dashboard → Approved Centre Login Linking से centre से link करना होगा। Student account को centre login न बनाएं।

## Hosting / Domain — database test के बाद
- GitHub Pages deployment सफल होने की पुष्टि करें।
- Custom domain चाहिए तो domain provider के DNS records और GitHub Pages custom-domain settings account owner को configure करने होंगे।
- HTTPS और custom domain पर सभी pages खुलने की जाँच करें।

## व्यवसायिक / कानूनी पुष्टि
- Course names, duration और fees को अंतिम approved prospectus से मिलाना होगा।
- संस्था की कानूनी स्थिति, programme approvals, affiliation और degree-awarding authority के current official orders सक्षम statutory authority से स्वतंत्र रूप से verify कराएँ। Website code या generated certificate इसका प्रमाण नहीं है।
- अभी portal administrator-entered payment receipts record करता है; online payment gateway/webhook implemented नहीं है।
