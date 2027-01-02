-- The app used to insert comments directly, with any name it liked. Now only
-- add_comment does, which takes the name from the account.
drop policy "card_comments: public insert" on public.card_comments;
revoke insert on public.card_comments from anon, authenticated;
