-- Original article/post URL for automation-published cards, so the
-- app's source page can open the real article (null for seed cards).

alter table public.news_cards
  add column source_url text;

comment on column public.news_cards.source_url is
  'Original article URL from the RSS/Google News source; null for seed cards';
