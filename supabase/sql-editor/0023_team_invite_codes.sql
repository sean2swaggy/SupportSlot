-- Support Slot — 0023: join a team with a code.
--
-- Until now a promoter could only build a team by inviting someone by email, and the invited
-- person had to already be a promoter. This adds a second way in, for a friend who runs the
-- venue or night with you:
--   * the owner of a team taps "Create invite code" and gets a short code (8 letters and
--     numbers) that works ONCE and expires after 7 days;
--   * the friend types it under "Join a team" (or while setting up a promoter account) and is
--     on the team straight away; the owner is told who joined.
-- The same rules as email invitations apply: one team per person, up to 5 people on a team,
-- an owner of a team can't join another, a member can't build their own. With plan checks
-- switched on (0017), only an owner with the Team plan can create codes.
--
-- The code itself is never stored, only a one-way fingerprint of it, so it can't be read back
-- from the database; the owner sees it once when it is created. Tries are limited (10 an hour,
-- 30 a day per person) so a code can't be guessed.
--
-- Run after 0001–0022, once.

-- 1. The codes ----------------------------------------------------------------
create table public.team_invite_codes (
  id uuid primary key default gen_random_uuid(),
  promoter_id uuid not null references public.promoters(id) on delete cascade,   -- the team's owner
  code_hash text not null unique,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  revoked_at timestamptz,
  used_by uuid references public.profiles(id) on delete set null,
  used_at timestamptz
);
create index team_invite_codes_promoter_idx on public.team_invite_codes (promoter_id, created_at desc);
create index team_invite_codes_used_by_idx on public.team_invite_codes (used_by);

alter table public.team_invite_codes enable row level security;
revoke all on public.team_invite_codes from public, anon, authenticated;
create policy "active_session_required" on public.team_invite_codes as restrictive for all to authenticated
  using ((select public.session_is_active())) with check ((select public.session_is_active()));

-- 2. Make a code (the owner sees it once) -------------------------------------
create function public.create_team_invite_code() returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := public._require_active_user();
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- no I, O, 0 or 1
  v_positions constant integer[] := array[0, 1, 2, 3, 4, 5, 7, 9];  -- bytes that are fully random in a v4 uuid
  v_company text;
  v_bytes bytea;
  v_code text;
  v_try integer := 0;
begin
  select company into v_company from public.promoters where id = v_uid;
  if v_company is null then raise exception 'forbidden: only promoters can build a team'; end if;
  if exists (select 1 from public.promoter_team_members where member_id = v_uid and status = 'active') then
    raise exception 'forbidden: you''re on someone else''s team, so you can''t build your own';
  end if;
  if public._enforcing_plans() and not public.has_plan(v_uid, 'team') then
    raise exception 'plan_required: this is part of the Team plan.';
  end if;
  if not public.rate_limit_hit('team-code:' || v_uid::text, 20, 86400) then
    raise exception 'rate_limited: too many codes today — please wait a while';
  end if;
  if (select count(*) from public.promoter_team_members where promoter_id = v_uid)
     + (select count(*) from public.team_invite_codes
         where promoter_id = v_uid and used_at is null and revoked_at is null and expires_at > now()) >= 5 then
    raise exception 'limit_reached: a team holds up to 5 people, counting invitations and unused codes';
  end if;
  loop
    v_bytes := uuid_send(gen_random_uuid());
    v_code := '';
    for i in 1..8 loop
      v_code := v_code || substr(v_alphabet, (get_byte(v_bytes, v_positions[i]) % 32) + 1, 1);
    end loop;
    begin
      insert into public.team_invite_codes (promoter_id, code_hash)
      values (v_uid, encode(sha256(convert_to(v_code, 'UTF8')), 'hex'));
      return v_code;
    exception when unique_violation then
      v_try := v_try + 1;
      if v_try >= 5 then raise exception 'could not make a code, please try again'; end if;
    end;
  end loop;
end;
$$;

