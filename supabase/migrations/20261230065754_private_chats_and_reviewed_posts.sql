-- Private chats between signed-in readers, and readers' posts that wait for
-- the admin. Both replace prototype rules that let anyone read or write.

-- -- Chats ---------------------------------------------------------------------

create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  sender uuid not null default auth.uid() references auth.users (id) on delete cascade,
  recipient uuid not null references auth.users (id) on delete cascade,
  text text check (char_length(text) between 1 and 2000),
  news_id text references public.news_cards (id) on delete set null,
  -- emoji -> ids of the people who reacted with it
  reactions jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check (sender <> recipient)
);

create index chat_messages_sender_idx on public.chat_messages (sender, created_at desc);
create index chat_messages_recipient_idx on public.chat_messages (recipient, created_at desc);
create index chat_messages_news_id_idx on public.chat_messages (news_id) where news_id is not null;

alter table public.chat_messages enable row level security;
revoke all on public.chat_messages from anon, authenticated;
grant select on public.chat_messages to authenticated;
-- The database fills in the sender, the time and the reactions.
grant insert (id, recipient, text, news_id) on public.chat_messages to authenticated;
grant select, insert, update, delete on public.chat_messages to service_role;

create policy "chat_messages: read own"
  on public.chat_messages for select to authenticated
  using ((select auth.uid()) in (sender, recipient));

create policy "chat_messages: send as self"
  on public.chat_messages for insert to authenticated
  with check (
    sender = (select auth.uid())
    and (text is not null or news_id is not null)
    and exists (select 1 from public.profiles p where p.auth_uid = recipient)
  );

create function public.limit_chat_messages()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if (
    select count(*) from public.chat_messages
    where sender = new.sender and created_at > now() - interval '1 minute'
  ) >= 30 then
    raise exception 'too many messages' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke execute on function public.limit_chat_messages() from public, anon, authenticated;
create trigger chat_messages_limit before insert on public.chat_messages
  for each row execute function public.limit_chat_messages();

-- Adds or removes the caller's reaction; only the two people in the chat can.
create function public.react_to_chat_message(p_message uuid, p_emoji text, p_on boolean)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_me text := auth.uid()::text;
  v_all jsonb;
  v_who jsonb;
begin
  if p_emoji not in ('🔥', '😂', '😮') then
    raise exception 'unsupported emoji' using errcode = '22023';
  end if;
  select reactions into v_all from public.chat_messages
    where id = p_message and auth.uid() in (sender, recipient) for update;
  if not found then
    raise exception 'message not found' using errcode = 'P0002';
  end if;
  v_who := coalesce(v_all -> p_emoji, '[]'::jsonb) - v_me;
  if p_on then v_who := v_who || to_jsonb(v_me); end if;
  v_all := case when jsonb_array_length(v_who) = 0 then v_all - p_emoji
                else jsonb_set(v_all, array[p_emoji], v_who) end;
  update public.chat_messages set reactions = v_all where id = p_message;
  return v_all;
end;
$$;
revoke execute on function public.react_to_chat_message(uuid, text, boolean) from public, anon;
grant execute on function public.react_to_chat_message(uuid, text, boolean) to authenticated;

alter publication supabase_realtime add table public.chat_messages;

-- The prototype's chat was one table everybody could read. Its rows stay for
-- the server only.
drop policy "dm_messages: public read" on public.dm_messages;
drop policy "dm_messages: public insert" on public.dm_messages;
drop policy "dm_messages: public react" on public.dm_messages;
revoke all on public.dm_messages from anon, authenticated;
revoke update (reactions) on public.dm_messages from anon, authenticated;
revoke execute on function public.toggle_dm_reaction(text, text, int) from public, anon, authenticated;
alter publication supabase_realtime drop table public.dm_messages;
drop policy "contacts: public read" on public.contacts;
revoke all on public.contacts from anon, authenticated;

-- -- Posts ---------------------------------------------------------------------

-- The only way for a reader to post: signed in, under their own name, as a
-- draft that the admin site publishes or discards.
create function public.submit_post(
  p_headline text, p_summary text, p_category text,
  p_location text default null, p_state text default null, p_image_url text default null
)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_handle text;
  v_name text;
  v_id text := 'user-' || gen_random_uuid();
begin
  select handle, name into v_handle, v_name from public.profiles where auth_uid = v_me;
  if v_me is null or not found then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if p_category is null or p_category not in ('local', 'stock', 'sports', 'movies', 'tech') then
    raise exception 'unknown category' using errcode = '22023';
  end if;
  if p_image_url is not null and not starts_with(
    p_image_url,
    'https://tabbqnjagvddphmlvmut.supabase.co/storage/v1/object/public/news-media/posts/' || v_me || '/'
  ) then
    raise exception 'unknown photo' using errcode = '22023';
  end if;
  if (
    select count(*) from public.news_cards
    where author_handle = v_handle and source_tag = 'User Submitted'
      and added_at > now() - interval '1 day'
  ) >= 10 then
    raise exception 'daily limit reached' using errcode = 'P0001';
  end if;
  insert into public.news_cards
    (id, category, headline, summary, source_tag, author_handle, author_name,
     v_score, tags, location, cover_index, image_url, draft)
  values
    (v_id, p_category, btrim(p_headline), btrim(p_summary), 'User Submitted', v_handle, v_name,
     72, array_remove(array[p_category, lower(left(p_state, 40))], null),
     nullif(left(btrim(p_location), 60), ''), length(p_headline) % 4, p_image_url, true);
  return v_id;
end;
$$;
revoke execute on function public.submit_post(text, text, text, text, text, text) from public, anon;
grant execute on function public.submit_post(text, text, text, text, text, text) to authenticated;

drop policy "news_cards: citizen insert" on public.news_cards;

-- Photos: signed-in readers, each into their own folder.
drop policy "news-media: public upload" on storage.objects;
create policy "news-media: own uploads"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'news-media'
    and (storage.foldername(name))[1] = 'posts'
    and (storage.foldername(name))[2] = (select auth.uid())::text
  );
