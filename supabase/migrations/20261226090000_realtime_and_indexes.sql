-- Enable Supabase Realtime replication for live feed, DMs, and comments,
-- and add a composite index matching the app's paginated feed query order.
-- Non-breaking: keeps all existing tables and RLS policies intact so
-- guest/demo mode continues working unchanged.

create index if not exists news_cards_created_vscore_idx
  on public.news_cards (created_at desc, v_score desc);

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'news_cards'
    ) then
      alter publication supabase_realtime add table public.news_cards;
    end if;

    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'dm_messages'
    ) then
      alter publication supabase_realtime add table public.dm_messages;
    end if;

    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'card_comments'
    ) then
      alter publication supabase_realtime add table public.card_comments;
    end if;
  end if;
end
$$;
