-- Applied to the existing MGGV Supabase project.
-- Prevents a reviewed college application from switching between terminal
-- decisions (approved/rejected) after an administrator has finalized it.
create or replace function public.mggu_guard_college_application_final_decision()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  if old.status in ('approved', 'rejected')
     and new.status is distinct from old.status then
    raise exception 'A final college application decision cannot be changed'
      using errcode = '55000';
  end if;
  return new;
end;
$$;

revoke all on function public.mggu_guard_college_application_final_decision() from public, anon, authenticated;

drop trigger if exists mggu_college_application_final_decision_guard on public.college_applications;
create trigger mggu_college_application_final_decision_guard
before update of status on public.college_applications
for each row
execute function public.mggu_guard_college_application_final_decision();
