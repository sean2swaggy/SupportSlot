Paste these into Supabase -> SQL Editor, ONE FILE AT A TIME, in order, on a brand-new
empty project. Wait for "Success. No rows returned" before the next one.

  1. 0001_initial_schema.sql           (large: paste, then press Run once)
  2. 0002_app_functions.sql
  3. 0003_session_security.sql
  4. 0004_uk_locations.sql
  5. 0005_account_data_and_messages.sql
  6. 0006_pin_function_search_path.sql    (small; added after the first five)
  7. 0007_remove_two_factor_requirement.sql   (small: password-only sign-in)
  8. 0008_phone_accounts.sql                  (a phone option; undone by 0009, run both)
  9. 0009_remove_phone_accounts.sql           (email only again)
 10. 0010_reviews_and_saved_searches.sql      (post-show reviews, saved searches)
 11. 0011_hardening.sql                       (locks trigger functions, export adds reviews)
 12. 0012_gig_diary.sql                       (the artist Gig diary)
 13. 0013_offer_message_and_notification_links.sql  (offer message in Messages; exact notification links)
 14. 0014_promoter_teams.sql                  (Build a team: invites and shared booking rules)
 15. 0015_founder_badge.sql                    (Founder badge on a profile, platform-set only)
 16. 0016_rls_initplan_and_fk_indexes.sql       (faster row-level-security rules; three missing indexes)
 17. 0017_server_side_plans.sql                 (paid plans checked by the database; switch is off by default)
 18. 0018_staff_alerts_and_health.sql           (queue + email alerts for support requests and reports; health check)
 19. 0019_rate_limits_and_cleanup.sql           (more rate limits; nightly clean-up)
 20. 0020_poke_staff_alert_sender.sql          (send staff alerts straight away where pg_net exists)
 21. 0021_advisor_cleanups.sql                  (pin health() search path; keep pg_net out of the public schema)
 22. 0022_remove_gig_diary.sql                    (the Gig diary is removed: table, purchase product, data export)
 23. 0023_team_invite_codes.sql                   (join a team with a single-use code)
 24. 0024_all_listings_free.sql                   (no limit on listings: posting is free for every promoter)

Each file runs once. If one fails, copy the red error text and the file name; do not
re-run the files before it. These are byte-for-byte copies of ../migrations/ (a test
checks that).  The editor may show a "destructive query" confirmation for 0003/0004
because they replace functions and policies: choose "Run this query".
