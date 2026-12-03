import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { applyRest, asService, asUser, createTestDb, makeArtist, makePromoter, type Db } from "./harness";

let db: Db;
beforeAll(async () => { db = await createTestDb(); }, 60_000);
afterAll(async () => db.close());

describe("migration 0022: the Gig diary is gone", () => {
  it("the table is removed and the data export no longer mentions it", async () => {
    expect((await db.query(`select to_regclass('public.gig_diary_entries') as t`)).rows[0]).toEqual({ t: null });
    const a = await makeArtist(db);
    const exported = (await asUser(db, a, (tx) => tx.query<{ export_my_data: Record<string, unknown> }>(`select public.export_my_data()`))).rows[0].export_my_data;
    expect(Object.keys(exported)).not.toContain("gig_diary");
    expect(Object.keys(exported)).toEqual(expect.arrayContaining(["reviews_written", "reviews_received", "saved_searches", "team"]));
  });

  it("only the Team plan can be recorded as a purchase", async () => {
    const p = await makePromoter(db);
    await asService(db, (tx) => tx.query(`select public.apply_entitlement($1, 'team', 'tx-1', 'active', null)`, [p]));
    await expect(asService(db, (tx) => tx.query(`select public.apply_entitlement($1, 'gig_diary', 'tx-2', 'active', null)`, [p]))).rejects.toThrow(/unknown product/);
    await expect(db.query(`insert into public.entitlements (profile_id, product, original_transaction_id) values ($1, 'gig_diary', 'tx-3')`, [p])).rejects.toThrow();
  });

  it("upgrading a project that already holds diary data removes it cleanly and keeps everything else", async () => {
    const old = await createTestDb({ upTo: "0021_advisor_cleanups.sql" });
    const artist = await makeArtist(old);
    await old.query(`insert into public.gig_diary_entries (artist_id, show_date, venue) values ($1, '2026-05-01', 'The Old Hall')`, [artist]);
    await old.query(`insert into public.entitlements (profile_id, product, original_transaction_id) values ($1, 'gig_diary', 'old-diary'), ($1, 'team', 'old-team')`, [artist]);
    await applyRest(old, "0021_advisor_cleanups.sql");
    expect((await old.query(`select to_regclass('public.gig_diary_entries') as t`)).rows[0]).toEqual({ t: null });
    expect((await old.query<{ product: string }>(`select product from public.entitlements order by product`)).rows).toEqual([{ product: "team" }]);
    expect((await old.query(`select 1 from public.artists where id = $1`, [artist])).rows).toHaveLength(1);
    await old.close();
  });
});
