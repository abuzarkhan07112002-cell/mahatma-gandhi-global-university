-- MGGU ACADEMIC DOCUMENT TYPE EXPANSION
-- Additive compatibility change: expands the allowed document_type values.
-- Does not issue documents or change existing document records.
begin;
do $mggu$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid='public.issued_documents'::regclass
      and contype='c'
      and pg_get_constraintdef(oid) ilike '%document_type%'
  loop
    execute format('alter table public.issued_documents drop constraint %I',c.conname);
  end loop;
end
$mggu$;
alter table public.issued_documents
 add constraint mggu_issued_documents_type_check
 check (document_type in (
  'Degree Certificate','Diploma Certificate','Course Completion Certificate',
  'Provisional Certificate','Marksheet','ID Card','Registration Certificate',
  'Migration Certificate','No Objection Certificate','Bonafide Certificate',
  'Character Certificate','Verification Letter','Internship Completion Certificate',
  'Transcript'
 ));
commit;
