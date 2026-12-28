-- Admin site (admin.instanews.live) and phone notifications.
-- Every table here is reachable only by the newsroom-admin Edge Function
-- (service_role): RLS is on and there are no policies.

create table public.push_subscriptions (
  endpoint text primary key,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now()
);
alter table public.push_subscriptions enable row level security;
revoke all on public.push_subscriptions from anon, authenticated;
grant select, insert, update, delete on public.push_subscriptions to service_role;

create table public.admin_login_failures (
  id bigint generated always as identity primary key,
  ip text not null,
  at timestamptz not null default now()
);
create index admin_login_failures_at_idx on public.admin_login_failures (at desc);
alter table public.admin_login_failures enable row level security;
revoke all on public.admin_login_failures from anon, authenticated;
grant select, insert, delete on public.admin_login_failures to service_role;

-- One row: when the newsroom was last started, by hand or by the timer.
create table public.newsroom_runs_state (
  only_row boolean primary key default true check (only_row),
  last_started_at timestamptz,
  last_trigger text check (last_trigger in ('manual', 'auto'))
);
insert into public.newsroom_runs_state default values;
alter table public.newsroom_runs_state enable row level security;
revoke all on public.newsroom_runs_state from anon, authenticated;
grant select, update on public.newsroom_runs_state to service_role;

-- The next automatic update is one hour after whatever happened last: a run
-- started by hand, by the timer, or stories that arrived any other way.
create view public.newsroom_state with (security_invoker = true) as
select
  s.last_started_at,
  s.last_trigger,
  greatest(
    s.last_started_at,
    (select max(c.added_at) from public.news_cards c where c.id like 'auto-%')
  ) + interval '60 minutes' as next_due_at
from public.newsroom_runs_state s;
revoke all on public.newsroom_state from anon, authenticated;
grant select on public.newsroom_state to service_role;

-- True for exactly one caller: a click and the timer never start two runs.
create function public.claim_newsroom_run(p_trigger text)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
begin
  update public.newsroom_runs_state
  set last_started_at = now(), last_trigger = p_trigger
  where only_row
    and (last_started_at is null or last_started_at < now() - interval '2 minutes');
  return found;
end;
$$;
revoke execute on function public.claim_newsroom_run(text) from public, anon, authenticated;
grant execute on function public.claim_newsroom_run(text) to service_role;

-- -- The timer ---------------------------------------------------------------

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Shared secret between the timer and the function; it never leaves Vault
-- except in the timer's own request.
select vault.create_secret(
  replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  'newsroom_cron_secret'
);

create function public.is_newsroom_cron_secret(p_secret text)
returns boolean
language sql
stable
security definer -- service_role cannot read Vault through the API
set search_path = ''
as $$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'newsroom_cron_secret' and decrypted_secret = p_secret
  );
$$;
revoke execute on function public.is_newsroom_cron_secret(text) from public, anon, authenticated;
grant execute on function public.is_newsroom_cron_secret(text) to service_role;

-- Checked every minute; calls the function only when an hour has passed.
select cron.schedule(
  'newsroom-hourly',
  '* * * * *',
  $$
  select net.http_post(
    url := 'https://tabbqnjagvddphmlvmut.supabase.co/functions/v1/newsroom-admin',
    headers := jsonb_build_object(
      'content-type', 'application/json',
      'x-cron-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'newsroom_cron_secret')
    ),
    body := '{"action":"tick"}'::jsonb,
    timeout_milliseconds := 20000
  )
  from public.newsroom_state
  where next_due_at is null or next_due_at <= now();
  $$
);

select cron.schedule(
  'admin-login-failures-cleanup',
  '23 3 * * *',
  $$delete from public.admin_login_failures where at < now() - interval '2 days'$$
);
