-- Notifications appear as alerts for every reader, so only the server
-- (service_role) may create or change them. Read state is kept per device.
drop policy if exists "notifications: public insert" on public.notifications;
drop policy if exists "notifications: mark read" on public.notifications;
revoke insert, update on public.notifications from anon, authenticated;
revoke update (is_read) on public.notifications from anon, authenticated;
