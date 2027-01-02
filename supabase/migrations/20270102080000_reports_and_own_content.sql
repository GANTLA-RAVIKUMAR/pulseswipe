-- Readers can report posts and comments, change and delete their own comments,
-- and delete their own posts.

-- -- Who wrote what ------------------------------------------------------------

alter table public.card_comments
  add column author_id uuid references auth.users (id) on delete set null,
  add column edited_at timestamptz;
create index card_comments_author_idx on public.card_comments (author_id, created_at);

alter table public.news_cards
  add column author_id uuid references auth.users (id) on delete set null;
create index news_cards_author_id_idx on public.news_cards (author_id) where author_id is not null;

update public.news_cards c set author_id = p.auth_uid
  from public.profiles p
  where c.source_tag = 'User Submitted' and p.auth_uid is not null and p.handle = c.author_handle;

-- Guests have no account. A random key kept on their device proves that a
-- comment is theirs; nobody can read this table.
create table public.comment_devices (
  comment_id uuid primary key references public.card_comments (id) on delete cascade,
  device uuid not null,
  created_at timestamptz not null default now()
);
create index comment_devices_device_idx on public.comment_devices (device, created_at);
alter table public.comment_devices enable row level security;
revoke all on public.comment_devices from anon, authenticated;
grant select, insert, update, delete on public.comment_devices to service_role;

-- -- Comments --------------------------------------------------------------------

-- The name always comes from the account, never from the app.
create function public.add_comment(p_card_id text, p_text text, p_device uuid default null)
returns public.card_comments language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_handle text := '@guest';
  v_row public.card_comments;
begin
  if p_text is null or char_length(btrim(p_text)) not between 1 and 500 then
    raise exception 'comment length' using errcode = '22023';
  end if;
  if v_me is not null then
    select handle into v_handle from public.profiles where auth_uid = v_me;
    if not found then raise exception 'no profile' using errcode = '42501'; end if;
    if (select count(*) from public.card_comments
        where author_id = v_me and created_at > now() - interval '1 hour') >= 60 then
      raise exception 'too many comments' using errcode = 'P0001';
    end if;
  else
    if p_device is null then raise exception 'no device' using errcode = '42501'; end if;
    if (select count(*) from public.comment_devices
        where device = p_device and created_at > now() - interval '1 hour') >= 20
       or (select count(*) from public.comment_devices
        where created_at > now() - interval '1 hour') >= 500 then
      raise exception 'too many comments' using errcode = 'P0001';
    end if;
  end if;
  if not exists (select 1 from public.news_cards where id = p_card_id and not draft) then
    raise exception 'no such story' using errcode = '22023';
  end if;
  insert into public.card_comments (card_id, author_handle, author_id, text)
    values (p_card_id, v_handle, v_me, btrim(p_text))
    returning * into v_row;
  if v_me is null then
    insert into public.comment_devices (comment_id, device) values (v_row.id, p_device);
  end if;
  return v_row;
end;
$$;

create function public.owns_comment(p_id uuid, p_device uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.card_comments c
    left join public.comment_devices d on d.comment_id = c.id
    where c.id = p_id
      and (c.author_id = (select auth.uid()) or (c.author_id is null and d.device = p_device))
  );
$$;

create function public.edit_comment(p_id uuid, p_text text, p_device uuid default null)
returns public.card_comments language plpgsql security definer set search_path = ''
as $$
declare v_row public.card_comments;
begin
  if p_text is null or char_length(btrim(p_text)) not between 1 and 500 then
    raise exception 'comment length' using errcode = '22023';
  end if;
  if public.owns_comment(p_id, p_device) is not true then
    raise exception 'not your comment' using errcode = '42501';
  end if;
  update public.card_comments set text = btrim(p_text), edited_at = now()
    where id = p_id returning * into v_row;
  return v_row;
end;
$$;

create function public.delete_comment(p_id uuid, p_device uuid default null)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if public.owns_comment(p_id, p_device) is not true then
    raise exception 'not your comment' using errcode = '42501';
  end if;
  delete from public.card_comments where id = p_id;
end;
$$;

create function public.uncount_deleted_comment()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  update public.news_cards set comment_count = greatest(0, comment_count - 1)
    where id = old.card_id;
  return old;
end;
$$;
create trigger card_comments_decrement_count
  after delete on public.card_comments
  for each row execute function public.uncount_deleted_comment();

-- -- Posts -------------------------------------------------------------------------

