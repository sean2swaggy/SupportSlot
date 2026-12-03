-- Support Slot — 0019: more rate limits, and a nightly clean-up.
--
-- 1. Limits that stop a script (or a stuck app) flooding the database. Honest use is
--    far below every limit. (Reports already have their own daily limit and
--    de-duplication in `submit_report`, and listings an hourly one in `slots_guard`;
--    these add the missing day-long limit and cover the rest.) They apply to signed-in app users only; staff and the
--    server are never limited. A limit that trips says "rate_limited: …", which the
--    app already turns into a friendly message.
--      messages            30 a minute, 500 a day
--      new listings        20 a day
--      gig diary entries   100 a day
--      artist roster adds  200 a day
--      availability asks   30 a day
-- 2. `purge_stale_data()`: removes old rate-limit counters, sent staff alerts older than
--    90 days, and read notifications older than 180 days. Nothing a person owns
--    (listings, applications, bookings, messages) is ever touched. If the project has
--    the pg_cron extension, it runs every night at 03:17; otherwise call it by hand.
--
-- Run after 0001–0018, once.

-- 1. Limits -------------------------------------------------------------------
create function public.enforce_rate_limit() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid();
  v_name text := tg_argv[0];
  v_limit integer := tg_argv[1]::integer;
  v_window integer := tg_argv[2]::integer;
begin
  if coalesce(auth.role(), '') <> 'authenticated' or v_uid is null
     or coalesce(current_setting('app.staff_bypass', true), '') = '1' then
    return new;
  end if;
  if not public.rate_limit_hit(v_name || ':' || v_uid::text, v_limit, v_window) then
    raise exception 'rate_limited: you''re doing that too quickly, please wait a moment and try again';
  end if;
  return new;
end;
$$;
revoke all on function public.enforce_rate_limit() from public, anon, authenticated;

create trigger messages_rate_minute_bi before insert on public.messages
  for each row execute function public.enforce_rate_limit('msg-min', '30', '60');
create trigger messages_rate_day_bi before insert on public.messages
  for each row execute function public.enforce_rate_limit('msg-day', '500', '86400');
create trigger slots_rate_bi before insert on public.slots
  for each row execute function public.enforce_rate_limit('new-listing', '20', '86400');
create trigger gig_diary_rate_bi before insert on public.gig_diary_entries
  for each row execute function public.enforce_rate_limit('diary', '100', '86400');
create trigger artist_roster_rate_bi before insert on public.artist_roster
  for each row execute function public.enforce_rate_limit('roster', '200', '86400');
create trigger availability_requests_rate_bi before insert on public.availability_requests
  for each row execute function public.enforce_rate_limit('availability', '30', '86400');

-- 2. Clean-up -----------------------------------------------------------------
create function public.purge_stale_data() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare a integer; b integer; c integer;
begin
  delete from public.rate_limits where window_start < now() - interval '2 days';
  get diagnostics a = row_count;
  delete from public.staff_alerts where sent_at is not null and sent_at < now() - interval '90 days';
  get diagnostics b = row_count;
  delete from public.notifications where read and created_at < now() - interval '180 days';
  get diagnostics c = row_count;
  return jsonb_build_object('rate_limits', a, 'staff_alerts', b, 'notifications', c);
end;
$$;
revoke all on function public.purge_stale_data() from public, anon, authenticated;
grant execute on function public.purge_stale_data() to service_role;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('purge-stale-data', '17 3 * * *', 'select public.purge_stale_data()');
  end if;
exception when others then
  raise notice 'nightly clean-up not scheduled (pg_cron unavailable): %', sqlerrm;
end $$;
