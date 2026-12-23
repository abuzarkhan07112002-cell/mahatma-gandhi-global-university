-- Seed the three newly added MGAV core programmes with their published syllabus subjects.
-- Each subject has Theory 100/35 and Practical 100/35 per the current MGAV syllabus pages.
with syllabus(course_title,subject_code,subject_name,term) as (
 values
 ('Bachelor of Electro-homeopathy Medicine and Surgery','K495','Biology and Biochemistry','Year 1'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','H632','Anatomy - I','Year 1'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','M381','Physiology - I','Year 1'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','L846','Electro Homeopathy','Year 1'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','B974','Health and Hygiene','Year 2'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','H789','Anatomy - II','Year 2'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','Y403','Physiology - II','Year 2'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','U145','Material Medical','Year 2'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','Q589','Pathology','Year 3'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','K464','E.N.T. and Ophthalmology','Year 3'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','U594','Gynae. Obst. and Paed','Year 3'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','F747','Practice of Medicine - I','Year 3'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','S472','Minor Surgery','Year 4'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','P258','Medical Jurisprudence','Year 4'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','J486','Iridology','Year 4'),
 ('Bachelor of Electro-homeopathy Medicine and Surgery','N473','Practice of Medicine II','Year 4'),
 ('Diploma in Naturopathy and Yoga Sciences','B456','Nature Cure and Physiology','Year 1'),
 ('Diploma in Naturopathy and Yoga Sciences','K423','Anatomy','Year 1'),
 ('Diploma in Naturopathy and Yoga Sciences','U437','Physiology','Year 1'),
 ('Diploma in Naturopathy and Yoga Sciences','F468','Public Health Hygiene','Year 1'),
 ('Diploma in Naturopathy and Yoga Sciences','Z445','First Aid','Year 1'),
 ('Diploma in Naturopathy and Yoga Sciences','A476','Pathology','Year 2'),
 ('Diploma in Naturopathy and Yoga Sciences','G453','Hydro Therapy','Year 2'),
 ('Diploma in Naturopathy and Yoga Sciences','P49','Mud Therapy','Year 2'),
 ('Diploma in Naturopathy and Yoga Sciences','Y428','Chromo Therapy','Year 2'),
 ('Diploma in Naturopathy and Yoga Sciences','R435','Facial Expression','Year 2'),
 ('Master of Hospital Administration','W436','Health Economics','Year 1'),
 ('Master of Hospital Administration','U295','Human Resource Management','Year 1'),
 ('Master of Hospital Administration','D445','Hospital Services Marketing','Year 1'),
 ('Master of Hospital Administration','M460','Hospital Financial Management','Year 1'),
 ('Master of Hospital Administration','L453','Healthcare Quality Management','Year 1'),
 ('Master of Hospital Administration','P968','Healthcare Laws','Year 1'),
 ('Master of Hospital Administration','K416','Medical Terminologies','Year 2'),
 ('Master of Hospital Administration','W275','Organizational Behavior Management','Year 2'),
 ('Master of Hospital Administration','Z435','Public Health Policy','Year 2'),
 ('Master of Hospital Administration','B470','Strategic Management','Year 2'),
 ('Master of Hospital Administration','R451','Digital Health','Year 2'),
 ('Master of Hospital Administration','Y969','Hospital Project Management','Year 2')
),
expanded as (
 select c.id course_id,s.subject_code,s.subject_name,s.term,x.assessment_type
 from syllabus s join public.courses c on c.title=s.course_title
 cross join (values ('theory'),('practical')) x(assessment_type)
)
insert into public.subjects(course_id,subject_code,subject_name,term,max_marks,pass_marks,assessment_type)
select e.course_id,e.subject_code,e.subject_name,e.term,100,35,e.assessment_type
from expanded e
where not exists (
 select 1 from public.subjects s where s.course_id=e.course_id
 and s.subject_code=e.subject_code and s.term=e.term
 and s.assessment_type=e.assessment_type
);
