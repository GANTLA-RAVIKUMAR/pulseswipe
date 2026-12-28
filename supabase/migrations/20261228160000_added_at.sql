-- When a card entered the database (created_at is the publisher's time).
-- The hourly newsroom reads it to see whether this hour is already done.
alter table public.news_cards
  add column if not exists added_at timestamptz not null default now();
create index if not exists news_cards_added_idx on public.news_cards (added_at desc);
