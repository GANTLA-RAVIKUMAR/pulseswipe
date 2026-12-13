-- PulseSwipe schema (set-up-supabase + supabase-postgres-best-practices).
-- Plain imperative migration (the project workflow). Rules applied:
--   * RLS enabled on every table in the exposed `public` schema.
--   * Explicit GRANTs per table/operation (no auto-exposed tables — new
--     Supabase projects default to opt-in Data API exposure).
--   * One policy per operation, scoped with TO anon/authenticated
--     (never auth.role(), never bare auth.uid()).
--   * Indexes on FK/policy-filter columns and on the feed query path
--     (category, v_score desc).
-- Prototype note: public-read + insert policies with (true) are a
-- deliberate throwaway-prototype deviation for demo data. Tighten to
-- per-user policies (TO authenticated + (select auth.uid()) = user_id)
-- when real accounts ship. The admin/server pipeline uses service_role.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- news_cards: one published short-news card.
-- ---------------------------------------------------------------------------
create table public.news_cards (
  id text primary key,
  category text not null
    check (category in ('local', 'stock', 'sports', 'movies', 'tech')),
  headline text not null check (char_length(headline) between 1 and 120),
  summary text not null check (char_length(summary) between 20 and 2000),
  source_tag text not null,
  author_handle text not null,
  author_name text not null,
  time_label text not null default 'now',
  v_score numeric not null default 50 check (v_score >= 0 and v_score <= 100),
  tags text[] not null default '{}',
  location text,
  shared_by_handle text,
  like_count int not null default 0 check (like_count >= 0),
  comment_count int not null default 0 check (comment_count >= 0),
  share_count int not null default 0 check (share_count >= 0),
  cover_index int not null default 0,
  created_at timestamptz not null default now()
);

create index news_cards_category_vscore_idx
  on public.news_cards (category, v_score desc);
create index news_cards_vscore_idx
  on public.news_cards (v_score desc);
create index news_cards_tags_gin_idx
  on public.news_cards using gin (tags);

-- ---------------------------------------------------------------------------
-- contacts: demo social graph (people you can DM / share cards with).
-- ---------------------------------------------------------------------------
create table public.contacts (
  id text primary key,
  name text not null,
  handle text not null unique,
  color_seed int not null default 0,
  last_preview text not null default '',
  unread int not null default 0 check (unread >= 0),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- card_comments: comments attached to a news card.
-- ---------------------------------------------------------------------------
create table public.card_comments (
  id uuid primary key default gen_random_uuid(),
  card_id text not null references public.news_cards (id) on delete cascade,
  author_handle text not null,
  text text not null check (char_length(text) between 1 and 500),
  time_label text not null default 'now',
  created_at timestamptz not null default now()
);

create index card_comments_card_id_idx
  on public.card_comments (card_id, created_at);

-- ---------------------------------------------------------------------------
-- dm_messages: direct messages; news_id marks a shared news card.
-- ---------------------------------------------------------------------------
create table public.dm_messages (
  id text primary key,
  contact_id text not null references public.contacts (id) on delete cascade,
  from_me boolean not null,
  text text check (text is null or char_length(text) between 1 and 2000),
  news_id text references public.news_cards (id) on delete set null,
  reactions jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index dm_messages_contact_created_idx
  on public.dm_messages (contact_id, created_at);
create index dm_messages_news_id_idx
  on public.dm_messages (news_id);

-- ---------------------------------------------------------------------------
-- user_interactions: weighted engagement log for the ranking engine.
-- ---------------------------------------------------------------------------
create table public.user_interactions (
  id uuid primary key default gen_random_uuid(),
  card_id text not null references public.news_cards (id) on delete cascade,
  action text not null
    check (action in ('like', 'save', 'share', 'comment', 'dislike')),
  weight numeric not null,
  created_at timestamptz not null default now()
);

create index user_interactions_card_id_idx
  on public.user_interactions (card_id, created_at);

-- ---------------------------------------------------------------------------
-- RLS + grants + policies (same migration as the tables, per skill rules).
-- ---------------------------------------------------------------------------
alter table public.news_cards enable row level security;
alter table public.contacts enable row level security;
alter table public.card_comments enable row level security;
alter table public.dm_messages enable row level security;
alter table public.user_interactions enable row level security;

revoke all on public.news_cards from anon, authenticated;
revoke all on public.contacts from anon, authenticated;
revoke all on public.card_comments from anon, authenticated;
revoke all on public.dm_messages from anon, authenticated;
revoke all on public.user_interactions from anon, authenticated;

-- Public demo data: anyone with the publishable key may read cards/contacts.
grant select on public.news_cards to anon, authenticated;
grant select on public.contacts to anon, authenticated;
grant select, insert on public.card_comments to anon, authenticated;
grant select, insert on public.dm_messages to anon, authenticated;
grant select, insert on public.user_interactions to anon, authenticated;

-- The server/pipeline (secret key) bypasses RLS but still needs grants.
grant select, insert, update, delete on public.news_cards to service_role;
grant select, insert, update, delete on public.contacts to service_role;
grant select, insert, update, delete on public.card_comments to service_role;
grant select, insert, update, delete on public.dm_messages to service_role;
grant select, insert, update, delete on public.user_interactions to service_role;

-- One policy per operation, scoped with TO.
create policy "news_cards: public read"
  on public.news_cards for select
  to anon, authenticated
  using (true);

-- App users may only publish citizen posts; the AI pipeline (service_role)
-- publishes every source_tag. This stops anon clients forging
-- 'Trending on X' / 'AI Digest' cards.
create policy "news_cards: citizen insert"
  on public.news_cards for insert
  to anon, authenticated
  with check (source_tag = 'User Submitted');

create policy "contacts: public read"
  on public.contacts for select
  to anon, authenticated
  using (true);

create policy "card_comments: public read"
  on public.card_comments for select
  to anon, authenticated
  using (true);

create policy "card_comments: public insert"
  on public.card_comments for insert
  to anon, authenticated
  with check (char_length(text) between 1 and 500);

create policy "dm_messages: public read"
  on public.dm_messages for select
  to anon, authenticated
  using (true);

create policy "dm_messages: public insert"
  on public.dm_messages for insert
  to anon, authenticated
  with check (text is null or char_length(text) between 1 and 2000);

create policy "user_interactions: public read"
  on public.user_interactions for select
  to anon, authenticated
  using (true);

create policy "user_interactions: public insert"
  on public.user_interactions for insert
  to anon, authenticated
  with check (action in ('like', 'save', 'share', 'comment', 'dislike'));

-- ---------------------------------------------------------------------------
-- profiles: app users (100 dummy Indian users seeded for the prototype —
-- see tool/gen_dummy_data.py). favorite_categories drives personalization
-- seeds; uploads appear as news_cards with author_handle = their handle.
-- ---------------------------------------------------------------------------
create table public.profiles (
  id text primary key,
  name text not null,
  handle text not null unique,
  city text,
  favorite_categories text[] not null default '{}',
  created_at timestamptz not null default now()
);

create index profiles_handle_idx on public.profiles (handle);

alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to anon, authenticated;
grant select, insert, update, delete on public.profiles to service_role;

create policy "profiles: public read"
  on public.profiles for select
  to anon, authenticated
  using (true);
