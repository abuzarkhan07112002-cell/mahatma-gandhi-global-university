-- Add the separately listed MGAV Diploma in Yoga & Naturopathy (distinct from DNYS).
-- Source: https://www.mgavidyapeeth.com/course-details/diploma-in-yoga-naturopathy
-- Published details: 2 years, 10+2 eligibility, ₹50,000 total fee, 12 theory papers.
insert into public.courses(title,category,level,duration,eligibility,total_fee,is_published)
select 'Diploma in Yoga & Naturopathy','Medical & Paramedical','Diploma','2 Years','10+2',50000,true
where not exists(select 1 from public.courses where lower(trim(title))=lower('Diploma in Yoga & Naturopathy'));
insert into public.subjects(course_id,subject_code,subject_name,term,max_marks,pass_marks,assessment_type)
select c.id,v.subject_code,v.subject_name,v.term,100,35,'theory'
from public.courses c
cross join (values
 ('DYN101','Fundamentals of Yoga','Year 1'),
 ('DYN102','Human Anatomy & Physiology','Year 1'),
 ('DYN103','Naturopathy Principles','Year 1'),
 ('DYN104','Yoga Philosophy','Year 1'),
 ('DYN105','Nutrition & Diet','Year 1'),
 ('DYN106','Yoga Practice','Year 1'),
 ('DYN201','Therapeutic Yoga','Year 2'),
 ('DYN202','Naturopathy Treatments','Year 2'),
 ('DYN203','Yoga Therapy','Year 2'),
 ('DYN204','Stress Management','Year 2'),
 ('DYN205','Clinical Yoga Practice','Year 2'),
 ('DYN206','Internship','Year 2')
) as v(subject_code,subject_name,term)
where c.title='Diploma in Yoga & Naturopathy'
and not exists(select 1 from public.subjects s where s.course_id=c.id and s.subject_code=v.subject_code and s.assessment_type='theory');
