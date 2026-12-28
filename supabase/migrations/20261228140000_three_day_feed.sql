-- The feed is now limited by age (3 days, in the app query), so archived_at
-- only marks cards that should not appear anywhere: the built-in samples and
-- repeated copies of one article. Real older news returns to its publisher's
-- profile with its likes and comments.
with ranked as (
  select id,
         row_number() over (
           partition by split_part(source_url, '?', 1)
           order by (archived_at is null) desc, created_at desc
         ) as copy
  from public.news_cards
  where source_url is not null
)
update public.news_cards as n
set archived_at = case when r.copy = 1 then null else coalesce(n.archived_at, now()) end
from ranked as r
where r.id = n.id;

-- Early newsroom photos were loosely matched stock images, often of
-- unrelated people. Subject photos are credited as "(file photo)".
update public.news_cards
set image_url = null, image_credit = null
where source_tag = 'AI Digest'
  and image_url is not null
  and image_credit not like '%(file photo)%';

create index if not exists news_cards_author_created_idx
  on public.news_cards (author_handle, created_at desc);
