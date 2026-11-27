-- 003_lock_migration_registry.sql
-- The migration runner creates public.migrations (its registry of applied
-- files and checksums) without row level security, and the schema's default
-- grants give anon and authenticated full access to it. App users must never
-- read or rewrite migration history, so: RLS on, no policies, no grants.
-- The migration runner bypasses RLS and keeps working.

alter table public.migrations enable row level security;

revoke all on public.migrations from anon, authenticated;
