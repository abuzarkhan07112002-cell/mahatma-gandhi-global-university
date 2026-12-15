-- HISTORICAL MODULE FILE — DO NOT RUN SEPARATELY.
-- Its contents are incorporated into MGGU_MASTER_SUPABASE_MIGRATION.sql.
-- Run only the single reviewed master migration after backup and schema confirmation.

begin;

create or replace function public.mggu_is_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1 from public.profiles p
    where p.user_id = auth.uid() and lower(p.role) = 'admin'
  );
$$;
revoke all on function public.mggu_is_admin() from public;
grant execute on function public.mggu_is_admin() to authenticated;

create table if not exists public.student_document_requests (
  id uuid primary key default gen_random_uuid(),
  student_profile_id uuid not null references public.student_profiles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  student_no text,
  roll_no text,
  student_name text not null,
  document_type text not null check (document_type in ('ID Card','Marksheet','Diploma / Certificate','Registration Certificate')),
  purpose text,
  status text not null default 'pending' check (status in ('pending','approved','rejected','completed')),
  admin_note text,
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

create index if not exists student_document_requests_user_idx
  on public.student_document_requests(user_id, requested_at desc);
create index if not exists student_document_requests_status_idx
  on public.student_document_requests(status, requested_at desc);

alter table public.student_document_requests enable row level security;

drop policy if exists mggu_document_requests_student_read on public.student_document_requests;
create policy mggu_document_requests_student_read
on public.student_document_requests for select to authenticated
using (user_id = auth.uid() or public.mggu_is_admin());

drop policy if exists mggu_document_requests_student_insert on public.student_document_requests;
create policy mggu_document_requests_student_insert
on public.student_document_requests for insert to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1 from public.student_profiles s
    where s.id = student_profile_id and s.user_id = auth.uid()
  )
  and status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
);

drop policy if exists mggu_document_requests_admin_update on public.student_document_requests;
create policy mggu_document_requests_admin_update
on public.student_document_requests for update to authenticated
using (public.mggu_is_admin())
with check (public.mggu_is_admin());

grant select, insert on public.student_document_requests to authenticated;
grant update (status, admin_note, reviewed_at, reviewed_by)
on public.student_document_requests to authenticated;

commit;
