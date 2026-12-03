-- Support Slot — 0020: send staff alerts straight away.
--
-- 0018 queued alerts and (where Supabase "database webhooks" are switched on) poked the
-- email sender immediately. Webhooks are off on this project, but the `pg_net` extension
-- can make the same call from the database, so this does that instead. The sender only
-- ever emails alerts that are already queued, so the call carries no secret and no data.
-- If the call fails for any reason the support request or report still goes through;
-- the daily keep-alive retries anything that is still waiting.
--
-- Skipped automatically anywhere `pg_net` is not available (tests, a fresh database).
-- Run after 0001–0019, once.

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net;

    create or replace function public.poke_staff_alert_sender() returns trigger
    language plpgsql security definer set search_path = public, extensions, net, pg_temp as $f$
    begin
      begin
        perform net.http_post(
          url := 'https://bctbiiukydckunfsqjxv.supabase.co/functions/v1/staff-alerts',
          headers := '{"Content-Type": "application/json"}'::jsonb,
          body := '{}'::jsonb,
          timeout_milliseconds := 3000);
      exception when others then
        null;   -- never block a support request because the poke failed
      end;
      return new;
    end;
    $f$;
    revoke all on function public.poke_staff_alert_sender() from public, anon, authenticated;

    drop trigger if exists staff_alerts_poke_ai on public.staff_alerts;
    create trigger staff_alerts_poke_ai after insert on public.staff_alerts
      for each row execute function public.poke_staff_alert_sender();
  end if;
exception when others then
  raise notice 'staff alert poke not created: %', sqlerrm;
end $$;
