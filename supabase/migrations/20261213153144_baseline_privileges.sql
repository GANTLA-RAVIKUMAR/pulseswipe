-- Baseline privileges (set-up-supabase skill, step 5).
-- Closes the default-grant hole BEFORE any table exists: new objects in
-- public no longer auto-grant access to anon/authenticated/service_role.
-- Every later table must grant explicitly in its own migration.
-- Source: secure-supabase-rls/rls-patterns.md ("Rule: no automatic grants").

alter default privileges for role postgres in schema public
  revoke select, insert, update, delete on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke execute on functions from anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke usage, select on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke execute on functions from public;
