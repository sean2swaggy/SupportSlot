-- Support Slot — 0021: two tidy-ups the Supabase advisor flagged on 0018/0020.
--
-- 1. `health()` now pins its search path (it only uses built-in functions).
-- 2. `pg_net` was installed in the `public` schema; it belongs in `extensions`.
--    Re-created there. Skipped where `pg_net` is not installed.
--
-- No rows are changed. Run after 0001–0020, once.

alter function public.health() set search_path = pg_catalog;

do $$
begin
  if exists (select 1 from pg_extension e join pg_namespace n on n.oid = e.extnamespace
             where e.extname = 'pg_net' and n.nspname = 'public') then
    drop extension pg_net;
    create extension pg_net with schema extensions;
  end if;
exception when others then
  raise notice 'pg_net not moved: %', sqlerrm;
end $$;
