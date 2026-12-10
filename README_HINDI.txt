MGGU WEBSITE V13 – HINDI GUIDE

1. ZIP extract karke my-institute-website folder kholiye.
2. index.html par double-click karke website preview dekhiye.
3. Yeh abhi local preview hai. Supabase database, secure login, private document storage, payment gateway aur live result workflows abhi connect nahi hue hain.
4. Is preview mein real student data ya payment details enter na karein.
5. 2015 ka institutional start year tabhi publish karein jab uska documentary proof available ho. Is version mein koi purani date bana kar nahi dali gayi hai.


SUPABASE CONNECTION UPDATE (10-12-2026)
- app.js is configured for the MGGU Supabase project URL supplied by the owner.
- Browser publishable key is configured in app.js; this is intended for browser use.
- Never place a service_role/secret key in website files.
- Database migration has NOT been run automatically. Apply MGGU_REGISTRATION_MIGRATION.sql only after reviewing and confirming the project.
- Supabase currently reports 0 auth.users and the public tables appeared empty during the owner's dashboard checks. Create the first authorized admin account and assign admin role securely before relying on admin pages.
