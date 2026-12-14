-- MGGU additive registration module migration
-- Adds only new registration module objects. Does not drop or alter existing tables/data.
-- Apply only after taking a database backup and confirming this is the intended MGGU project.

begin;

create table if not exists public.registration_records (
  id uuid primary key default gen_random_uuid(),
  registration_no text not null unique,
  holder_name text not null,
  father_name text,
  mother_name text,
  institution_name text not null,
  course_name text not null,
  roll_no text,
  registration_date date not null,
  valid_from date not null,
  valid_until date not null,
  mobile text,
  status text not null default 'active' check (status in ('active','inactive','expired')),
  created_by uuid references auth.users(id),
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint registration_validity_order check (valid_until >= valid_from)
);

create table if not exists public.registration_renewal_history (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references public.registration_records(id) on delete cascade,
  previous_valid_from date,
  previous_valid_until date,
  new_valid_from date not null,
  new_valid_until date not null,
  changed_by uuid references auth.users(id),
  changed_at timestamptz not null default now()
);

create table if not exists public.registration_certificate_requests (
  id uuid primary key default gen_random_uuid(),
  registration_no text not null,
  student_name text not null,
  roll_no text not null,
  institution_name text not null,
  mobile text not null,
  reason text,
  status text not null default 'pending' check (status in ('pending','reviewed','approved','rejected')),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists registration_records_holder_idx on public.registration_records(holder_name);
create index if not exists registration_records_valid_until_idx on public.registration_records(valid_until);
create index if not exists registration_requests_status_idx on public.registration_certificate_requests(status, created_at desc);

alter table public.registration_records enable row level security;
alter table public.registration_renewal_history enable row level security;
alter table public.registration_certificate_requests enable row level security;

-- Admin-role helper used by the registration module RLS policies.
create or replace function public.mggu_is_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select exists (
    select 1
    from public.profiles p
    where p.user_id = auth.uid()
      and lower(p.role) = 'admin'
  );
$function$;

revoke all on function public.mggu_is_admin() from public;
grant execute on function public.mggu_is_admin() to authenticated;


drop policy if exists mggu_registration_admin_all on public.registration_records;
create policy mggu_registration_admin_all on public.registration_records
for all to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());

drop policy if exists mggu_registration_history_admin_read on public.registration_renewal_history;
create policy mggu_registration_history_admin_read on public.registration_renewal_history
for select to authenticated using (public.mggu_is_admin());

drop policy if exists mggu_registration_requests_public_insert on public.registration_certificate_requests;
create policy mggu_registration_requests_public_insert on public.registration_certificate_requests
for insert to anon, authenticated with check (
  length(trim(registration_no)) between 1 and 80 and
  length(trim(student_name)) between 1 and 160 and
  length(trim(roll_no)) between 1 and 80 and
  length(trim(institution_name)) between 1 and 180 and
  length(trim(mobile)) between 5 and 25
);

drop policy if exists mggu_registration_requests_admin_read on public.registration_certificate_requests;
create policy mggu_registration_requests_admin_read on public.registration_certificate_requests
for select to authenticated using (public.mggu_is_admin());

drop policy if exists mggu_registration_requests_admin_update on public.registration_certificate_requests;
create policy mggu_registration_requests_admin_update on public.registration_certificate_requests
for update to authenticated using (public.mggu_is_admin()) with check (public.mggu_is_admin());

create or replace function public.mggu_log_registration_renewal()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if old.valid_from is distinct from new.valid_from or old.valid_until is distinct from new.valid_until then
    insert into public.registration_renewal_history(
      registration_id, previous_valid_from, previous_valid_until,
      new_valid_from, new_valid_until, changed_by
    ) values (
      new.id, old.valid_from, old.valid_until,
      new.valid_from, new.valid_until, auth.uid()
    );
  end if;
  new.updated_at := now();
  return new;
end;
$function$;

drop trigger if exists mggu_registration_renewal_audit on public.registration_records;
create trigger mggu_registration_renewal_audit
before update on public.registration_records
for each row execute function public.mggu_log_registration_renewal();

create or replace function public.mggu_public_registration_lookup(p_reg_no text)
returns table (
  registration_no text,
  valid_until date,
  status text
)
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select r.registration_no,
         r.valid_until,
         case when r.valid_until < current_date then 'expired' else r.status end
  from public.registration_records r
  where upper(r.registration_no) = upper(trim(p_reg_no))
  limit 1;
$function$;

revoke all on function public.mggu_public_registration_lookup(text) from public;
grant execute on function public.mggu_public_registration_lookup(text) to anon, authenticated;

commit;


-- ============================================================
-- MGGU ADMISSION APPROVAL + STUDENT PROFILE LINKING
-- Additive migration; preserves existing rows and records.
-- ============================================================

create sequence if not exists public.mggu_student_no_seq start with 1;
create sequence if not exists public.mggu_roll_no_seq start with 1;

create or replace function public.mggu_approve_admission(
  p_admission_id uuid,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_admin_id uuid := auth.uid();
  v_admission public.admission_applications%rowtype;
  v_student public.student_profiles%rowtype;
  v_student_no text;
  v_roll_no text;
begin
  if v_admin_id is null or not exists (
    select 1 from public.profiles p
    where p.user_id = v_admin_id and lower(p.role) = 'admin'
  ) then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  select * into v_admission
  from public.admission_applications
  where id = p_admission_id
  for update;

  if not found then raise exception 'Admission application not found'; end if;
  if v_admission.status = 'rejected' then
    raise exception 'A rejected application cannot be approved';
  end if;

  -- Reuse an existing linked student on repeat approval.
  select * into v_student
  from public.student_profiles
  where admission_id = p_admission_id
  limit 1;

  if not found then
    v_student_no := 'MGGU-STU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_student_no_seq')::text, 6, '0');
    v_roll_no := 'MGGU-' || to_char(current_date, 'YYYY') || '-' ||
      lpad(nextval('public.mggu_roll_no_seq')::text, 6, '0');

    insert into public.student_profiles (
      user_id, admission_id, student_no, roll_no, full_name,
      father_name, mother_name, dob, mobile, email, course_id,
      course_name, college_id, academic_status
    ) values (
      v_admission.applicant_user_id, v_admission.id, v_student_no, v_roll_no,
      v_admission.full_name, v_admission.father_name, v_admission.mother_name,
      v_admission.date_of_birth, v_admission.mobile, v_admission.email,
      v_admission.course_id, v_admission.course_name, v_admission.college_id,
      'pending'
    )
    returning * into v_student;
  end if;

  update public.admission_applications
  set status = 'approved',
      admin_note = nullif(trim(coalesce(p_admin_note, '')), ''),
      reviewed_at = now(),
      reviewed_by = v_admin_id
  where id = p_admission_id;

  return jsonb_build_object(
    'success', true,
    'admission_id', p_admission_id,
    'student_profile_id', v_student.id,
    'student_no', v_student.student_no,
    'roll_no', v_student.roll_no,
    'user_linked', v_student.user_id is not null,
    'academic_status', v_student.academic_status
  );
end;
$function$;

revoke all on function public.mggu_approve_admission(uuid, text) from public;
grant execute on function public.mggu_approve_admission(uuid, text) to authenticated;
