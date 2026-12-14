-- Post News photo uploads: public-read storage bucket for card photos.
-- Prototype policies: anyone may upload into news-media/ (tighten to
-- per-user folders under authenticated when accounts ship).

insert into storage.buckets (id, name, public)
values ('news-media', 'news-media', true)
on conflict (id) do nothing;

create policy "news-media: public read"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'news-media');

create policy "news-media: public upload"
  on storage.objects for insert
  to anon, authenticated
  with check (bucket_id = 'news-media');
