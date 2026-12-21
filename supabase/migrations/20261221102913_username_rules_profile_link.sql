-- Real signed-in user profiles + strict username rules.
--
-- Adds to public.profiles (which already has `handle text not null unique`
-- from the original schema):
--   * auth_uid           — links a profile row to Supabase Auth (Google).
--                          NULL for the 100 seeded demo users.
--   * handle_normalized  — lower(handle); unique index makes usernames
--                          case-insensitively unique (@Ravi == @ravi).
--   * handle_changed_at  — server stamp of the last handle change;
--                          the trigger enforces one change per 24 hours.
--
-- A BEFORE UPDATE trigger is the final authority for handle changes:
-- format (3-20 chars, [A-Za-z0-9._&], starts with a letter, no doubled
-- or trailing separators), vulgar-word block, one-change-per-24h, and
-- auth_uid immutability. service_role (automation/admin) bypasses.
--
-- RLS: profiles stay publicly readable (existing policy). Signed-in
-- users may INSERT their own row (auth_uid = (select auth.uid())) and
-- UPDATE only their own row. service_role keeps full access.

-- ---------------------------------------------------------------------------
-- Columns + indexes
-- ---------------------------------------------------------------------------
alter table public.profiles
  add column auth_uid uuid,
  add column handle_normalized text
    generated always as (lower(handle)) stored,
  add column handle_changed_at timestamptz;

create unique index profiles_auth_uid_key
  on public.profiles (auth_uid)
  where auth_uid is not null;

create unique index profiles_handle_normalized_key
  on public.profiles (handle_normalized);

create index profiles_auth_uid_idx
  on public.profiles (auth_uid)
  where auth_uid is not null;

-- Seeded demo rows keep auth_uid NULL (handled by the partial indexes).
-- Backfill nothing else: handle_normalized is generated.

-- Handles are stored WITH the leading '@' (e.g. '@saraverma'), so the
-- format check strips it before validating the username part.
alter table public.profiles
  add constraint profiles_handle_format
    check (
      substr(handle, 2) ~ '^[A-Za-z][A-Za-z0-9._&]{2,19}$'
      and substr(handle, 2) !~ '[._&]{2,}'
      and substr(handle, 2) !~ '[._]$'
      and lower(substr(handle, 2)) not in ('you', 'instanews', 'admin')
    );

-- ---------------------------------------------------------------------------
-- Handle validation trigger
-- ---------------------------------------------------------------------------
create or replace function public.validate_profile_handle()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old_normalized text;
  v_new_normalized text;
  v_stripped       text;
  v_vulgar         text[] := array[
    'fuck','fck','fuxk','fuk','shit','sht','bitch','btch','bastard',
    'asshole','arsehole','dick','dck','pussy','whore','slut','sex',
    'porn','p0rn','nude','boob','tits','penis','vagina','cum','cunt',
    'motherfucker','mfucker','fucker','nigger','nigga','niggr','faggot',
    'retard','idiot','stupid','dumbass','jackass','arse','bloodyhell',
    'chutiya','chut','madarchod','behenchod','bhenchod','randi','gandu',
    'bhosdike','bhosdi','lund','lavde','lauda','sala','kutta','kamina',
    'harami','bastid','bc','mc','bitchass','hoe','thot','rape','rapist',
    'nazi','hitler','terrorist','porno','xxx','adult','escort','onlyfans',
    'suck','blowjob','handjob','jizz','semen','erection','horny','kinky',
    'fetish','bdsm','dildo','vibrator','condom','contraceptive',
    'f4ck','fvck','f_v_c_k','sh1t','b1tch','a55','a55hole','p0rn0',
    's3x','sexy','n1gga','n1gger','b00b','puss1','d1ck','c0ck'
  ];
  v_w text;
begin
  -- Only real end-user updates are policed. Inserts (including the
  -- first row created right after Google sign-in) and service_role
  -- writes (automation/admin) keep working untouched.
  if tg_op = 'INSERT' then
    return new;
  end if;

  -- auth_uid is immutable once linked.
  if new.auth_uid is distinct from old.auth_uid then
    raise exception 'auth_uid cannot be changed' using errcode = '42501';
  end if;

  -- Seeded/demo rows have no auth user; never police them here.
  if old.auth_uid is null then
    return new;
  end if;

  -- Handles are stored with a leading '@'; work on the username part.
  v_old_normalized := lower(substr(old.handle, 2));
  v_new_normalized := lower(substr(new.handle, 2));

  -- Same name (case-only change) is not a username change.
  if v_new_normalized = v_old_normalized then
    new.handle_changed_at := old.handle_changed_at;
    return new;
  end if;

  -- The actual change: stamp it, and enforce one change per 24h.
  if old.handle_changed_at is not null
     and old.handle_changed_at > now() - interval '24 hours' then
    raise exception 'only one username update per day'
      using errcode = 'P0001';
  end if;
  new.handle_changed_at := now();

  -- Format (mirror of the CHECK constraint, with a friendlier error).
  if substr(new.handle, 2) !~ '^[A-Za-z][A-Za-z0-9._&]{2,19}$'
     or substr(new.handle, 2) ~ '[._&]{2,}'
     or substr(new.handle, 2) ~ '[._]$' then
    raise exception 'invalid username format: 3-20 chars, letters/digits/._& only, must start with a letter, no consecutive or trailing symbols'
      using errcode = '22023';
  end if;

  if v_new_normalized in ('you', 'instanews', 'admin') then
    raise exception 'this username is reserved' using errcode = '22023';
  end if;

  -- Vulgar words, with and without separators (catches f.u.c.k etc.).
  v_stripped := regexp_replace(v_new_normalized, '[._&]', '', 'g');
  foreach v_w in array v_vulgar loop
    if v_new_normalized like '%' || v_w || '%'
       or (char_length(v_w) >= 3 and v_stripped like '%' || v_w || '%') then
      raise exception 'username contains a vulgar word' using errcode = '22023';
    end if;
  end loop;

  return new;
end;
$$;

drop trigger if exists profiles_validate_handle on public.profiles;
create trigger profiles_validate_handle
  before update on public.profiles
  for each row execute function public.validate_profile_handle();

-- ---------------------------------------------------------------------------
-- RLS: own-row insert/update for signed-in users (read stays public).
-- ---------------------------------------------------------------------------
revoke insert, update on public.profiles from anon, authenticated;
grant insert, update on public.profiles to authenticated;

drop policy if exists "profiles: own insert" on public.profiles;
create policy "profiles: own insert"
  on public.profiles for insert
  to authenticated
  with check (auth_uid = (select auth.uid()));

drop policy if exists "profiles: own update" on public.profiles;
create policy "profiles: own update"
  on public.profiles for update
  to authenticated
  using (auth_uid = (select auth.uid()))
  with check (auth_uid = (select auth.uid()));

-- The trigger function itself: no direct EXECUTE for API roles.
revoke execute on function public.validate_profile_handle() from public;
revoke execute on function public.validate_profile_handle() from anon, authenticated;
