-- View counts for news cards (Me page "my posts" stats). The app
-- increments session views locally on top of this base count.

alter table public.news_cards
  add column view_count int not null default 0
  check (view_count >= 0);

comment on column public.news_cards.view_count is
  'Base view count; the app adds session views on top (see AppState.recordView)';
