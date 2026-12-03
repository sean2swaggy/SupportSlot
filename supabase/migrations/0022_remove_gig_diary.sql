-- Support Slot — 0022: the Gig diary is gone.
--
-- The artist Gig diary (a paid private log of an artist's own shows, migration 0012) has
-- been dropped from the product. This removes it from the database:
--   * the `gig_diary_entries` table, with its policies, indexes and triggers (any diary
--     entries are deleted with it; the live project held none),
--   * its helper functions,
--   * the diary section of "Download my data",
--   * the `gig_diary` product from `entitlements`: only the Team plan can be recorded now.
-- Nothing else changes. Artists have no paid extras any more.
--
-- Run after 0001–0021, once.

-- 1. "Download my data" no longer mentions the diary ---------------------------
do $$
declare
  v_oid oid;
  v_def text;
  v_old text := $old$'gig_diary', coalesce((select jsonb_agg(to_jsonb(d) order by d.show_date) from public.gig_diary_entries d where d.artist_id = v_uid), '[]'), $old$;
begin
  if (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname = 'export_my_data') <> 1 then
    raise exception 'patch failed: expected exactly one function named export_my_data';
  end if;
  select p.oid into v_oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'export_my_data';
  v_def := pg_get_functiondef(v_oid);
  if position(v_old in v_def) = 0 then
    raise exception 'patch failed: export_my_data does not contain the expected diary text';
  end if;
  execute replace(v_def, v_old, '');
end $$;

-- 2. The table and its helpers -------------------------------------------------
drop table public.gig_diary_entries;
drop function public.gig_diary_limit();
drop function public.guard_diary_plan();

-- 3. Entitlements: the Team plan only ------------------------------------------
delete from public.entitlements where product = 'gig_diary';
alter table public.entitlements drop constraint entitlements_product_check;
alter table public.entitlements add constraint entitlements_product_check check (product = 'team');

create or replace function public.apply_entitlement(
  p_profile uuid, p_product text, p_original_transaction_id text, p_status text, p_expires_at timestamptz
) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_product <> 'team' then raise exception 'entitlement_invalid: unknown product'; end if;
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
