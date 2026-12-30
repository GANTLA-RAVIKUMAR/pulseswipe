-- Accounts with a username and password (supabase/functions/accounts).

-- When accounts were created, to slow down mass sign-ups. The address is a
-- keyed hash, not the reader's IP.
create table public.account_signups (
  id bigint generated always as identity primary key,
  address text not null,
  at timestamptz not null default now()
);
create index account_signups_at_idx on public.account_signups (at);
alter table public.account_signups enable row level security;
revoke all on public.account_signups from anon, authenticated;
grant select, insert, delete on public.account_signups to service_role;

-- The made-up address a username signs in with. Null for unknown names and
-- for Google accounts, whose real address must never be handed out.
create function public.login_id(p_username text)
returns text language sql stable security definer set search_path = ''
as $$
  select u.email
  from public.profiles p
  join auth.users u on u.id = p.auth_uid
  where p.handle_normalized = '@' || lower(ltrim(btrim(p_username), '@'))
    and u.email like '%@users.instanews.live';
$$;
revoke execute on function public.login_id(text) from public;
grant execute on function public.login_id(text) to anon, authenticated;
