-- Stories in every language of the app, translated once on the server
-- (automation/translate.py) instead of by each reader's phone: the free
-- translation services refuse phones that ask too often.
create table public.card_translations (
  card_id text not null references public.news_cards (id) on delete cascade,
  lang text not null check (lang in ('en', 'te', 'hi', 'ta', 'kn', 'ml', 'mr', 'bn')),
  -- The texts a card shows, in the order of NewsCard.displayTexts.
  texts text[] not null check (cardinality(texts) between 1 and 8),
  created_at timestamptz not null default now(),
  primary key (card_id, lang)
);

alter table public.card_translations enable row level security;
revoke all on public.card_translations from anon, authenticated;
grant select on public.card_translations to anon, authenticated;
grant select, insert, update, delete on public.card_translations to service_role;

-- Only published stories are translated, but one can be taken down later.
create policy "card_translations: of published stories"
  on public.card_translations for select to anon, authenticated
  using (exists (select 1 from public.news_cards c where c.id = card_id and not c.draft));

-- Published stories that still miss a language, newest first. Readers write in
-- any language, so their posts need English too.
create function public.cards_to_translate(p_limit int default 20)
returns table (id text, headline text, summary text, job jsonb, by_reader boolean, missing text[])
language sql stable security definer set search_path = ''
as $$
  select c.id, c.headline, c.summary, c.job, c.source_tag = 'User Submitted', m.langs
  from public.news_cards c
  cross join lateral (
    select array_agg(l order by l) as langs
    from unnest(
      array['te', 'hi', 'ta', 'kn', 'ml', 'mr', 'bn']
        || case when c.source_tag = 'User Submitted' then array['en'] else array[]::text[] end
    ) as l
    where not exists (
      select 1 from public.card_translations t where t.card_id = c.id and t.lang = l
    )
  ) m
  where not c.draft and c.archived_at is null
    and c.created_at > now() - interval '7 days' and m.langs is not null
  order by (c.source_tag = 'User Submitted') desc, c.added_at desc
  limit least(p_limit, 200);
$$;
revoke execute on function public.cards_to_translate(int) from public, anon, authenticated;
grant execute on function public.cards_to_translate(int) to service_role;
