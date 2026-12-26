-- Real-time notifications, DM reaction updates, and profile-to-contacts backfill.
--
-- Non-breaking: keeps guest/demo mode working and preserves existing tables.
-- Fixes:
--   1. DMs to the 100 seeded profiles previously failed FK checks because only
--      8 rows existed in public.contacts. Backfill profiles -> contacts.
--   2. Allow updating dm_messages.reactions so emoji reactions sync live.
--   3. Add public.notifications for a real-time in-app notification inbox
--      (incoming DMs, comments on posts, new stories, reactions).

-- ---------------------------------------------------------------------------
-- 1. Backfill public.profiles into public.contacts (fixes FK on DMs)
-- ---------------------------------------------------------------------------
insert into public.contacts (id, name, handle, color_seed, last_preview, unread)
select
  p.id,
  p.name,
  p.handle,
  abs(length(p.handle)) % 8,
  '',
  0
from public.profiles p
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 2. Allow real-time DM reaction updates (reactions column only)
-- ---------------------------------------------------------------------------
grant update (reactions) on public.dm_messages to anon, authenticated;

drop policy if exists "dm_messages: public react" on public.dm_messages;
create policy "dm_messages: public react"
  on public.dm_messages for update
  to anon, authenticated
  using (true)
  with check (jsonb_typeof(reactions) = 'object');

-- ---------------------------------------------------------------------------
-- 3. public.notifications (real-time inbox)
-- ---------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('dm', 'comment', 'news', 'reaction')),
  title text not null check (char_length(title) between 1 and 140),
  body text not null default '' check (char_length(body) <= 500),
  target_id text,
  actor_handle text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_created_at_idx
  on public.notifications (created_at desc);
create index if not exists notifications_is_read_idx
  on public.notifications (is_read, created_at desc);

alter table public.notifications enable row level security;

revoke all on public.notifications from anon, authenticated;
grant select, insert on public.notifications to anon, authenticated;
grant update (is_read) on public.notifications to anon, authenticated;
grant select, insert, update, delete on public.notifications to service_role;

drop policy if exists "notifications: public read" on public.notifications;
create policy "notifications: public read"
  on public.notifications for select
  to anon, authenticated
  using (true);

drop policy if exists "notifications: public insert" on public.notifications;
create policy "notifications: public insert"
  on public.notifications for insert
  to anon, authenticated
  with check (
    kind in ('dm', 'comment', 'news', 'reaction')
    and char_length(title) between 1 and 140
  );

drop policy if exists "notifications: mark read" on public.notifications;
create policy "notifications: mark read"
  on public.notifications for update
  to anon, authenticated
  using (true)
  with check (is_read in (true, false));

-- ---------------------------------------------------------------------------
-- 4. Enable Realtime replication for public.notifications
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'notifications'
    ) then
      alter publication supabase_realtime add table public.notifications;
    end if;
  end if;
end
$$;
