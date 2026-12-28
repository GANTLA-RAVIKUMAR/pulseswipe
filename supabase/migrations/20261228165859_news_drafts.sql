-- News fetched by hand on the admin site waits as a draft until it is
-- published there. Readers cannot see drafts, whatever their app asks for.
alter table public.news_cards add column draft boolean not null default false;

create index news_cards_drafts_idx on public.news_cards (added_at desc) where draft;

alter policy "news_cards: public read" on public.news_cards using (not draft);
