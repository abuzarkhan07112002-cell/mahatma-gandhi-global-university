-- Align BNYS title/eligibility with the current MGAV primary course page and seed its published 23-subject syllabus.
-- Source: https://www.mgavidyapeeth.com/course-details/bachelor-of-naturopathy-and-yoga-sciences
update public.courses
set title='Bachelor of Naturopathy and Yoga Sciences',
    eligibility='12th PCB',
    updated_at=now()
where id='92d2ae82-2ade-4a04-9f2d-dfd79f2c25a7';
with syllabus(subject_code,subject_name,term) as (
 values
 ('B689','Human Anatomy - I & II','Year 1'),
 ('K458','Human Physiology - I & II','Year 1'),
 ('U590','Biochemistry','Year 1'),
 ('F743','Philosophy of Nature Cure I & II','Year 1'),
 ('Z512','Philosophy & Practice of Yoga','Year 1'),
 ('A951','Pathology I & II','Year 2'),
 ('G756','Human Microbiology','Year 2'),
 ('P479','Yoga Physical Culture - I','Year 2'),
 ('Y245','Diagnostic Methods in Naturopathy','Year 2'),
 ('R485','Diagnostic Methods in Modern Medicine','Year 2'),
 ('S488','Basic Pharmacology','Year 2'),
 ('H482','Community Medicine','Year 3'),
 ('L134','Psychology & Basic Psychiatry','Year 3'),
 ('M880','Obstetrics & Gynecology','Year 3'),
 ('D146','Yoga Physical Culture - II','Year 3'),
 ('W471','Massage, Chiropractic, Osteopathy, Aroma and Therapy','Year 3'),
 ('X476','Nutrition & Herbology','Year 3'),
 ('F432','Yoga Therapy','Year 4'),
 ('V291','Hydrotherapy','Year 4'),
 ('J486','Manipulative Therapy','Year 4'),
 ('N403','Fasting & Diet Therapy','Year 4'),
 ('S258','Acupuncture, Reflexology, Reiki, Pranic Healing & Acupressure','Year 4'),
 ('Q267','Physiotherapy','Year 4')
),
expanded as (
 select c.id course_id,s.subject_code,s.subject_name,s.term,x.assessment_type
 from public.courses c cross join syllabus s
 cross join (values ('theory'),('practical')) x(assessment_type)
 where c.id='92d2ae82-2ade-4a04-9f2d-dfd79f2c25a7'
)
insert into public.subjects(course_id,subject_code,subject_name,term,max_marks,pass_marks,assessment_type)
select e.course_id,e.subject_code,e.subject_name,e.term,100,35,e.assessment_type
from expanded e
where not exists(select 1 from public.subjects s where s.course_id=e.course_id and s.subject_code=e.subject_code and s.assessment_type=e.assessment_type);
