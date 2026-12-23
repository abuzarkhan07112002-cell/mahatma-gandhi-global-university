-- MGGU CENTRAL DOCUMENT STUDIO
-- Applied to Supabase project azefzfmhnjhxigwltgjc.
-- Keeps issued PDFs private; students can read only their own issued files.
alter table public.issued_documents
  add column if not exists document_payload jsonb not null default '{}'::jsonb,
  add column if not exists bundle_id uuid,
  add column if not exists storage_path text,
  add column if not exists verification_url text;

alter table public.issued_documents drop constraint if exists mggu_issued_documents_type_check;
alter table public.issued_documents drop constraint if exists issued_documents_document_type_check;
alter table public.issued_documents add constraint mggu_issued_documents_type_check
check (document_type in ('Degree Certificate','Diploma Certificate','Course Completion Certificate','Provisional Certificate','Marksheet','ID Card','Registration Certificate','Migration Certificate','No Objection Certificate','Hall Ticket','Character Certificate','Bonafide Certificate','Internship Certificate','Academic Verification Letter'));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('mggu-issued-documents','mggu-issued-documents',false,10485760,array['application/pdf'])
on conflict (id) do update set public=false,file_size_limit=10485760,allowed_mime_types=array['application/pdf'];

drop policy if exists mggu_issued_pdf_admin_insert on storage.objects;
create policy mggu_issued_pdf_admin_insert on storage.objects for insert to authenticated
with check (bucket_id='mggu-issued-documents' and public.mggu_is_admin());
drop policy if exists mggu_issued_pdf_admin_select on storage.objects;
create policy mggu_issued_pdf_admin_select on storage.objects for select to authenticated
using (bucket_id='mggu-issued-documents' and public.mggu_is_admin());
drop policy if exists mggu_issued_pdf_student_select on storage.objects;
create policy mggu_issued_pdf_student_select on storage.objects for select to authenticated
using (bucket_id='mggu-issued-documents' and exists (
 select 1 from public.issued_documents d join public.student_profiles s on s.id=d.student_profile_id
 where d.storage_path=name and s.user_id=auth.uid() and d.status='issued'
));

create or replace function public.mggu_register_generated_document(
 p_student_profile_id uuid,p_document_type text,p_document_no text,p_verification_code text,
 p_storage_path text,p_issue_date date,p_bundle_id uuid default null,p_document_payload jsonb default '{}'::jsonb
) returns public.issued_documents
language plpgsql security invoker set search_path=public
as $$
declare
 v_student public.student_profiles%rowtype;
 v_doc public.issued_documents%rowtype;
 v_academic public.student_academic_records%rowtype;
 v_result_id uuid;
 v_ticket_id uuid;
 v_request_id uuid;
