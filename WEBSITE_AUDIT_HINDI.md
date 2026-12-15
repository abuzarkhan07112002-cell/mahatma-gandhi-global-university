# MGGU Website Audit — 16 December 2026

यह GitHub source-code audit summary है; live production certification नहीं।

## इस ऑडिट में किए गए कोड सुधार
- Registration certificate requests के लिए anonymous INSERT SQL grant को master migration और focused grants-fix file में जोड़ा।
- Diploma / degree document generator अब active registration, linked student profile और completed academic record जाँचता है; certificate preview में रिकॉर्ड से आए student/academic fields read-only हैं।
- Public verification में Registration Certificate lookup को registration RPC से जोड़ा; academic document lookup में document-type matching जोड़ी।
- Public verification UI को master SQL द्वारा वास्तव में लौटाए जाने वाले fields के अनुरूप किया।
- Result generator से बिना approved exam regulations के स्वतः FIRST / SECOND / THIRD DIVISION देने वाला threshold logic हटाया; division/grade अब अधिकृत नियम के अनुसार administrator द्वारा दर्ज किया जा सकता है।
- Homepage से unverified Ministry reference हटाया और institutional/programme approval की independent official verification की सूचना जोड़ी।
- Student ID card से unverified Ministry reference हटाया।
- GitHub Actions में सभी HTML pages के inline JavaScript syntax check को जोड़ा।

## GitHub में मौजूद connected modules
- Public admission enquiry, admin review/approval and student profile linking
- Admin, student and college login role checks through Supabase Auth
- Student academic records and document requests
- Private student photograph storage policies
- Registration records, renewal history and limited public verification
- Fee invoices and atomic administrator-entered payment receipts
- College/franchise application, approval and centre-scoped records
- Timetable, question papers, online MCQ exam submission, paper distribution, hall tickets and results
- Public academic document verification
- Student self-signup through Supabase Auth; admission approval links the same email to the student profile
- Admin-only linking of approved centre records to separately created college Auth accounts

## Automated checks
- PostgreSQL parser check for consolidated migration and read-only audit SQL
- Local HTML href/src target check
- Inline JavaScript syntax check across HTML pages

इन checks का pass होना live database, runtime behaviour, external links, mobile layout या legal approval का प्रमाण नहीं है।

## Remaining before production
- Existing Supabase schema reconciliation and reviewed master migration execution in the correct live project
- Live role/RLS/storage testing for anon, admin, student and college roles
- End-to-end workflows with test accounts
- Student signup requires Supabase Auth email confirmation / redirect allow-list configuration
- Centre Auth user must first be created in Supabase Auth, then linked from the Admin Dashboard
- Timetable-to-hall-ticket prefill is present; centre, room and seat details still require administrator verification
- Course names, durations and fees reconciliation against the approved prospectus
- Online payment gateway/webhook integration, if online payments are required
- Full live browser/mobile testing and custom-domain verification
- Independent legal confirmation of institutional status, programme approvals and degree-awarding authority

## Production safety
- Do not enter real student data or collect actual fees until live migration, RLS, storage and workflow tests pass.
- Never commit service_role keys, passwords or private student data.
- Website code, branding or a generated certificate does not establish statutory recognition or degree-awarding authority.
