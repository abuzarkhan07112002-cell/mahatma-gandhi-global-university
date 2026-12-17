-- MGGU ACADEMIC DOCUMENT TYPE EXPANSION
-- Controlled compatibility change: replaces only the known document_type
-- constraint created by the MGGU master migration. Any unknown constraint
-- causes a safe stop so an operator can inspect it before changing the schema.
-- Does not issue documents or change existing document records.
begin;
do $mggu$
declare c record;
begin
  for c in
    select conname, pg_get_constraintdef(oid) as definition
    from pg_constraint
    where conrelid='public.issued_documents'::regclass
      and contype='c'
      and pg_get_constraintdef(oid) ilike '%document_type%'
  loop
    if c.conname not in (
      'issued_documents_document_type_check',
      'mggu_issued_documents_type_check'
    ) then
      raise exception 'Unrecognized issued_documents document_type constraint: %. Definition: %',
        c.conname, c.definition;
    end if;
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
