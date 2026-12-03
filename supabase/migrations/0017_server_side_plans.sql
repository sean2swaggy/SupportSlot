-- Support Slot — 0017: paid plans checked by the database, not just the phone.
--
-- Until now the Team plan and the Gig diary were checked on the device only, so anyone
-- calling the API directly could skip them. This adds:
--   * `entitlements`: which account owns which paid product (written only by the server
--     once Apple's purchase has been verified, never by the app),
--   * `platform_settings.enforce_plans`: the master switch. It is OFF, so nothing changes
--     today. Turn it on once the App Store products and purchase checks are live:
--         update public.platform_settings set enforce_plans = true;
--   * when it is on, the same rules the app already shows are enforced here:
--       - a free promoter may have 1 open listing (Team plan: unlimited),
--       - Team plan: build a team, artist roster, availability requests, request
--         templates, show schedules and schedule templates,
--       - Gig diary: adding a new diary entry.
-- Nothing sold affects booking, ranking or visibility. Artists never pay to apply.
-- Staff can always act (the checks only apply to signed-in app users).
--
-- Run after 0001–0016, once.

-- 1. Settings (one row, internal) ---------------------------------------------
create table public.platform_settings (
  id boolean primary key default true check (id),
  enforce_plans boolean not null default false,
  free_open_listings integer not null default 1 check (free_open_listings between 0 and 100)
);
insert into public.platform_settings default values;
alter table public.platform_settings enable row level security;
revoke all on public.platform_settings from public, anon, authenticated;
create policy "active_session_required" on public.platform_settings as restrictive for all to authenticated
  using ((select public.session_is_active())) with check ((select public.session_is_active()));

-- 2. Entitlements -------------------------------------------------------------
-- table: entitlements
create table public.entitlements (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  product text not null check (product in ('gig_diary', 'team')),
  status text not null default 'active' check (status in ('active', 'expired', 'revoked')),
  original_transaction_id text not null unique,
  expires_at timestamptz,                       -- null = never expires (the diary)
  updated_at timestamptz not null default now()
);
create index entitlements_profile_product_idx on public.entitlements (profile_id, product);

alter table public.entitlements enable row level security;
revoke all on public.entitlements from public, anon, authenticated;
grant select on public.entitlements to authenticated;       -- read your own; no client writes at all
create policy "entitlements: select own" on public.entitlements for select to authenticated
  using (profile_id = (select auth.uid()));
create policy "active_session_required" on public.entitlements as restrictive for all to authenticated
  using ((select public.session_is_active())) with check ((select public.session_is_active()));

-- 3. Helpers ------------------------------------------------------------------
create function public.has_plan(p_profile uuid, p_product text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from public.entitlements e
    where e.profile_id = p_profile and e.product = p_product and e.status = 'active'
      and (e.expires_at is null or e.expires_at > now()))
$$;
revoke all on function public.has_plan(uuid, text) from public, anon, authenticated;

create function public._enforcing_plans() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(
    (select enforce_plans from public.platform_settings)
    and coalesce(auth.role(), '') = 'authenticated'
    and coalesce(current_setting('app.staff_bypass', true), '') <> '1',
    false)
$$;
revoke all on function public._enforcing_plans() from public, anon, authenticated;

-- 4. The server writes entitlements (after verifying Apple's signed purchase) -------
create function public.apply_entitlement(
  p_profile uuid, p_product text, p_original_transaction_id text, p_status text, p_expires_at timestamptz
) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_product not in ('gig_diary', 'team') then raise exception 'entitlement_invalid: unknown product'; end if;
  if p_status not in ('active', 'expired', 'revoked') then raise exception 'entitlement_invalid: unknown status'; end if;
  if coalesce(btrim(p_original_transaction_id), '') = '' then raise exception 'entitlement_invalid: missing transaction id'; end if;
  insert into public.entitlements (profile_id, product, status, original_transaction_id, expires_at, updated_at)
  values (p_profile, p_product, p_status, p_original_transaction_id, p_expires_at, now())
  on conflict (original_transaction_id) do update
    set status = excluded.status, expires_at = excluded.expires_at, updated_at = now()
    where public.entitlements.profile_id = excluded.profile_id;     -- a transaction can't be moved to another account
  if not found then raise exception 'entitlement_invalid: that purchase belongs to another account'; end if;
end;
$$;
revoke all on function public.apply_entitlement(uuid, text, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.apply_entitlement(uuid, text, text, text, timestamptz) to service_role;

-- 5. The checks (do nothing while enforce_plans is off) -----------------------
create function public.guard_listing_plan() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_open integer; v_free integer;
begin
  if not public._enforcing_plans() then return new; end if;
  if new.status <> 'open' or (tg_op = 'UPDATE' and old.status = 'open') then return new; end if;
  select free_open_listings into v_free from public.platform_settings;
  select count(*) into v_open from public.slots s
    where s.promoter_id = new.promoter_id and s.status = 'open' and s.id <> new.id;
  if v_open >= v_free and not public.has_plan(new.promoter_id, 'team') then
    raise exception 'plan_required: free accounts can have % open listing%. The Team plan has no limit.', v_free, case when v_free = 1 then '' else 's' end;
  end if;
  return new;
end;
$$;

create function public.guard_team_plan() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if public._enforcing_plans() and not public.has_plan(new.promoter_id, 'team') then
    raise exception 'plan_required: this is part of the Team plan.';
  end if;
  return new;
end;
$$;

create function public.guard_diary_plan() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if public._enforcing_plans() and not public.has_plan(new.artist_id, 'gig_diary') then
    raise exception 'plan_required: the Gig diary is a one-time purchase.';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_listing_plan() from public, anon, authenticated;
revoke all on function public.guard_team_plan() from public, anon, authenticated;
revoke all on function public.guard_diary_plan() from public, anon, authenticated;

create trigger slots_plan_guard before insert or update of status on public.slots
  for each row execute function public.guard_listing_plan();
create trigger promoter_team_members_plan_guard before insert on public.promoter_team_members
  for each row execute function public.guard_team_plan();
create trigger artist_roster_plan_guard before insert on public.artist_roster
  for each row execute function public.guard_team_plan();
create trigger availability_requests_plan_guard before insert on public.availability_requests
  for each row execute function public.guard_team_plan();
create trigger event_templates_plan_guard before insert on public.event_templates
  for each row execute function public.guard_team_plan();
create trigger schedule_templates_plan_guard before insert on public.schedule_templates
  for each row execute function public.guard_team_plan();
create trigger show_schedules_plan_guard before insert on public.show_schedules
  for each row execute function public.guard_team_plan();
create trigger gig_diary_plan_guard before insert on public.gig_diary_entries
  for each row execute function public.guard_diary_plan();
