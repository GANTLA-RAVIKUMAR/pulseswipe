-- Old stories leave the feed without being deleted: the app only loads
-- cards where archived_at is null. The newsroom archives stories after 48h.
alter table public.news_cards add column if not exists archived_at timestamptz;

create index if not exists news_cards_active_created_idx
  on public.news_cards (created_at desc, v_score desc)
  where archived_at is null;

-- The built-in sample cards (and unsourced first test runs) are not real news.
update public.news_cards
set archived_at = now()
where archived_at is null
  and source_url is null
  and created_at < '2026-12-15T00:00:00Z';
