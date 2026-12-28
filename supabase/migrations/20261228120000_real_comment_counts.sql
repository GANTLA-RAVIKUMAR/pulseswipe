-- Seeded cards carried invented comment_count values (e.g. 1203 with only
-- 2 rows in card_comments). Set every card to its real number; the
-- card_comments_increment_count trigger keeps it correct from here.
update public.news_cards as n
set comment_count = c.total
from (
  select nc.id, count(cc.id)::int as total
  from public.news_cards nc
  left join public.card_comments cc on cc.card_id = nc.id
  group by nc.id
) as c
where c.id = n.id
  and n.comment_count is distinct from c.total;
