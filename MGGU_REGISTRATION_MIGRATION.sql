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
