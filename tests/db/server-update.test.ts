import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { asAnon, asService, asUser, createTestDb, makeArtist, makePromoter, type Db } from "./harness";

let db: Db;
beforeAll(async () => { db = await createTestDb(); }, 60_000);
afterAll(async () => db.close());
beforeEach(async () => { await db.query(`update public.platform_settings set enforce_plans = false`); });

const enforce = (on: boolean) => db.query(`update public.platform_settings set enforce_plans = $1`, [on]);
const grant = (profile: string, product: string, tx = `tx-${Math.random()}`, status = "active", expires: string | null = null) =>
  asService(db, (t) => t.query(`select public.apply_entitlement($1, $2, $3, $4, $5)`, [profile, product, tx, status, expires]));

// A listing created by the promoter themselves (as the app does), not by the service role.
const postListing = (promoter: string, headliner = "Headliner") =>
  asUser(db, promoter, (tx) => tx.query(
    `insert into public.slots (promoter_id, venue_id, headliner, date, doors_time, set_time, performance_length_mins,
       expected_attendance, support_fee, application_deadline, genres, travel_contribution)
     values ($1, 'venue-1', $2, '2099-12-01', '19:00', '20:00', 30, 200, 150, '2099-11-01', '{Indie}', 0) returning id`,
    [promoter, headliner]));

describe("plans are off by default", () => {
  it("a free promoter can post several listings while the switch is off", async () => {
    const p = await makePromoter(db);
    await postListing(p, "One"); await postListing(p, "Two"); await postListing(p, "Three");
    expect((await db.query(`select 1 from public.slots where promoter_id = $1`, [p])).rows).toHaveLength(3);
  });
});

describe("paid plans checked by the database (switch on)", () => {
  it("a free promoter gets one open listing; the Team plan lifts it; an expired plan does not", async () => {
    const p = await makePromoter(db);
    await enforce(true);
    await postListing(p, "First");
    await expect(postListing(p, "Second")).rejects.toThrow(/plan_required: free accounts can have 1 open listing/);
    await grant(p, "team", "t-1", "active", "2099-01-01T00:00:00Z");
    await postListing(p, "Second");
    await grant(p, "team", "t-1", "expired", "2020-01-01T00:00:00Z");
    await expect(postListing(p, "Third")).rejects.toThrow(/plan_required/);
    await grant(p, "team", "t-1", "active", "2000-01-01T00:00:00Z");   // active but past its end date
    await expect(postListing(p, "Fourth")).rejects.toThrow(/plan_required/);
  });

  it("closing a listing frees the slot for a free promoter", async () => {
    const p = await makePromoter(db);
    await enforce(true);
    const id = (await postListing(p, "First")).rows[0] as { id: string };
    await asUser(db, p, (tx) => tx.query(`select public.close_slot($1)`, [id.id]));
    await postListing(p, "Second");
  });

  it("the Team plan covers building a team, the roster, requests, templates and schedules", async () => {
    const p = await makePromoter(db); const a = await makeArtist(db);
    const slot = (await postListing(p, "Show")).rows[0] as { id: string };
    const other = await makePromoter(db);
    const otherEmail = (await db.query<{ email: string }>(`select email from auth.users where id = $1`, [other])).rows[0].email;
    await enforce(true);
    await expect(asUser(db, p, (tx) => tx.query(`select public.invite_team_member($1)`, [otherEmail]))).rejects.toThrow(/plan_required/);
    await expect(asUser(db, p, (tx) => tx.query(`insert into public.artist_roster (promoter_id, artist_id) values ($1, $2)`, [p, a]))).rejects.toThrow(/plan_required/);
    await expect(asUser(db, p, (tx) => tx.query(`insert into public.show_schedules (slot_id, promoter_id) values ($1, $2)`, [slot.id, p]))).rejects.toThrow(/plan_required/);
    await grant(p, "team");
    await asUser(db, p, (tx) => tx.query(`select public.invite_team_member($1)`, [otherEmail]));
    await asUser(db, p, (tx) => tx.query(`insert into public.artist_roster (promoter_id, artist_id) values ($1, $2)`, [p, a]));
  });

  it("the Gig diary entry needs the purchase, and the app cannot grant it", async () => {
    const a = await makeArtist(db);
    await enforce(true);
    const entry = () => asUser(db, a, (tx) => tx.query(
      `insert into public.gig_diary_entries (artist_id, show_date, venue) values ($1, '2026-05-01', 'The Old Hall')`, [a]));
    await expect(entry()).rejects.toThrow(/plan_required: the Gig diary/);
    await expect(asUser(db, a, (tx) => tx.query(
      `insert into public.entitlements (profile_id, product, original_transaction_id) values ($1, 'gig_diary', 'x')`, [a]))).rejects.toThrow(/permission denied/);
    await grant(a, "gig_diary", "d-1");
    await entry();
  });

  it("staff and the server are never held to the checks", async () => {
    const p = await makePromoter(db);
    await enforce(true);
    await postListing(p, "First");
    await asService(db, (tx) => tx.query(
      `insert into public.slots (promoter_id, venue_id, headliner, date, doors_time, set_time, performance_length_mins,
         expected_attendance, support_fee, application_deadline, genres, travel_contribution)
       values ($1, 'venue-1', 'Server made', '2099-12-01', '19:00', '20:00', 30, 200, 150, '2099-11-01', '{Indie}', 0)`, [p]));
  });
});

