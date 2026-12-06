# Running Support Slot (the server side)

The backend is one Supabase project (`bctbiiukydckunfsqjxv`, region eu-central-1). This page
says what to do when something is wrong and what each switch does. Migrations are in
`supabase/migrations/` (copies for the SQL editor in `supabase/sql-editor/`).

## The app says "You're offline" / "couldn't reach the server"

1. Open the Supabase dashboard. If the project says **Paused**, press **Restore project**
   and wait about 3–5 minutes. Nothing is lost: your data, accounts and settings come back.
2. Why it happened: a project on the **free plan pauses after about a week with no
   activity**. It happened once already (Nov–Dec 2026).
3. Stop it happening again:
   - **Best:** upgrade to the Pro plan (it never pauses and adds daily backups).
   - **Stop-gap:** the workflow `.github/workflows/keep-supabase-awake.yml` pings the
     `health()` function every day. It needs two repository secrets, `SUPABASE_URL` and
     `SUPABASE_ANON_KEY` (Settings → Secrets and variables → Actions). GitHub switches off
     scheduled workflows in a repository that has had no activity for 60 days, so this is
     not a permanent answer either.
4. If it is not paused, check status.supabase.com, then the phone's own connection.

## Paid plans on the server (migration 0017)

- The Team plan is bought through Apple and checked on the phone.
  The database can now check it too, but the switch is **off**:
  `select enforce_plans from public.platform_settings;`
- Turn it on **only after** the App Store products exist and a verified purchase writes to
  `entitlements` (that step is not built yet, see below). With it on, a signed-in app user
  gets `plan_required: …` unless their account has an active entitlement:
  Team: building a team, roster, availability requests, templates and schedules.
  Posting listings is free for every promoter (migration 0024 removed the old
  one-open-listing limit).
  `update public.platform_settings set enforce_plans = true;`   (and `false` to undo)
- Staff and the server (service role, or SQL run by hand) are never blocked by these checks.
- `apply_entitlement(profile, product, original_transaction_id, status, expires_at)` is how
  an entitlement is written. Only the service role can call it, and only for the `team` product. The app can only
  read its own rows.
- **Not built yet:** the step that verifies Apple's signed purchase or App Store Server
  Notification and calls `apply_entitlement`. It needs the products created in App Store
  Connect and sandbox testing. Do that before turning the switch on, or paying customers
  will be refused.

## Support requests and reports reach you (migrations 0018 and 0020)

- Every support request and report is queued in `staff_alerts` (private). The database then
  calls the `staff-alerts` function straight away, and the daily keep-alive retries anything
  left over. The function emails a short digest.
- **Switch on the emails:** in the Supabase dashboard → Edge Functions → `staff-alerts` →
  Secrets, add `RESEND_API_KEY`, `STAFF_ALERT_EMAIL` (where to send) and, optionally,
  `ALERT_FROM_EMAIL` (e.g. `Support Slot <alerts@yourdomain.com>`; Resend only delivers to
  your own address until a domain is verified). Until the first two exist the function does
  nothing and the alerts wait in the queue, nothing is lost.
- Check what is waiting: `select kind, summary, attempts, last_error from staff_alerts where sent_at is null;`
- The in-app staff area (Me → Staff) is unchanged. It shows the full text and lets staff answer.
- Staff accounts: `update public.profiles set admin_role = 'admin' where id = '…';` (set by hand).

## Limits (migration 0019)

| What | Limit |
|---|---|
| Messages | 30 a minute, 500 a day |
| New listings | 10 an hour (older rule), 20 a day |
| Reports | 10 a day, same report twice counts once (older rule) |
| Applications | 20 an hour (older rule) |
| Roster adds | 200 a day |
| Availability requests | 30 a day |
| Support requests | 5 an hour per person (older rule) |
| Team invite codes made | 20 a day per owner (and at most 5 people including unused codes) |
| Team code tries | 10 an hour, 30 a day per person |

A limit says `rate_limited: …` and the app turns it into a plain sentence.
Nightly at 03:17 `purge_stale_data()` removes old counters, sent alerts older than 90 days
and read notifications older than 180 days (it runs through pg_cron, already scheduled).

## Founder badge

`begin; set local app.staff_bypass = '1'; update public.artists set is_founder = true where id = '…'; commit;`
(Plain SQL without the bypass line is refused, on purpose.)

## Backups and recovery

- The free plan has **no point-in-time recovery**. The Pro plan keeps daily backups.
- Until then: before any risky change, export what matters from the dashboard
  (Database → Backups, or `pg_dump` with the database password) and keep it somewhere safe.
- The database can be rebuilt from scratch from `supabase/migrations/` (0001 → latest, in
  order, once each). That rebuilds the structure, not the people's data.
- Keys: the **service-role key** must never be in the app, the repository or chat. If it
  leaks, rotate it in the dashboard (Settings → API) at once.

## If something bad is reported

1. Read it in the app (Me → Staff) or with the query above.
2. Suspend the account (`admin_suspend_user`), remove a listing (`admin_remove_listing`), or
   reply to the person. Every staff action writes an audit row.
3. Note what you did in the report's resolution note.

## The public website

Privacy, terms, trust & safety and support pages are built from the app's legal text.
1. Fill in `site/site.config.json` (name or company, a postal address you are happy to publish,
   a support email, optionally your ICO number).
2. `bash scripts/publish-site.sh` builds it (it refuses until the details are filled in) and
   pushes it to a `gh-pages` branch.
3. GitHub: Settings → Pages → "Deploy from a branch" → `gh-pages` → `/ (root)`.
Edit the wording in `SupportSlot/SupportSlot/Features/Legal/LegalContent.swift` (not in the
pages) and publish again, so the app and the website stay identical.

## Health check

`select public.health();` or `POST /rest/v1/rpc/health` returns `{"ok": true, "at": …}`
when the database is awake. Use it for any uptime monitor.
