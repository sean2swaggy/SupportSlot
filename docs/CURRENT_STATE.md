# Support Slot — Current State (16 Nov 2026, branch `app/native-ios`)

## Latest scan (16 Nov 2026)

- Tests: 189 database tests, 134 Swift tests and 20 web tests pass; the app builds clean in Debug and Release with no compiler warnings.
- Live project: migrations 0001–0016 are applied (0006–0016 through the Supabase connection). The database holds two accounts (an artist and a promoter) and no listings, applications or bookings.
- Supabase advisors: security shows only the app's own functions being callable by signed-in users (by design) and `submit_support_request` by visitors (by design), plus **leaked-password protection, which is off and is a dashboard setting**. Performance: migration 0016 fixed the 55 per-row policy checks and 3 unindexed foreign keys. Left on purpose: overlapping permissive policies on four tables (merging them risks changing who is allowed what) and unused-index notices (the database has no traffic yet).
- Still open: legal text, ICO registration, the three App Store Connect purchases, real-device two-account tests, server-side purchase enforcement, an email alert for support requests.

## All listings are free (6 Dec 2026)

- Artist and promoter profiles show a small grey tick once the account has confirmed its email with the sign-up code (`email_verified`, migration 0025, applied live). The database copies it from Supabase Auth and the app can't write it. It is separate from the staff-set Verified seal, which still means our team checked the account, and it never affects ranking or visibility.
- Every promoter can post as many listings as they like; the Team plan only adds the private promoter tools (roster, availability requests, templates, schedules, bookings export) and building a team. The old "one open listing" limit was removed everywhere: the app screens and wording, the paywall, the Terms, the website, and the database check (migration 0024). The existing flood limits (10 new listings an hour, 20 a day) still apply to everyone.
- Team screens have a Back button and a keyboard "Done" key.

## Release prep (5 Dec 2026)

- **Public website** (privacy policy, terms, trust & safety, support, home) is generated from the app's own legal text by `scripts/build-site.mjs`, so the pages and the app never disagree. It refuses to publish until `site/site.config.json` has a name, postal address and support email. Publish with `bash scripts/publish-site.sh`, then turn on GitHub Pages (branch `gh-pages`). **Not published yet.**
- The in-app Privacy Policy and Terms were brought up to date (location, reviews, teams, email provider, Apple purchases). Still **not reviewed by a lawyer**.
- `docs/APP_STORE_LISTING.md` holds every App Store Connect field (name, subtitle, description, keywords, privacy answers, review notes, the two purchases).
- Build number is **7** (version 1.0), including join-a-team-with-a-code. The archive and IPA are made from this tree.
- Still needs you: the website details, GitHub Pages switch, the two App Store Connect purchases, demo account and content for App Review, ICO registration, Supabase Pro, Resend keys, screenshots.

## Server update (3 Dec 2026)

- **Why the app was "offline":** the free Supabase project had been **paused** for inactivity. Restored on 3 Dec; data intact. See `docs/OPERATIONS.md` for how to restore it and how to stop it happening again (Pro plan, or the daily keep-alive workflow once its two secrets are added).
- Migrations 0017–0021 are applied live: paid plans checked by the database (switch **off**), staff alert queue and instant email trigger, more rate limits and a nightly clean-up, a `health()` check, and two advisor tidy-ups. The `staff-alerts` function is deployed but sends nothing until `RESEND_API_KEY` and `STAFF_ALERT_EMAIL` are set.
- Tests: 204 database tests, 135 Swift tests, 20 web tests passing.
- Still not done: the step that verifies Apple purchases and writes entitlements (needs the App Store products + sandbox testing), the Resend secrets, the keep-alive secrets, Supabase Pro, leaked-password protection (dashboard).

## Live project
Connected to Supabase project `bctbiiukydckunfsqjxv` (migrations 0001–0005 applied by hand in the SQL editor; 0006–0009 applied through the Supabase connection, on 7 Nov 2026). `SupportSlot/Config/Secrets.xcconfig` and `.env.local` point at it. The service-role key in `.env.local` is still the old project's, so the live scripts cannot run until it is replaced. `.env.local` also holds stale Stripe keys (unused; delete them). The test account created during setup was deleted again.

