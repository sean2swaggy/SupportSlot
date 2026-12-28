-- Support Slot — 0025: an "email verified" tick on artist and promoter profiles.
--
-- `email_verified` is true once the account has confirmed its email address with the code
-- typed in at sign-up. It is copied from Supabase Auth (auth.users.email_confirmed_at) by the
-- database itself: the app can read it but never write it, whatever it sends. It is separate
-- from `verification`, which still means "the Support Slot team has checked this account".
-- It never affects booking, ranking or visibility.
--
-- Run after 0001–0024, once.

alter table public.artists   add column email_verified boolean not null default false;
alter table public.promoters add column email_verified boolean not null default false;

-- Backfill for accounts that already exist.
update public.artists a set email_verified = true
  where exists (select 1 from auth.users u where u.id = a.id and u.email_confirmed_at is not null);
update public.promoters p set email_verified = true
  where exists (select 1 from auth.users u where u.id = p.id and u.email_confirmed_at is not null);

-- Whatever a client sends for email_verified is replaced by what Auth says.
create or replace function public.set_email_verified() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.email_verified := exists (
    select 1 from auth.users u where u.id = new.id and u.email_confirmed_at is not null
  );
  return new;
end;
$$;

-- When Auth confirms (or un-confirms) an email, carry it to the profile rows.
create or replace function public.sync_email_verified() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.email_confirmed_at is distinct from old.email_confirmed_at then
    update public.artists   set email_verified = (new.email_confirmed_at is not null) where id = new.id;
    update public.promoters set email_verified = (new.email_confirmed_at is not null) where id = new.id;
  end if;
  return new;
end;
$$;

-- Trigger-only: not callable as an API function (same rule as 0011).
revoke all on function public.set_email_verified()  from public, anon, authenticated;
revoke all on function public.sync_email_verified() from public, anon, authenticated;

create trigger artists_email_verified   before insert or update on public.artists
  for each row execute function public.set_email_verified();
create trigger promoters_email_verified before insert or update on public.promoters
  for each row execute function public.set_email_verified();
create trigger auth_users_sync_email_verified after update of email_confirmed_at on auth.users
  for each row execute function public.sync_email_verified();