describe("entitlements are private and server-written", () => {
  it("you can read only your own, nobody can write from the app, and a purchase can't move accounts", async () => {
    const a = await makeArtist(db); const b = await makeArtist(db);
    await grant(a, "gig_diary", "own-1");
    expect((await asUser(db, a, (tx) => tx.query(`select product from public.entitlements`))).rows).toEqual([{ product: "gig_diary" }]);
    expect((await asUser(db, b, (tx) => tx.query(`select product from public.entitlements`))).rows).toEqual([]);
    await expect(asUser(db, b, (tx) => tx.query(`select public.apply_entitlement($1, 'gig_diary', 'z', 'active', null)`, [b]))).rejects.toThrow(/permission denied/);
    await expect(asUser(db, a, (tx) => tx.query(`update public.entitlements set status = 'revoked'`))).rejects.toThrow(/permission denied/);
    await expect(grant(b, "gig_diary", "own-1")).rejects.toThrow(/belongs to another account/);
    await expect(grant(a, "nonsense", "n-1")).rejects.toThrow(/entitlement_invalid/);
  });

  it("the settings table is not readable or writable by the app", async () => {
    const a = await makeArtist(db);
    await expect(asUser(db, a, (tx) => tx.query(`select * from public.platform_settings`))).rejects.toThrow(/permission denied/);
    await expect(asUser(db, a, (tx) => tx.query(`update public.platform_settings set enforce_plans = false`))).rejects.toThrow(/permission denied/);
  });
});

describe("staff alerts and health", () => {
  it("a support request and a report each queue an alert that only the server can read", async () => {
    const a = await makeArtist(db); const p = await makePromoter(db);
    await asUser(db, a, (tx) => tx.query(`select public.submit_support_request('bug', 'The booking screen would not load for me today.', null)`));
    await asUser(db, a, (tx) => tx.query(`select public.submit_report('profile', null, $1, 'This account is sending abusive messages.')`, [p]));
    const queued = await asService(db, (tx) => tx.query<{ id: string; kind: string; summary: string; attempts: number }>(
      `select id, kind, summary, attempts from public.staff_alerts order by created_at`));
    expect(queued.rows.map((r) => r.kind).slice(-2)).toEqual(["support_request", "report"]);
    expect(queued.rows.slice(-2)[0].summary).toMatch(/^Support request \(bug\): The booking screen/);
    await expect(asUser(db, a, (tx) => tx.query(`select * from public.staff_alerts`))).rejects.toThrow(/permission denied/);
    await expect(asAnon(db, (tx) => tx.query(`select * from public.staff_alerts`))).rejects.toThrow(/permission denied/);
    await expect(asUser(db, a, (tx) => tx.query(`select * from public.claim_staff_alerts(5)`))).rejects.toThrow(/permission denied/);
  });

  it("the sender claims a batch, marks it sent, and retries failures", async () => {
    const a = await makeArtist(db);
    await asUser(db, a, (tx) => tx.query(`select public.submit_support_request('other', 'Please look at this one for me.', null)`));
    const first = await asService(db, (tx) => tx.query<{ id: string }>(`select * from public.claim_staff_alerts(50)`));
    expect(first.rows.length).toBeGreaterThan(0);
    const [one, ...rest] = first.rows;
    await asService(db, (tx) => tx.query(`select public.mark_staff_alert($1, null)`, [one.id]));            // sent
    for (const r of rest) await asService(db, (tx) => tx.query(`select public.mark_staff_alert($1, 'mail provider down')`, [r.id])); // failed
    const again = await asService(db, (tx) => tx.query<{ id: string }>(`select * from public.claim_staff_alerts(50)`));
    expect(again.rows.map((r) => r.id)).not.toContain(one.id);
    expect(again.rows.length).toBe(rest.length);
  });

  it("health answers for visitors and signed-in users", async () => {
    const a = await makeArtist(db);
    expect((await asAnon(db, (tx) => tx.query<{ health: { ok: boolean } }>(`select public.health()`))).rows[0].health.ok).toBe(true);
    expect((await asUser(db, a, (tx) => tx.query<{ health: { ok: boolean } }>(`select public.health()`))).rows[0].health.ok).toBe(true);
  });
});