-- 3. Join with a code ---------------------------------------------------------
create function public.join_team_with_code(p_code text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := public._require_active_user();
  v_norm text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v_row public.team_invite_codes;
  v_owner_name text;
  v_name text;
  v_member_id uuid;
begin
  if not public.rate_limit_hit('team-join:' || v_uid::text, 10, 3600)
     or not public.rate_limit_hit('team-join-day:' || v_uid::text, 30, 86400) then
    raise exception 'rate_limited: too many tries — please wait a while and try again';
  end if;
  if not exists (select 1 from public.promoters where id = v_uid) then
    raise exception 'forbidden: only promoter accounts can join a team';
  end if;
  -- One message for every way a code can be wrong, so nobody can probe which codes exist.
  if length(v_norm) <> 8 then
    raise exception 'code_invalid: that code isn''t valid, or it has already been used or expired';
  end if;
  select * into v_row from public.team_invite_codes
    where code_hash = encode(sha256(convert_to(v_norm, 'UTF8')), 'hex') for update;
  if not found or v_row.used_at is not null or v_row.revoked_at is not null or v_row.expires_at <= now()
     or not exists (select 1 from public.promoters o join public.profiles p on p.id = o.id
                    where o.id = v_row.promoter_id and p.suspended_at is null) then
    raise exception 'code_invalid: that code isn''t valid, or it has already been used or expired';
  end if;
  if v_row.promoter_id = v_uid then raise exception 'invalid: that''s the code for your own team'; end if;
  if exists (select 1 from public.promoter_team_members where member_id = v_uid and status = 'active') then
    raise exception 'invalid: you''re already on a team. Leave it first.';
  end if;
  if exists (select 1 from public.promoter_team_members where promoter_id = v_uid and status = 'active') then
    raise exception 'invalid: you run a team of your own, so you can''t join another';
  end if;
  if (select count(*) from public.promoter_team_members
       where promoter_id = v_row.promoter_id and member_id <> v_uid) >= 5 then
    raise exception 'limit_reached: that team is full';
  end if;

  insert into public.promoter_team_members (promoter_id, member_id, status, accepted_at)
  values (v_row.promoter_id, v_uid, 'active', now())
  on conflict (promoter_id, member_id) do update set status = 'active', accepted_at = now()
  returning id into v_member_id;
  update public.team_invite_codes set used_by = v_uid, used_at = now() where id = v_row.id;

  select company into v_owner_name from public.promoters where id = v_row.promoter_id;
  select coalesce((select company from public.promoters where id = v_uid), 'Someone') into v_name;
  perform public.notify(v_row.promoter_id, 'team_update', v_name || ' joined your team with an invite code.', '/team', 'teamcode:' || v_row.id::text, false);
  return jsonb_build_object('owner_name', coalesce(v_owner_name, 'A promoter'));
end;
$$;

-- 4. Withdraw a code, and see the owner's codes (never the code itself) ------------
create function public.revoke_team_invite_code(p_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_uid uuid := public._require_active_user();
begin
  update public.team_invite_codes set revoked_at = now()
   where id = p_id and promoter_id = v_uid and used_at is null and revoked_at is null;
  if not found then raise exception 'not_found: that code is no longer open'; end if;
end;
$$;

create function public.my_team_codes() returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_uid uuid := public._require_active_user();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id, 'created_at', c.created_at, 'expires_at', c.expires_at,
      'status', case when c.used_at is not null then 'used'
                     when c.revoked_at is not null then 'revoked'
                     when c.expires_at <= now() then 'expired'
                     else 'active' end,
      'used_by_name', (select coalesce(p.company, 'A promoter') from public.promoters p where p.id = c.used_by))
      order by c.created_at desc)
    from (select * from public.team_invite_codes
           where promoter_id = v_uid and created_at > now() - interval '30 days'
           order by created_at desc limit 20) c), '[]'::jsonb);
end;
$$;

revoke all on function public.create_team_invite_code() from public, anon;
revoke all on function public.join_team_with_code(text) from public, anon;
revoke all on function public.revoke_team_invite_code(uuid) from public, anon;
revoke all on function public.my_team_codes() from public, anon;
grant execute on function public.create_team_invite_code() to authenticated;
grant execute on function public.join_team_with_code(text) to authenticated;
grant execute on function public.revoke_team_invite_code(uuid) to authenticated;
grant execute on function public.my_team_codes() to authenticated;

-- 5. Tidy: the nightly clean-up also removes old codes ---------------------------
create or replace function public.purge_stale_data() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare a integer; b integer; c integer; d integer;
begin
  delete from public.rate_limits where window_start < now() - interval '2 days';
  get diagnostics a = row_count;
  delete from public.staff_alerts where sent_at is not null and sent_at < now() - interval '90 days';
  get diagnostics b = row_count;
  delete from public.notifications where read and created_at < now() - interval '180 days';
  get diagnostics c = row_count;
  delete from public.team_invite_codes where coalesce(used_at, revoked_at, expires_at) < now() - interval '90 days';
  get diagnostics d = row_count;
  return jsonb_build_object('rate_limits', a, 'staff_alerts', b, 'notifications', c, 'team_invite_codes', d);
end;
$$;
