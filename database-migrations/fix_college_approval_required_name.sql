-- Fix approval of an existing college application.
-- colleges.college_name is NOT NULL in the live schema; populate it from
-- the submitted institution name so approval can create the centre record.
create or replace function public.mggu_approve_college_application(p_application_id uuid, p_admin_note text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'pg_catalog','public'
as $function$
declare
  v_admin uuid := auth.uid();
  v_app public.college_applications%rowtype;
  v_college public.colleges%rowtype;
begin
  if v_admin is null or not exists (
    select 1 from public.profiles p
    where p.user_id=v_admin and lower(p.role)='admin'
  ) then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  select * into v_app from public.college_applications where id=p_application_id for update;
  if not found then raise exception 'College application not found'; end if;
  if v_app.status='rejected' then raise exception 'A rejected application cannot be approved'; end if;
  select * into v_college from public.colleges where application_id=p_application_id limit 1 for update;
  if not found then
    insert into public.colleges (
      college_name,institution_name,institution_type,owner_name,mobile,email,
      address,district_state,application_id,status,approved_at,approved_by
    ) values (
      v_app.institution_name,v_app.institution_name,v_app.institution_type,
      v_app.owner_name,v_app.mobile,v_app.email,v_app.address,
      v_app.district_state,v_app.id,'active',now(),v_admin
    ) returning * into v_college;
  else
    update public.colleges
    set college_name=v_app.institution_name,institution_name=v_app.institution_name,
        status='active',approved_at=now(),approved_by=v_admin,updated_at=now()
    where id=v_college.id returning * into v_college;
  end if;
  update public.college_applications
  set status='approved',admin_note=nullif(trim(coalesce(p_admin_note,'')),''),
      reviewed_at=now(),reviewed_by=v_admin
  where id=p_application_id;
  return jsonb_build_object(
    'success',true,'application_id',p_application_id,'college_id',v_college.id,
    'college_code',v_college.college_code,'status',v_college.status,
    'user_linked',v_college.user_id is not null
  );
end;
$function$;
revoke all on function public.mggu_approve_college_application(uuid,text) from public,anon;
grant execute on function public.mggu_approve_college_application(uuid,text) to authenticated;
