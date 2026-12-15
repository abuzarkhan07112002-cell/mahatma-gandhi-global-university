-- HISTORICAL MODULE FILE — DO NOT RUN SEPARATELY.
-- Its contents are incorporated into MGGU_MASTER_SUPABASE_MIGRATION.sql.
-- Run only the single reviewed master migration after backup and schema confirmation.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'mggu-student-photos',
  'mggu-student-photos',
  false,
  3145728,
  array['image/jpeg','image/png','image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = 3145728,
    allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "MGGU students read own photo" on storage.objects;
create policy "MGGU students read own photo"
on storage.objects for select to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "MGGU students upload own photo" on storage.objects;
create policy "MGGU students upload own photo"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "MGGU students update own photo" on storage.objects;
create policy "MGGU students update own photo"
on storage.objects for update to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "MGGU students delete own photo" on storage.objects;
create policy "MGGU students delete own photo"
on storage.objects for delete to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

commit;
