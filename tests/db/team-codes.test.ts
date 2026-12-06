import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { asAnon, asService, asUser, createTestDb, makeArtist, makePromoter, type Db } from "./harness";

let db: Db;
beforeAll(async () => { db = await createTestDb(); }, 60_000);
afterAll(async () => db.close());
beforeEach(async () => { await db.query(`update public.platform_settings set enforce_plans = false`); });

const call = <T = any>(user: string, fn: string, ...args: unknown[]) =>
  asUser(db, user, (tx) => tx.query<{ r: T }>(`select public.${fn}(${args.map((_, i) => `$${i + 1}`).join(", ")}) as r`, args));
const makeCode = async (owner: string) => (await call<string>(owner, "create_team_invite_code")).rows[0].r;
const emailOf = async (id: string) => (await db.query<{ email: string }>(`select email from public.profiles where id = $1`, [id])).rows[0].email;
const seed = (name: string, user: string, count: number, windowSeconds: number) =>
  db.query(
    `insert into public.rate_limits (key, window_start, count)
     values ($1, to_timestamp(floor(extract(epoch from now()) / $2) * $2), $3)
     on conflict (key, window_start) do update set count = excluded.count`,
    [`${name}:${user}`, windowSeconds, count]);
const SAME_MESSAGE = /code_invalid: that code isn't valid, or it has already been used or expired/;

describe("making and using a code", () => {
  it("an owner makes a code, a friend joins with it, and the owner is told", async () => {
    const owner = await makePromoter(db); const friend = await makePromoter(db);
    const code = await makeCode(owner);
    expect(code).toMatch(/^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$/);
    const joined = (await call(friend, "join_team_with_code", code)).rows[0].r;
    expect(joined).toEqual({ owner_name: "Test Co" });
    const team = (await asUser(db, friend, (tx) => tx.query(`select promoter_id, status from public.promoter_team_members`))).rows;
    expect(team).toEqual([{ promoter_id: owner, status: "active" }]);
    const told = (await asUser(db, owner, (tx) => tx.query<any>(`select text, href from public.notifications where type = 'team_update'`))).rows;
    expect(told).toEqual([{ text: "Test Co joined your team with an invite code.", href: "/team" }]);
  });

  it("accepts the code however it was typed", async () => {
    const owner = await makePromoter(db);
    const code = await makeCode(owner);
    const friend = await makePromoter(db);
    await call(friend, "join_team_with_code", ` ${code.slice(0, 4).toLowerCase()}-${code.slice(4).toLowerCase()} `);
    expect((await asUser(db, friend, (tx) => tx.query(`select 1 from public.promoter_team_members where status = 'active'`))).rows).toHaveLength(1);
  });

  it("works only once", async () => {
    const owner = await makePromoter(db); const a = await makePromoter(db); const b = await makePromoter(db);
    const code = await makeCode(owner);
    await call(a, "join_team_with_code", code);
    await expect(call(b, "join_team_with_code", code)).rejects.toThrow(SAME_MESSAGE);
    await expect(call(a, "join_team_with_code", code)).rejects.toThrow(SAME_MESSAGE);
  });

  it("gives the same answer for a wrong, short, expired or withdrawn code", async () => {
    const owner = await makePromoter(db); const friend = await makePromoter(db);
    const expired = await makeCode(owner);
    await db.query(`update public.team_invite_codes set expires_at = now() - interval '1 minute' where promoter_id = $1`, [owner]);
    const revoked = await makeCode(owner);
    const id = (await call<any[]>(owner, "my_team_codes")).rows[0].r.find((c: any) => c.status === "active").id;
    await call(owner, "revoke_team_invite_code", id);
    for (const bad of ["ZZZZZZZZ", "SHORT", "", "   ", expired, revoked]) {
      await expect(call(friend, "join_team_with_code", bad), bad).rejects.toThrow(SAME_MESSAGE);
    }
    expect((await asUser(db, friend, (tx) => tx.query(`select 1 from public.promoter_team_members`))).rows).toHaveLength(0);
  });

  it("turns a waiting email invitation into membership instead of failing", async () => {
    const owner = await makePromoter(db); const friend = await makePromoter(db);
    await call(owner, "invite_team_member", await emailOf(friend));
    await call(friend, "join_team_with_code", await makeCode(owner));
    expect((await asUser(db, friend, (tx) => tx.query(`select status from public.promoter_team_members`))).rows).toEqual([{ status: "active" }]);
  });
});

