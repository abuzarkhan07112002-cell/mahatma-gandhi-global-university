-- MGGV: allow administrators to create short-lived signed URLs for student photos.
-- The bucket remains private. Students retain access only to their own photo path.
-- Admin access is limited to accounts whose public.profiles role is 'admin'.
-- Applied and verified against Supabase project azefzfmhnjhxigwltgjc on 2026-12-23.
drop policy if exists "MGGV admins read student photos" on storage.objects;
create policy "MGGV admins read student photos"
on storage.objects for select to authenticated
using (
  bucket_id = 'mggu-student-photos'
  and public.mggu_is_admin()
);
