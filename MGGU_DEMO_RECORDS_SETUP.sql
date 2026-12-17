-- MGGU isolated demo registration/document data.
-- All rows are permanently labelled DEMO ONLY and never enter real student/admission tables.
-- Safe to reapply; unique demo codes and document numbers prevent duplicates.

CREATE TABLE IF NOT EXISTS public.mggu_demo_students (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  demo_code text NOT NULL UNIQUE,
  student_name text NOT NULL,
  father_name text NOT NULL,
  course_name text NOT NULL,
  registration_no text NOT NULL UNIQUE,
  roll_no text NOT NULL UNIQUE,
  admission_date date NOT NULL,
  passing_date date NOT NULL,
  result_label text NOT NULL DEFAULT 'DEMO PASS',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.mggu_demo_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  demo_student_id uuid NOT NULL REFERENCES public.mggu_demo_students(id) ON DELETE CASCADE,
  document_no text NOT NULL UNIQUE,
  document_type text NOT NULL,
  issue_date date NOT NULL,
  status text NOT NULL DEFAULT 'DEMO ONLY',
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT mggu_demo_documents_status_check CHECK (status='DEMO ONLY')
);
ALTER TABLE public.mggu_demo_students ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mggu_demo_documents ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.mggu_demo_students, public.mggu_demo_documents TO authenticated;
REVOKE ALL ON public.mggu_demo_students, public.mggu_demo_documents FROM anon, PUBLIC;
DROP POLICY IF EXISTS mggu_demo_students_admin_read ON public.mggu_demo_students;
CREATE POLICY mggu_demo_students_admin_read ON public.mggu_demo_students FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles p WHERE p.user_id=(SELECT auth.uid()) AND lower(p.role)='admin'));
DROP POLICY IF EXISTS mggu_demo_documents_admin_read ON public.mggu_demo_documents;
CREATE POLICY mggu_demo_documents_admin_read ON public.mggu_demo_documents FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles p WHERE p.user_id=(SELECT auth.uid()) AND lower(p.role)='admin'));