describe("the same rules as email invitations", () => {
  it("only a promoter can join, and nobody joins their own or a second team", async () => {
    const owner = await makePromoter(db); const other = await makePromoter(db); const artist = await makeArtist(db);
    const code = await makeCode(owner);
    await expect(call(artist, "join_team_with_code", code)).rejects.toThrow(/only promoter accounts/);
    await expect(call(owner, "join_team_with_code", code)).rejects.toThrow(/your own team/);
    // someone already on a team
    const member = await makePromoter(db);
    await call(member, "join_team_with_code", await makeCode(other));
    await expect(call(member, "join_team_with_code", code)).rejects.toThrow(/already on a team/);
    // an owner who has people can't go and join someone else
    await expect(call(other, "join_team_with_code", code)).rejects.toThrow(/run a team of your own/);
    // and the code is still good for someone else afterwards
    const fresh = await makePromoter(db);
    await call(fresh, "join_team_with_code", code);
  });

  it("a member can't make codes, and a team holds five people counting pending ones and unused codes", async () => {
    const owner = await makePromoter(db); const member = await makePromoter(db);
    await call(member, "join_team_with_code", await makeCode(owner));
    await expect(makeCode(member)).rejects.toThrow(/on someone else's team/);
    // 1 member + 4 unused codes = 5: a sixth is refused
    for (let i = 0; i < 4; i++) await makeCode(owner);
    await expect(makeCode(owner)).rejects.toThrow(/limit_reached/);
  });

  it("a full team can't be joined, even with a valid code", async () => {
    const owner = await makePromoter(db);
    const codes: string[] = [];
    for (let i = 0; i < 5; i++) codes.push(await makeCode(owner));
    for (let i = 0; i < 4; i++) await call(await makePromoter(db), "join_team_with_code", codes[i]);
    // five codes were made; four people joined; make the fifth seat go to an email invite
    const fifth = await makePromoter(db);
    await call(owner, "invite_team_member", await emailOf(fifth)).catch(() => null);   // may be refused as the code counts
    await db.query(`insert into public.promoter_team_members (promoter_id, member_id, status) values ($1, $2, 'pending') on conflict do nothing`, [owner, fifth]);
    const sixth = await makePromoter(db);
    await expect(call(sixth, "join_team_with_code", codes[4])).rejects.toThrow(/that team is full/);
  });

  it("with plan checks on, only an owner with the Team plan can make codes", async () => {
    const owner = await makePromoter(db);
    await db.query(`update public.platform_settings set enforce_plans = true`);
    await expect(makeCode(owner)).rejects.toThrow(/plan_required/);
    await asService(db, (tx) => tx.query(`select public.apply_entitlement($1, 'team', 'codes-1', 'active', null)`, [owner]));
    expect(await makeCode(owner)).toHaveLength(8);
  });
});

describe("the code stays secret and guessing is limited", () => {
  it("the code is never stored and nobody can read the table", async () => {
    const owner = await makePromoter(db);
    const code = await makeCode(owner);
    const stored = (await db.query<{ code_hash: string }>(`select code_hash from public.team_invite_codes where promoter_id = $1`, [owner])).rows[0].code_hash;
    expect(stored).not.toContain(code);
    expect(stored).toMatch(/^[0-9a-f]{64}$/);
    await expect(asUser(db, owner, (tx) => tx.query(`select * from public.team_invite_codes`))).rejects.toThrow(/permission denied/);
    await expect(asAnon(db, (tx) => tx.query(`select * from public.team_invite_codes`))).rejects.toThrow(/permission denied/);
    await expect(asAnon(db, (tx) => tx.query(`select public.join_team_with_code('ABCDEFGH')`))).rejects.toThrow(/permission denied/);
    const list = JSON.stringify((await call(owner, "my_team_codes")).rows[0].r);
    expect(list).not.toContain(code);
  });

  it("only ten tries an hour, thirty a day", async () => {
    const friend = await makePromoter(db);
    await seed("team-join", friend, 10, 3600);
    await expect(call(friend, "join_team_with_code", "ABCDEFGH")).rejects.toThrow(/rate_limited/);
    const other = await makePromoter(db);
    await seed("team-join-day", other, 30, 86400);
    await expect(call(other, "join_team_with_code", "ABCDEFGH")).rejects.toThrow(/rate_limited/);
  });

  it("an owner sees the status of their codes, nobody else does, and only the owner can withdraw one", async () => {
    const owner = await makePromoter(db); const friend = await makePromoter(db); const stranger = await makePromoter(db);
    const used = await makeCode(owner);
    await call(friend, "join_team_with_code", used);
    await makeCode(owner);
    const list = (await call<any[]>(owner, "my_team_codes")).rows[0].r;
    expect(list.map((c: any) => c.status).sort()).toEqual(["active", "used"]);
    expect(list.find((c: any) => c.status === "used").used_by_name).toBe("Test Co");
    expect((await call<any[]>(stranger, "my_team_codes")).rows[0].r).toEqual([]);
    const active = list.find((c: any) => c.status === "active");
    await expect(call(stranger, "revoke_team_invite_code", active.id)).rejects.toThrow(/no longer open/);
    await expect(call(owner, "revoke_team_invite_code", list.find((c: any) => c.status === "used").id)).rejects.toThrow(/no longer open/);
    await call(owner, "revoke_team_invite_code", active.id);
    expect((await call<any[]>(owner, "my_team_codes")).rows[0].r.map((c: any) => c.status).sort()).toEqual(["revoked", "used"]);
  });

  it("the nightly clean-up removes old finished codes and keeps recent and live ones", async () => {
    const owner = await makePromoter(db);
    const live = await makeCode(owner);
    await makeCode(owner);
    await db.query(`update public.team_invite_codes set expires_at = now() - interval '100 days', created_at = now() - interval '107 days'
                     where id = (select id from public.team_invite_codes where promoter_id = $1 order by created_at limit 1)`, [owner]);
    const res = await asService(db, (tx) => tx.query<{ purge_stale_data: Record<string, number> }>(`select public.purge_stale_data()`));
    expect(res.rows[0].purge_stale_data.team_invite_codes).toBe(1);
    expect((await db.query(`select 1 from public.team_invite_codes where promoter_id = $1`, [owner])).rows).toHaveLength(1);
    expect(live).toHaveLength(8);
  });
});
