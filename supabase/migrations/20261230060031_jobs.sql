-- Job openings: a category whose facts are kept apart, so the app can show
-- them as a table (automation/jobs.py writes them, JobInfo in lib/models.dart
-- reads them).
alter table public.news_cards add column job jsonb;

alter table public.news_cards drop constraint news_cards_category_check;
alter table public.news_cards add constraint news_cards_category_check
  check (category in ('local', 'stock', 'sports', 'movies', 'tech', 'jobs'));

alter table public.news_cards add constraint news_cards_job_check
  check (
    (category = 'jobs') = (job is not null)
    and (job is null or (job ? 'role' and job ? 'last_date' and job ? 'apply_url'))
  );

-- Only the newsroom posts jobs: a made-up opening could cost readers money.
alter policy "news_cards: citizen insert" on public.news_cards
  with check (source_tag = 'User Submitted' and category <> 'jobs' and job is null);
