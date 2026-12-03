-- Support Slot — 0018: staff alerts and a health check.
--
-- 1. When someone sends a support request or reports something, a row is queued in
--    `staff_alerts`. A small server function (`supabase/functions/staff-alerts`) emails
--    the queue to the owner and marks each one sent, so nothing sits unseen. The queue
--    is private: no signed-in user or visitor can read or change it.
--    On a Supabase project, an insert into the queue also pokes that function straight
--    away (a database webhook); anywhere else (tests, a fresh database) this part is
--    skipped and the daily health ping still drains the queue.
-- 2. `health()`: a cheap "is the database awake?" call. The weekly keep-alive and any
--    uptime monitor use it, which also stops a free Supabase project from pausing.
--
-- Run after 0001–0017, once.

-- 1. The queue ----------------------------------------------------------------
-- table: staff_alerts
create table public.staff_alerts (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('support_request', 'report')),
  ref_id uuid not null,
  summary text not null check (char_length(summary) <= 300),
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  attempts integer not null default 0,
  last_error text
);
create index staff_alerts_unsent_idx on public.staff_alerts (created_at) where sent_at is null;
alter table public.staff_alerts enable row level security;
revoke all on public.staff_alerts from public, anon, authenticated;
create policy "active_session_required" on public.staff_alerts as restrictive for all to authenticated
  using ((select public.session_is_active())) with check ((select public.session_is_active()));

create function public.queue_support_alert() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.staff_alerts (kind, ref_id, summary)
  values ('support_request', new.id, left('Support request (' || new.topic || '): ' || regexp_replace(new.message, '\s+', ' ', 'g'), 300));
  return new;
end;
$$;

create function public.queue_report_alert() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.staff_alerts (kind, ref_id, summary)
  values ('report', new.id, left('Report (' || new.context_type || '): ' || regexp_replace(new.reason, '\s+', ' ', 'g'), 300));
  return new;
end;
$$;

revoke all on function public.queue_support_alert() from public, anon, authenticated;
revoke all on function public.queue_report_alert() from public, anon, authenticated;

create trigger support_requests_alert_ai after insert on public.support_requests
  for each row execute function public.queue_support_alert();
create trigger reports_alert_ai after insert on public.reports
  for each row execute function public.queue_report_alert();

-- The sender (service role only): take a batch, then mark each one sent or failed.
create function public.claim_staff_alerts(p_limit integer default 20)
returns table (id uuid, kind text, ref_id uuid, summary text, created_at timestamptz)
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  return query
  with picked as (
    select a.id from public.staff_alerts a
    where a.sent_at is null and a.attempts < 8
    order by a.created_at
    limit greatest(1, least(coalesce(p_limit, 20), 50))
    for update skip locked
  )
  update public.staff_alerts a set attempts = a.attempts + 1
  from picked where a.id = picked.id
  returning a.id, a.kind, a.ref_id, a.summary, a.created_at;
end;
$$;

create function public.mark_staff_alert(p_id uuid, p_error text default null) returns void
language sql security definer set search_path = public, pg_temp as $$
  update public.staff_alerts
     set sent_at = case when p_error is null then now() else sent_at end,
         last_error = left(p_error, 300)
   where id = p_id;
$$;

revoke all on function public.claim_staff_alerts(integer) from public, anon, authenticated;
revoke all on function public.mark_staff_alert(uuid, text) from public, anon, authenticated;
grant execute on function public.claim_staff_alerts(integer) to service_role;
grant execute on function public.mark_staff_alert(uuid, text) to service_role;

-- On a Supabase project: poke the sender as soon as an alert is queued. The sender only
-- ever sends alerts that are already queued, so the address needs no secret.
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'supabase_functions')
     and exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'supabase_functions' and p.proname = 'http_request') then
    execute $t$
      create trigger staff_alerts_webhook_ai after insert on public.staff_alerts
        for each row execute function supabase_functions.http_request(
          'https://bctbiiukydckunfsqjxv.supabase.co/functions/v1/staff-alerts',
          'POST', '{"Content-Type":"application/json"}', '{}', '3000')
    $t$;
  end if;
exception when others then
  raise notice 'staff alert webhook not created: %', sqlerrm;
end $$;

-- 2. Health -------------------------------------------------------------------
create function public.health() returns jsonb
language sql stable as $$
  select jsonb_build_object('ok', true, 'at', now())
$$;
grant execute on function public.health() to anon, authenticated;
