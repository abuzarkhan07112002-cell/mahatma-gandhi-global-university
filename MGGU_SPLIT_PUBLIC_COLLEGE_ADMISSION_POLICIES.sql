-- Separate anonymous and authenticated submission policies so anon does not query private colleges.
begin;
drop policy if exists mggu_college_app_public_insert on public.college_admissions;
drop policy if exists mggu_college_admissions_anon_insert on public.college_admissions;
drop policy if exists mggu_college_admissions_authenticated_insert on public.college_admissions;
create policy mggu_college_admissions_anon_insert
on public.college_admissions
for insert
to anon
with check (
  status = 'submitted'
  and college_id is null
  and length(trim(applicant_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and (email is null or length(trim(email)) <= 254)
  and (course_name is null or length(trim(course_name)) between 1 and 180)
  and (student_count is null or student_count between 1 and 10000)
);
create policy mggu_college_admissions_authenticated_insert
on public.college_admissions
for insert
to authenticated
with check (
  status = 'submitted'
  and length(trim(applicant_name)) between 2 and 160
  and length(trim(mobile)) between 5 and 25
  and (email is null or length(trim(email)) <= 254)
  and (course_name is null or length(trim(course_name)) between 1 and 180)
  and (student_count is null or student_count between 1 and 10000)
  and (
    college_id is null
    or exists (
      select 1
      from public.colleges c
      where c.id = public.college_admissions.college_id
        and c.user_id = (select auth.uid())
        and c.status = 'active'
    )
  )
);
commit;
