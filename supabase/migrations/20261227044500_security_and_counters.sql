-- Security hardening, atomic counters, and storage limits.
--
-- Non-breaking: keeps guest/demo flows working while fixing concrete
-- bugs found in the full-stack audit:
--   1. Profile handle validation now runs on INSERT for signed-in users
--      (auth_uid is not null), closing the vulgar-word signup bypass.
--   2. Storage bucket `news-media` enforces a 5 MB max file size and
--      image-only MIME types.
--   3. Trigger keeps `news_cards.comment_count` accurate on comment insert.
--   4. Atomic RPC `toggle_dm_reaction` eliminates reaction overwrite races.
--   5. Atomic RPC `increment_card_metric` persists like/unlike/view/share
--      counters on `public.news_cards`.
--   6. Partial index on `news_cards(source_url)` speeds dedupe queries.
--
-- Note on multi-user privacy: when the app transitions from public demo
-- mode to mandatory login, scope `dm_messages`, `notifications`, and
-- `news_cards` citizen writes to `TO authenticated` with `(select auth.uid())`
-- sender/recipient ownership columns.

-- ---------------------------------------------------------------------------
-- 1. Enforce username rules (including vulgar block) on INSERT for real users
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
  -- Seeded demo rows have no auth user; never police them here.
  if tg_op = 'INSERT' and new.auth_uid is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.auth_uid is null then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    -- auth_uid is immutable once linked.
    if new.auth_uid is distinct from old.auth_uid then
      raise exception 'auth_uid cannot be changed' using errcode = '42501';
    end if;

    v_old_normalized := lower(substr(old.handle, 2));
    v_new_normalized := lower(substr(new.handle, 2));

    -- Same name (case-only change) is not a username change.
    if v_new_normalized = v_old_normalized then
      new.handle_changed_at := old.handle_changed_at;
      return new;
    end if;

    -- Actual rename: enforce one change per 24h.
    if old.handle_changed_at is not null
       and old.handle_changed_at > now() - interval '24 hours' then
      raise exception 'only one username update per day'
        using errcode = 'P0001';
    end if;
    new.handle_changed_at := now();
  else
    v_new_normalized := lower(substr(new.handle, 2));
  end if;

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
  before insert or update on public.profiles
  for each row execute function public.validate_profile_handle();

revoke execute on function public.validate_profile_handle() from public;
revoke execute on function public.validate_profile_handle() from anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Storage bucket limits for `news-media` (5 MB, images only)
-- ---------------------------------------------------------------------------
update storage.buckets
set
  file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
where id = 'news-media';

-- ---------------------------------------------------------------------------
-- 3. Partial index on source_url for fast newsroom deduplication
-- ---------------------------------------------------------------------------
create index if not exists news_cards_source_url_idx
  on public.news_cards (source_url)
  where source_url is not null;

-- ---------------------------------------------------------------------------
-- 4. Keep news_cards.comment_count synced on comment insert
-- ---------------------------------------------------------------------------
create or replace function public.sync_news_card_comment_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.news_cards
  set comment_count = comment_count + 1
  where id = new.card_id;
  return new;
end;
$$;

drop trigger if exists card_comments_increment_count on public.card_comments;
create trigger card_comments_increment_count
  after insert on public.card_comments
  for each row execute function public.sync_news_card_comment_count();

revoke execute on function public.sync_news_card_comment_count() from public;
revoke execute on function public.sync_news_card_comment_count() from anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Atomic DM emoji reaction RPC (avoids lost-update races)
-- ---------------------------------------------------------------------------
create or replace function public.toggle_dm_reaction(
  p_message_id text,
  p_emoji text,
  p_delta int
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reactions jsonb;
  v_current   int;
  v_next      int;
begin
  if p_emoji not in ('🔥', '😂', '😮') then
    raise exception 'unsupported emoji' using errcode = '22023';
  end if;
  if p_delta not in (-1, 1) then
    raise exception 'invalid delta' using errcode = '22023';
  end if;

  select coalesce(reactions, '{}'::jsonb)
  into v_reactions
  from public.dm_messages
  where id = p_message_id
  for update;

  if not found then
    return '{}'::jsonb;
  end if;

  v_current := coalesce((v_reactions ->> p_emoji)::int, 0);
  v_next := greatest(0, v_current + p_delta);

  if v_next = 0 then
    v_reactions := v_reactions - p_emoji;
  else
    v_reactions := jsonb_set(v_reactions, array[p_emoji], to_jsonb(v_next), true);
  end if;

  update public.dm_messages
  set reactions = v_reactions
  where id = p_message_id;

  return v_reactions;
end;
$$;

revoke execute on function public.toggle_dm_reaction(text, text, int) from public;
grant execute on function public.toggle_dm_reaction(text, text, int) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- 6. Atomic news_cards engagement metric RPC (like/unlike/view/share)
-- ---------------------------------------------------------------------------
create or replace function public.increment_card_metric(
  p_card_id text,
  p_metric text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_metric = 'like' then
    update public.news_cards set like_count = like_count + 1 where id = p_card_id;
  elsif p_metric = 'unlike' then
    update public.news_cards set like_count = greatest(0, like_count - 1) where id = p_card_id;
  elsif p_metric = 'view' then
    update public.news_cards set view_count = view_count + 1 where id = p_card_id;
  elsif p_metric = 'share' then
    update public.news_cards set share_count = share_count + 1 where id = p_card_id;
  else
    raise exception 'unsupported metric' using errcode = '22023';
  end if;
end;
$$;

revoke execute on function public.increment_card_metric(text, text) from public;
grant execute on function public.increment_card_metric(text, text) to anon, authenticated;
