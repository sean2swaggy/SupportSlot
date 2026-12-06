-- Support Slot — 0024: posting listings is free for every promoter.
--
-- Migration 0017 added a check that would have limited a free promoter to one open listing
-- (once plan checks were switched on). That limit is gone: every promoter can post as many
-- listings as they like. The Team plan only adds the private promoter tools and building a team.
-- This removes the check and its setting. Nothing else changes: the other plan checks
-- (team, roster, availability requests, templates, schedules) are untouched, and the
-- existing flood limits (10 new listings an hour, 20 a day) still apply to everyone.
--
-- Run after 0001–0023, once.

drop trigger if exists slots_plan_guard on public.slots;
drop function if exists public.guard_listing_plan();
alter table public.platform_settings drop column if exists free_open_listings;