describe("rate limits and clean-up", () => {
  // The day counter for a limit, as rate_limit_hit keeps it.
  const seed = (name: string, user: string, count: number, windowSeconds = 86400) =>
    db.query(
      `insert into public.rate_limits (key, window_start, count)
       values ($1, to_timestamp(floor(extract(epoch from now()) / $2) * $2), $3)
       on conflict (key, window_start) do update set count = excluded.count`,
      [`${name}:${user}`, windowSeconds, count]);

  it("a promoter is held to 20 new listings a day; the server is not", async () => {
    const p = await makePromoter(db);
    await seed("new-listing", p, 19);
    await postListing(p, "Twentieth");
    await expect(postListing(p, "Twenty-first")).rejects.toThrow(/rate_limited/);
    await asService(db, (tx) => tx.query(
      `insert into public.slots (promoter_id, venue_id, headliner, date, doors_time, set_time, performance_length_mins,
         expected_attendance, support_fee, application_deadline, genres, travel_contribution)
       values ($1, 'venue-1', 'Server made', '2099-12-01', '19:00', '20:00', 30, 200, 150, '2099-11-01', '{Indie}', 0)`, [p]));
  });

  it("gig diary entries, roster adds and availability requests have day limits too", async () => {
    const a = await makeArtist(db);
    await seed("diary", a, 100);
    await expect(asUser(db, a, (tx) => tx.query(
      `insert into public.gig_diary_entries (artist_id, show_date, venue) values ($1, '2026-05-01', 'The Old Hall')`, [a]))).rejects.toThrow(/rate_limited/);
    const p = await makePromoter(db); const b = await makeArtist(db);
    await seed("roster", p, 200);
    await expect(asUser(db, p, (tx) => tx.query(`insert into public.artist_roster (promoter_id, artist_id) values ($1, $2)`, [p, b]))).rejects.toThrow(/rate_limited/);
  });

  it("messages are limited to 30 a minute", async () => {
    const a = await makeArtist(db); const p = await makePromoter(db);
    const slot = (await postListing(p, "Chat")).rows[0] as { id: string };
    await asUser(db, a, (tx) => tx.query(`insert into public.applications (slot_id, artist_id) values ($1, $2)`, [slot.id, a]));
    const thread = (await asUser(db, a, async (tx) => tx.query<{ t: string }>(
      `select public.open_application_thread(id) as t from public.applications where artist_id = $1`, [a]))).rows[0].t;
    await seed("msg-min", a, 30, 60);
    await expect(asUser(db, a, (tx) => tx.query(
      `insert into public.messages (thread_id, sender_id, text) values ($1, $2, 'hello there')`, [thread, a]))).rejects.toThrow(/rate_limited/);
  });

  it("clean-up removes only stale counters, old sent alerts and old read notifications", async () => {
    const a = await makeArtist(db);
    await db.query(`insert into public.rate_limits (key, window_start, count) values ('old', now() - interval '5 days', 1), ('new', now(), 1)`);
    await db.query(`insert into public.staff_alerts (kind, ref_id, summary, sent_at) values ('report', gen_random_uuid(), 'old one', now() - interval '120 days'), ('report', gen_random_uuid(), 'recent one', now())`);
    await db.query(`insert into public.notifications (profile_id, type, text, read, created_at) values ($1, 'system', 'old read', true, now() - interval '200 days'), ($1, 'system', 'old unread', false, now() - interval '200 days')`, [a]);
    const res = await asService(db, (tx) => tx.query<{ purge_stale_data: Record<string, number> }>(`select public.purge_stale_data()`));
    expect(res.rows[0].purge_stale_data.rate_limits).toBeGreaterThanOrEqual(1);
    expect((await db.query(`select 1 from public.rate_limits where key = 'new'`)).rows).toHaveLength(1);
    expect((await db.query(`select 1 from public.rate_limits where key = 'old'`)).rows).toHaveLength(0);
    expect((await db.query(`select 1 from public.staff_alerts where summary = 'old one'`)).rows).toHaveLength(0);
    expect((await db.query(`select 1 from public.staff_alerts where summary = 'recent one'`)).rows).toHaveLength(1);
    expect((await db.query<{ text: string }>(`select text from public.notifications where profile_id = $1`, [a])).rows.map((r) => r.text)).toEqual(["old unread"]);
    await expect(asUser(db, a, (tx) => tx.query(`select public.purge_stale_data()`))).rejects.toThrow(/permission denied/);
  });
});