## Done this session
- Migrations (run 0001→0005 in order, once each):
  - 0003 session security: aal2 + not-suspended restrictive RLS on every table, `my_account_status()`, definer-function hardening (search_path pinned, grants locked: visitor role only reads public tables), guard triggers (invitations, availability, notifications, threads, slot/promoter counters), blocks enforced in SQL, invitation-notification bug fixed.
  - 0004 UK-wide locations: six-city CHECKs and `city_distances` removed; country/region/coords; private rounded `artist_locations`; `set_my_location`, `create_venue`, `search_slots` (radius), `search_artists`, `terms_preview`; travel rule = more than 30 straight-line miles OR unknown location ⇒ travel at least £10 (a distance rule, not a journey time — **business rule for you to confirm**); safe upgrade of existing six-city data.
  - 0005: explicit-column `export_my_data`, message `client_id` retry safety.
- Swift: MapKit place picker (search / current location only on tap / type-in), venue picker + add venue, radius filters, DB-computed travel terms, MFA-first phase order, PKCE email links (implicit tokens refused), aal2 claim check after verify, message retry ids, onboarding drafts, unsaved-listing confirm, Dynamic Type, Reduce Motion, honest deletion wording.
- Scripts rewritten for the new schema (`live-journey`, `security-regression`, `seed-dev-fixtures`, `lib/live.mjs`): **NOT RUN** (need the new service-role key).

## Verified (actual results, 7 Nov 2026)
- `npm test`: 153 database tests passing (real migrations in PGlite).
- Swift unit tests passing; app builds and launches in the iPhone 17 simulator against the live project.
- Live project, anon key only: `london_today()` and `search_slots` answer (200, empty list); reading `profiles` anonymously is refused (401), as migration 0003 intends.
- Web companion (`web/`): 20 tests, type-check and production build pass; `npm run app` runs a shared-data server (sign-up, booking, alerts, messages, restart persistence checked by hand).
- Not verified: sign-up, email confirmation, and signed-in iOS screens on the live project; the live scripts; concurrency; VoiceOver. A one-off fix (stale onboarding error banner, photo preview clipping) was checked by eye only.

## Still to do
- Docs not yet written: `docs/PERMISSIONS.md` matrix (the tests in `tests/db/session-security.test.ts` encode it), `docs/SETUP.md`, manual checklist.
- Supabase dashboard (not checked): redirect URL `supportslot://auth-callback`, PKCE emails.
- Unresolved retention decisions (deletion): shared conversations are deleted for both sides; booking snapshots keep names; support requests keep email/message; audit rows kept with actor cleared.
- Legal text unreviewed; no signing/TestFlight; accessibility audit pending; server cannot prove coordinates are inside UK borders.