CREATE OR REPLACE FUNCTION public.mggu_verify_demo_document(p_document_no text)
RETURNS TABLE(document_no text,document_type text,student_name text,course_name text,roll_no text,issue_date date,status text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $function$
 SELECT d.document_no,d.document_type,s.student_name,s.course_name,s.roll_no,d.issue_date,'DEMO ONLY — NOT VALID'::text
 FROM public.mggu_demo_documents d JOIN public.mggu_demo_students s ON s.id=d.demo_student_id
 WHERE upper(d.document_no)=upper(trim(p_document_no)) LIMIT 1;
$function$;
REVOKE ALL ON FUNCTION public.mggu_verify_demo_document(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mggu_verify_demo_document(text) TO anon,authenticated;

CREATE OR REPLACE FUNCTION public.mggu_seed_demo_records()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $function$
DECLARE v_admin uuid:=auth.uid(); v_new integer;
BEGIN
 IF v_admin IS NULL OR NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.user_id=v_admin AND lower(p.role)='admin') THEN
  RAISE EXCEPTION 'Administrator access required' USING ERRCODE='42501';
 END IF;
 INSERT INTO public.mggu_demo_students(demo_code,student_name,father_name,course_name,registration_no,roll_no,admission_date,passing_date,result_label) VALUES
 ('DEMO-001','Aarav Sharma','Rajesh Sharma','Diploma in Medical Laboratory Technology','DEMO-REG-2026-001','DEMO-ROLL-001','2024-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-002','Sara Khan','Imran Khan','Diploma in Physiotherapy Assistant','DEMO-REG-2026-002','DEMO-ROLL-002','2024-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-003','Rohan Patil','Suresh Patil','Bachelor of Science (Sample Programme)','DEMO-REG-2026-003','DEMO-ROLL-003','2023-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-004','Ayesha Shaikh','Nadeem Shaikh','Diploma in Nursing Assistant','DEMO-REG-2026-004','DEMO-ROLL-004','2024-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-005','Kabir Verma','Amit Verma','Bachelor of Arts (Sample Programme)','DEMO-REG-2026-005','DEMO-ROLL-005','2023-07-01','2026-06-30','DEMO PASS')
 ON CONFLICT(demo_code) DO NOTHING;
 GET DIAGNOSTICS v_new=ROW_COUNT;
 INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
 SELECT id,registration_no,'Registration Certificate',CURRENT_DATE FROM public.mggu_demo_students ON CONFLICT(document_no) DO NOTHING;
 INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
 SELECT id,'DEMO-DIP-'||right(demo_code,3),'Diploma Certificate',CURRENT_DATE FROM public.mggu_demo_students WHERE demo_code IN ('DEMO-001','DEMO-002','DEMO-004') ON CONFLICT(document_no) DO NOTHING;
 INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
 SELECT id,'DEMO-DEG-'||right(demo_code,3),'Degree Certificate',CURRENT_DATE FROM public.mggu_demo_students WHERE demo_code IN ('DEMO-003','DEMO-005') ON CONFLICT(document_no) DO NOTHING;
 INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
 SELECT id,'DEMO-MRK-'||right(demo_code,3),'Marksheet',CURRENT_DATE FROM public.mggu_demo_students ON CONFLICT(document_no) DO NOTHING;
 INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
 SELECT id,'DEMO-VER-'||right(demo_code,3),'Verification Certificate',CURRENT_DATE FROM public.mggu_demo_students ON CONFLICT(document_no) DO NOTHING;
 RETURN jsonb_build_object('success',true,'new_students',v_new,'students_total',(SELECT count(*) FROM public.mggu_demo_students),'documents_total',(SELECT count(*) FROM public.mggu_demo_documents));
END;
$function$;
REVOKE ALL ON FUNCTION public.mggu_seed_demo_records() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.mggu_seed_demo_records() TO authenticated;

-- Seed the five sample registrations and their 20 documents.
INSERT INTO public.mggu_demo_students(demo_code,student_name,father_name,course_name,registration_no,roll_no,admission_date,passing_date,result_label) VALUES
 ('DEMO-001','Aarav Sharma','Rajesh Sharma','Diploma in Medical Laboratory Technology','DEMO-REG-2026-001','DEMO-ROLL-001','2024-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-002','Sara Khan','Imran Khan','Diploma in Physiotherapy Assistant','DEMO-REG-2026-002','DEMO-ROLL-002','2024-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-003','Rohan Patil','Suresh Patil','Bachelor of Science (Sample Programme)','DEMO-REG-2026-003','DEMO-ROLL-003','2023-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-004','Ayesha Shaikh','Nadeem Shaikh','Diploma in Nursing Assistant','DEMO-REG-2026-004','DEMO-ROLL-004','2024-07-01','2026-06-30','DEMO PASS'),
 ('DEMO-005','Kabir Verma','Amit Verma','Bachelor of Arts (Sample Programme)','DEMO-REG-2026-005','DEMO-ROLL-005','2023-07-01','2026-06-30','DEMO PASS')
ON CONFLICT(demo_code) DO NOTHING;
INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
SELECT id,registration_no,'Registration Certificate',CURRENT_DATE FROM public.mggu_demo_students ON CONFLICT(document_no) DO NOTHING;
INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
SELECT id,'DEMO-DIP-'||right(demo_code,3),'Diploma Certificate',CURRENT_DATE FROM public.mggu_demo_students WHERE demo_code IN ('DEMO-001','DEMO-002','DEMO-004') ON CONFLICT(document_no) DO NOTHING;
INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
SELECT id,'DEMO-DEG-'||right(demo_code,3),'Degree Certificate',CURRENT_DATE FROM public.mggu_demo_students WHERE demo_code IN ('DEMO-003','DEMO-005') ON CONFLICT(document_no) DO NOTHING;
INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
SELECT id,'DEMO-MRK-'||right(demo_code,3),'Marksheet',CURRENT_DATE FROM public.mggu_demo_students ON CONFLICT(document_no) DO NOTHING;
INSERT INTO public.mggu_demo_documents(demo_student_id,document_no,document_type,issue_date)
SELECT id,'DEMO-VER-'||right(demo_code,3),'Verification Certificate',CURRENT_DATE FROM public.mggu_demo_students ON CONFLICT(document_no) DO NOTHING;
