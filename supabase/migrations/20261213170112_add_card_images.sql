-- Card images: openly licensed stock photos (Openverse) fetched by the
-- daily newsroom automation. Nullable: older cards keep the gradient
-- cover fallback in the app when image_url is null.

alter table public.news_cards
  add column image_url text,
  add column image_credit text;

comment on column public.news_cards.image_url is
  'Openverse/CC image URL (automation-fetched); null = gradient cover';
comment on column public.news_cards.image_credit is
  'Attribution shown on the card, e.g. title by creator (license) via Openverse';