## Welcome flow and email codes (added 7 Nov 2026)
- Signed-out users now land on a welcome screen (create account / log in / browse) instead of the visitor home.
- Sign-up is confirmed with an 8-digit code typed into the app (length must match Supabase's Email OTP length) (`AuthService.verifyEmailCode`), with the link kept as a fallback; logging in with an unconfirmed email goes to the code screen and sends a fresh code. Needs the email template in `docs/EMAIL_TEMPLATES.md` to be set up in Supabase. Unit-tested; not yet tested end to end against the live project.

## Web companion
`web/` (Vite + React + a small Node server) is a separate, sample-data-backed web app for the same product. It does not talk to Supabase or the iOS app. See `web/README.md`.

## Supabase advisor (7 Nov 2026, after 0006)
No search-path warnings. Remaining warnings are expected: the app's own SECURITY DEFINER functions are callable by signed-in users by design (and `submit_support_request` by visitors), and leaked-password protection is a dashboard toggle that is off.

## Two-factor removed (7 Nov 2026)
By the owner's decision there is no authenticator-app step. Migration `0007` removed the aal2 requirement from the policies and functions (it also renamed the policy to `active_session_required`); the iOS app no longer has the set-up/enter-code screens; the live-check scripts, demo-account script and the TOTP helper scripts were updated or removed. Accounts are protected by a password only. Two leftover SQL functions (`export_my_data`, `delete_my_account`) still raise the old `mfa_required` text if called by someone with no profile; harmless. If two-factor is ever wanted again, make it optional rather than mandatory.

## Phone sign-up: tried and removed (7 Nov 2026)
A mobile-number option (texted code) was built and then removed by the owner's decision; sign-up is by email only. Migration `0008` added it to the database and `0009` undoes it (both were applied, so both stay in the history; run both, or neither, on a new project). Passwords are reset by email: "Forgot password?" on the log-in screen sends a reset link that opens the app (`supportslot://auth-callback`, PKCE), then the person chooses a new password. The reset email's template can be restyled in Supabase (Authentication → Emails → Templates → Reset password); it must keep `{{ .ConfirmationURL }}`.

## Paid extras (Apple in-app purchase)

- Products: `com.supportslot.app.team.monthly` (£19.99) and `com.supportslot.app.team.yearly` (£49.99), one subscription group. A local test configuration is `SupportSlot/Config/SupportSlot.storekit`.
- **Not live yet:** the products must be created in App Store Connect with the same ids and prices, which needs the Apple Developer account. Until then the paywall shows "Purchases aren't available right now".
- Enforcement is **on the device** (StoreKit verifies Apple's signed transactions; each purchase is tied to the account via `appAccountToken`). The database can enforce plans too (migration 0017) but the switch is **off**, so until it is turned on the locked tools can still be bypassed by calling the API directly. Server-side verification (App Store Server Notifications + an edge function writing an entitlements table) is the next hardening step and needs sandbox testing with the Apple account.
- The artist Gig diary (migration 0012, £5.99) was **removed** on request (migration 0022): table, purchase product, paywall and data-export section are gone. Do **not** create a Gig diary product in App Store Connect.
- "Shared team logins" are **not built**: Team currently means the private promoter tools and building a team.

## Promoter teams (migration 0014) and team codes (0023)

- **Join with a code (0023):** the owner of a team taps *Create invite code* on the Build a team screen and gets an 8-character code that works **once** and expires after **7 days** (shown only at that moment; the database keeps only a one-way fingerprint). A friend enters it under *Join a team* (Build a team screen), or in the *Joining a team?* box while setting up a promoter account, and is on the team straight away; the owner is notified. Same rules as email invites (one team per person, up to 5 people counting invitations and unused codes, owners can't join another team). Tries are limited to 10 an hour and 30 a day per person. Codes are only offered and shown to a promoter who has the Team plan: the app hides the whole code section (and any mention of making codes) until the plan is bought, and the database refuses to make codes for a promoter without the plan once plan checks are switched on (0017, currently off until Apple purchase checks exist). Anyone can *join* with a code without the plan.

- A promoter invites up to 5 other promoter accounts by email; a person is on at most one team. Everything is decided by `acts_for_promoter(owner)` (owner or an active member). Members can post/edit listings, shortlist/decline, make/withdraw offers, cancel bookings and message artists for the owner. Owner-only: roster, availability requests, templates, schedules, gig invitations, reviews, settings.
- Inviting needs the Team plan, checked on the device only (the database does not know about purchases). Members post for the owner without their own plan.
- Notifications still go to the owner only; helpers aren't notified when an artist replies.
- Not yet verified on a phone with two real accounts.

## Founder badge (migration 0015)

- `artists.is_founder` shows a "Founder" tag next to a name (profile, cards, applicants, Me tab). It is set by hand in SQL only: the app can read it, and a trigger refuses any change from a signed-in client. It affects nothing else (booking, ranking and visibility are untouched).
- To set it: `begin; set local app.staff_bypass = '1'; update public.artists set is_founder = true where id = '…'; commit;` (plain SQL without the bypass line is refused too).
- Applied live on 10 Nov 2026 and set on the `chanelsalvia` account.
