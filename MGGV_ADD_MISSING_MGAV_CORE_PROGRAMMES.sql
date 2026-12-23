-- Add three currently listed MGAV programmes that were absent from the MGGV course master.
-- Sources:
-- BEMS: https://www.mgavidyapeeth.com/course-details/bachelor-of-electro-homeopathy-medicine-and-surgery
-- DNYS: https://www.mgavidyapeeth.com/course-details/diploma-in-naturopathy-and-yoga-sciences
-- MHA: https://www.mgavidyapeeth.com/course-details/master-of-hospital-administration
insert into public.courses (title,category,level,duration,eligibility,total_fee,is_published)
select v.title,v.category,v.level,v.duration,v.eligibility,v.total_fee,true
from (values
 ('Bachelor of Electro-homeopathy Medicine and Surgery','Medical & Paramedical','Bachelor','4 Years','12th PCB',120000::numeric),
 ('Diploma in Naturopathy and Yoga Sciences','Arts & Humanities','Diploma','2 Years','12th Pass',15000::numeric),
 ('Master of Hospital Administration','Commerce & Management','Master','2 Years','Graduate',35000::numeric)
) as v(title,category,level,duration,eligibility,total_fee)
where not exists (
 select 1 from public.courses c where lower(trim(c.title))=lower(trim(v.title))
);
