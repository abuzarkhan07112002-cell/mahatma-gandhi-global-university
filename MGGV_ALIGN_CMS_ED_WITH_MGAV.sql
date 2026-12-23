-- Align the MGGV CMS & ED course with the current MGAV primary reference.
-- Source: https://mgavidyapeeth.com/course-details/community-medical-service-essential-drugs
-- MGAV lists this course as a 2-year Diploma, 10th-pass eligibility, total fee ₹22,000.
-- This row had no linked admissions or student profiles; the separate 12th/18-month PDF variant is preserved.
update public.courses
set title = 'Community Medical Service & Essential Drugs',
    duration = '2 Years',
    eligibility = '10th Pass',
    total_fee = 22000,
    updated_at = now()
where id = 'e096339a-4a78-4197-9875-e20f42ca0322'
  and title = 'Diploma in Community Medical Service and Essential Drugs (CMS & ED)'
  and duration = '18 Months · 3 Semesters'
  and total_fee = 60000;
