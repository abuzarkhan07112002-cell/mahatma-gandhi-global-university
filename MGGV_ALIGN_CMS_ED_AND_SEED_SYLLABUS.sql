-- Align CMS & ED with the current MGAV primary course page.
-- Source: https://www.mgavidyapeeth.com/course-details/community-medical-service-essential-drugs
update public.courses
set eligibility='10th Pass',duration='2 Years',total_fee=22000,updated_at=now()
where id='e096339a-4a78-4197-9875-e20f42ca0322'
  and title='Community Medical Service & Essential Drugs';
-- Keep the prior PDF-based 12th/18-month/₹32,000 row for audit, but remove it from the public catalogue.
update public.courses
set is_published=false,updated_at=now()
where id='acaca98c-2b1f-46c3-88c7-dad3ee049169';
-- Published MGAV syllabus: 10 subjects, Theory 100/35 and Practical 100/35.
with syllabus(subject_code,subject_name,term) as (
 values
 ('B689','Anatomy and Physiology','Year 1'),
 ('K458','Pathology','Year 1'),
 ('U590','Community Health and Hygiene','Year 1'),
 ('F743','Pharmacology','Year 1'),
 ('Z512','Medical Jurisprudence','Year 1'),
 ('A951','Obstetrics and Gynaecology','Year 2'),
 ('G756','Practice of Medicine','Year 2'),
 ('P479','Primary Health Care','Year 2'),
 ('Y245','Theoretical Knowledge','Year 2'),
 ('R485','Practical Skills','Year 2')
),
expanded as (
 select c.id course_id,s.subject_code,s.subject_name,s.term,x.assessment_type
 from public.courses c cross join syllabus s
 cross join (values ('theory'),('practical')) x(assessment_type)
 where c.id='e096339a-4a78-4197-9875-e20f42ca0322'
)
insert into public.subjects(course_id,subject_code,subject_name,term,max_marks,pass_marks,assessment_type)
select e.course_id,e.subject_code,e.subject_name,e.term,100,35,e.assessment_type
from expanded e
where not exists(select 1 from public.subjects s where s.course_id=e.course_id and s.subject_code=e.subject_code and s.assessment_type=e.assessment_type);
