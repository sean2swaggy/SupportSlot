-- Support Slot — 0016: two performance fixes from the Supabase advisor (10–16 Nov 2026).
--
-- 1. Row-level-security policies that call auth.uid() / auth.role() directly make
--    Postgres re-run that call for every row. Wrapping it as (select auth.uid()) lets
--    Postgres run it once per query. Every policy that still calls them bare is rewritten
--    here; WHAT each policy allows is unchanged, only how it is written. Policies that
--    already use the wrapped form (and the "who may act for this promoter" helpers)
--    are left alone.
-- 2. Three foreign keys on staff tables had no index (admin_audit_log.actor_id,
--    reports.reviewed_by, support_requests.handled_by).
--
-- No rows are changed. Run after 0001–0015, once.

-- 1. ---------------------------------------------------------------------------
create function pg_temp.wrap_auth(t text) returns text language sql immutable as $f$
  select replace(replace(replace(replace(replace(replace(t,
    '( SELECT auth.uid() AS uid)',   '@@UID@@'),
    '( SELECT auth.role() AS role)', '@@ROLE@@'),
    'auth.uid()',  '( SELECT auth.uid() AS uid)'),
    'auth.role()', '( SELECT auth.role() AS role)'),
    '@@UID@@',  '( SELECT auth.uid() AS uid)'),
    '@@ROLE@@', '( SELECT auth.role() AS role)')
$f$;

do $$
declare
  p record;
  stmt text;
begin
  for p in
    select tablename, policyname, qual, with_check
    from pg_policies
    where schemaname = 'public'
      and (coalesce(qual, '') ~ 'auth\.(uid|role)\(\)' or coalesce(with_check, '') ~ 'auth\.(uid|role)\(\)')
  loop
    stmt := format('alter policy %I on public.%I', p.policyname, p.tablename);
    if p.qual is not null then
      stmt := stmt || ' using (' || pg_temp.wrap_auth(p.qual) || ')';
    end if;
    if p.with_check is not null then
      stmt := stmt || ' with check (' || pg_temp.wrap_auth(p.with_check) || ')';
    end if;
    execute stmt;
  end loop;
end $$;

-- 2. ---------------------------------------------------------------------------
create index if not exists admin_audit_log_actor_id_idx on public.admin_audit_log (actor_id);
create index if not exists reports_reviewed_by_idx on public.reports (reviewed_by);
create index if not exists support_requests_handled_by_idx on public.support_requests (handled_by);