begin
 if auth.uid() is null or not public.mggu_is_admin() then raise exception 'Administrator access required'; end if;
 if p_document_type not in ('Degree Certificate','Diploma Certificate','Course Completion Certificate','Provisional Certificate','Marksheet','Transcript','ID Card','Registration Certificate','Migration Certificate','No Objection Certificate','Hall Ticket','Character Certificate','Bonafide Certificate','Internship Certificate','Academic Verification Letter') then raise exception 'Unsupported document type'; end if;
 if p_document_no is null or length(trim(p_document_no))<5 or length(trim(p_document_no))>80
    or p_verification_code is null or length(trim(p_verification_code))<8
    or p_storage_path is null or p_storage_path !~ '^[0-9a-fA-F-]{36}/[A-Za-z0-9._-]+[.]pdf$'
    or p_issue_date is null then raise exception 'Document metadata is incomplete'; end if;
 if exists(select 1 from public.issued_documents d where upper(d.document_no)=upper(trim(p_document_no))) then
  raise exception 'Document number already exists';
 end if;
 select * into v_student from public.student_profiles where id=p_student_profile_id for share;
 if not found then raise exception 'Student profile not found'; end if;
 if coalesce(p_document_payload->>'template','') in ('demo','draft','preview','not_issued') then
  raise exception 'Demo or draft payloads cannot be officially issued';
 end if;
 if p_document_type='ID Card' and v_student.academic_status<>'active' then
  raise exception 'ID card requires active student status';
 end if;
 if p_document_type='Registration Certificate' and not exists(
  select 1 from public.registration_records r
  where (r.student_profile_id=v_student.id or (r.student_profile_id is null and r.holder_name=v_student.full_name and r.roll_no=v_student.roll_no))
    and r.status='active' and r.valid_until>=p_issue_date
 ) then raise exception 'No matching active registration is available'; end if;
 if p_document_type='Hall Ticket' then
  v_ticket_id:=nullif(p_document_payload->>'hall_ticket_id','')::uuid;
  if v_ticket_id is null or not exists(select 1 from public.exam_hall_tickets h where h.id=v_ticket_id and h.student_profile_id=p_student_profile_id and h.status='published') then
   raise exception 'Selected published hall ticket does not exist for this student';
  end if;
 end if;
 if p_document_type='Marksheet' then
  v_result_id:=nullif(p_document_payload->>'result_id','')::uuid;
  if v_result_id is null or not exists(select 1 from public.student_exam_results r where r.id=v_result_id and r.student_profile_id=p_student_profile_id and r.result_status in ('pass','fail')) then
   raise exception 'Selected published examination result does not exist for this student';
  end if;
 end if;
 if p_document_type='Transcript' and not exists(select 1 from public.student_exam_results r where r.student_profile_id=p_student_profile_id and r.result_status in ('pass','fail')) then
  raise exception 'Transcript requires at least one published examination result';
 end if;
 if p_document_type in ('Degree Certificate','Diploma Certificate','Course Completion Certificate','Provisional Certificate')
    and (not exists(select 1 from public.student_academic_records a where a.student_profile_id=p_student_profile_id and a.course_completion_date is not null and (a.passing_date is not null or a.passing_year is not null))
         or not exists(select 1 from public.student_exam_results r where r.student_profile_id=p_student_profile_id and r.result_status='pass')) then
  raise exception 'Award document requires completed academic record, passing date/year and published passing result';
 end if;
 if p_document_type in ('Migration Certificate','No Objection Certificate','Character Certificate','Bonafide Certificate','Internship Certificate','Academic Verification Letter') then
  select q.id into v_request_id from public.student_document_requests q
  where q.student_profile_id=p_student_profile_id and q.document_type=p_document_type and q.status='approved'
  order by q.reviewed_at desc nulls last limit 1 for update;
  if v_request_id is null then raise exception 'An approved matching student document request is required before issue'; end if;
 end if;
 if p_document_type='Migration Certificate' and not exists(
  select 1 from public.student_academic_records a where a.student_profile_id=p_student_profile_id
 ) then raise exception 'Migration requires a recorded academic enrolment'; end if;
 if p_document_type='Internship Certificate' then
  select * into v_academic from public.student_academic_records a
  where a.student_profile_id=p_student_profile_id and a.internship_start_date is not null
    and a.internship_end_date is not null and a.internship_end_date>=a.internship_start_date
    and nullif(trim(coalesce(a.admin_remarks,'')),'') is not null
  order by a.internship_end_date desc limit 1;
  if not found then raise exception 'Verified internship dates and administrator evidence/remarks are required'; end if;
 end if;
 if p_document_type='Bonafide Certificate' and v_student.academic_status<>'active' then
  raise exception 'Bonafide certificate requires active student status';
 end if;
 insert into public.issued_documents(student_id,student_profile_id,student_name,course_name,document_type,document_no,verification_code,storage_path,issue_date,issued_at,status,created_by,issued_by,bundle_id,document_payload,verification_url)
 values(v_student.id,v_student.id,v_student.full_name,v_student.course_name,p_document_type,trim(p_document_no),trim(p_verification_code),p_storage_path,p_issue_date,p_issue_date::timestamp at time zone 'UTC','issued',auth.uid(),auth.uid(),p_bundle_id,coalesce(p_document_payload,'{}'::jsonb),'verification.html?number='||trim(p_document_no))
 returning * into v_doc;
 return v_doc;
end;$$;
revoke all on function public.mggu_register_generated_document(uuid,text,text,text,text,date,uuid,jsonb) from public,anon;
grant execute on function public.mggu_register_generated_document(uuid,text,text,text,text,date,uuid,jsonb) to authenticated;
create index if not exists mggu_issued_documents_bundle_idx on public.issued_documents(bundle_id) where bundle_id is not null;
create index if not exists mggu_issued_documents_student_idx on public.issued_documents(student_profile_id,issued_at desc);
