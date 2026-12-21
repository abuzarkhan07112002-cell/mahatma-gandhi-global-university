-- Restrict CMS settings to the operations used by the public site and admin editor.
-- Preserve the existing singleton row and all settings JSON.
revoke all privileges on table public.site_settings from anon;
revoke all privileges on table public.site_settings from authenticated;
grant select on table public.site_settings to anon;
grant select, update on table public.site_settings to authenticated;
