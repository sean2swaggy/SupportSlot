import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createTestDb, type Db } from "./harness";

let db: Db;
beforeAll(async () => { db = await createTestDb(); }, 60_000);
afterAll(async () => db.close());

describe("migration 0016: policies and indexes", () => {
  it("no policy calls auth.uid() or auth.role() outside a (select …) wrapper", async () => {
    const rows = (await db.query<{ tablename: string; policyname: string; text: string }>(
      `select tablename, policyname, coalesce(qual, '') || ' ' || coalesce(with_check, '') as text
       from pg_policies where schemaname = 'public'`
    )).rows;
    expect(rows.length).toBeGreaterThan(40);
    const bare = rows.filter((r) => {
      const stripped = r.text
        .replaceAll("( SELECT auth.uid() AS uid)", "")
        .replaceAll("( SELECT auth.role() AS role)", "");
      return /auth\.(uid|role)\(\)/.test(stripped);
    });
    expect(bare.map((r) => `${r.tablename}: ${r.policyname}`)).toEqual([]);
  });

  it("the three staff foreign keys are indexed", async () => {
    const rows = (await db.query<{ indexname: string }>(
      `select indexname from pg_indexes where schemaname = 'public'
       and indexname in ('admin_audit_log_actor_id_idx', 'reports_reviewed_by_idx', 'support_requests_handled_by_idx')`
    )).rows;
    expect(rows).toHaveLength(3);
  });
});