create function public.remember_post_author()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  new.author_id := (select auth.uid());
  return new;
end;
$$;
-- submit_post runs as the signed-in reader; the newsroom has no user id.
create trigger news_cards_remember_author
  before insert on public.news_cards
  for each row execute function public.remember_post_author();

create function public.delete_my_post(p_id text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.news_cards
    where id = p_id and source_tag = 'User Submitted' and author_id = (select auth.uid());
  if not found then raise exception 'not your post' using errcode = '42501'; end if;
end;
$$;

-- The photo of a deleted post goes too.
create policy "news-media: own list" on storage.objects for select to authenticated
  using (
    bucket_id = 'news-media' and (storage.foldername(name))[1] = 'posts'
    and (storage.foldername(name))[2] = (select auth.uid())::text
  );
create policy "news-media: own delete" on storage.objects for delete to authenticated
  using (
    bucket_id = 'news-media' and (storage.foldername(name))[1] = 'posts'
    and (storage.foldername(name))[2] = (select auth.uid())::text
  );

-- -- Reports -------------------------------------------------------------------------

create table public.reports (
  id bigint generated always as identity primary key,
  target_type text not null check (target_type in ('post', 'comment')),
  target_id text not null,
  card_id text not null,
  reason text not null check (reason in (
    'false', 'photo', 'abuse', 'adult', 'spam', 'copyright', 'other'
  )),
  details text check (char_length(details) <= 500),
  -- The words as they were: a comment can be changed afterwards.
  content text not null,
  author_handle text not null,
  reporter uuid references auth.users (id) on delete set null,
  device uuid,
  created_at timestamptz not null default now(),
  settled_at timestamptz,
  removed boolean
);
create index reports_open_idx on public.reports (target_type, target_id) where settled_at is null;
create index reports_reporter_idx on public.reports (reporter, created_at);
create index reports_device_idx on public.reports (device, created_at);
alter table public.reports enable row level security;
revoke all on public.reports from anon, authenticated;
grant select, insert, update, delete on public.reports to service_role;

create function public.report_content(
  p_type text, p_id text, p_reason text, p_details text default null, p_device uuid default null
)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_card text;
  v_content text;
  v_author text;
  v_details text := nullif(left(btrim(p_details), 500), '');
begin
  if v_me is null and p_device is null then
    raise exception 'no device' using errcode = '42501';
  end if;
  if p_reason = 'other' and v_details is null then
    raise exception 'say what is wrong' using errcode = '22023';
  end if;
  if p_type = 'post' then
    select id, headline, author_handle into v_card, v_content, v_author
      from public.news_cards where id = p_id and not draft;
  elsif p_type = 'comment' then
    select card_id, text, author_handle into v_card, v_content, v_author
      from public.card_comments where id::text = p_id;
  end if;
  if v_card is null then raise exception 'nothing to report' using errcode = '22023'; end if;
  -- Once per reader and thing; a second report only says the same again.
  if exists (
    select 1 from public.reports
    where target_type = p_type and target_id = p_id
      and (reporter = v_me or (v_me is null and device = p_device))
  ) then
    return;
  end if;
  if (select count(*) from public.reports
      where created_at > now() - interval '1 day'
        and (reporter = v_me or (v_me is null and device = p_device))) >= 20
     or (v_me is null and (select count(*) from public.reports
      where created_at > now() - interval '1 day' and reporter is null) >= 300) then
    raise exception 'too many reports' using errcode = 'P0001';
  end if;
  insert into public.reports
    (target_type, target_id, card_id, reason, details, content, author_handle, reporter, device)
  values
    (p_type, p_id, v_card, p_reason, v_details, v_content, v_author, v_me,
     case when v_me is null then p_device end);
end;
$$;

-- -- Who may call ----------------------------------------------------------------------

revoke execute on function
  public.add_comment(text, text, uuid), public.owns_comment(uuid, uuid),
  public.edit_comment(uuid, text, uuid), public.delete_comment(uuid, uuid),
  public.uncount_deleted_comment(), public.remember_post_author(),
  public.delete_my_post(text), public.report_content(text, text, text, text, uuid)
  from public, anon, authenticated;
grant execute on function
  public.add_comment(text, text, uuid), public.edit_comment(uuid, text, uuid),
  public.delete_comment(uuid, uuid), public.report_content(text, text, text, text, uuid)
  to anon, authenticated;
grant execute on function public.delete_my_post(text) to authenticated;
