import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { asUser, createTestDb, makeArtist, makePromoter, signUp, type Db } from "./harness";

// The email tick: copied from Auth by the database, never written by the app.
let db: Db;

beforeAll(async () => {
  db = await createTestDb();
}, 60_000);

afterAll(async () => {
  await db?.close();
});

const flag = async (table: "artists" | "promoters", id: string) =>
  (await db.query<{ email_verified: boolean }>(`select email_verified from public.${table} where id = $1`, [id])).rows[0].email_verified;

describe("email verified tick", () => {
  it("is on for artists and promoters whose email is confirmed", async () => {
    expect(await flag("artists", await makeArtist(db))).toBe(true);
    expect(await flag("promoters", await makePromoter(db))).toBe(true);
  });

  it("is off until the email is confirmed, then turns on by itself", async () => {
    const id = await signUp(db, "artist");
    await db.query(`update auth.users set email_confirmed_at = null where id = $1`, [id]);
    await db.query(
      `insert into public.artists (id, handle, name, location, location_country, location_source, genres)
       values ($1, $2, 'Unconfirmed', 'London', 'England', 'manual', '{Indie}')`,
      [id, `unconfirmed-${id.slice(0, 8)}`]
    );
    expect(await flag("artists", id)).toBe(false);
    await db.query(`update auth.users set email_confirmed_at = now() where id = $1`, [id]);
    expect(await flag("artists", id)).toBe(true);
  });

  it("cannot be set from the app, by update or by insert", async () => {
    const id = await signUp(db, "artist");
    await db.query(`update auth.users set email_confirmed_at = null where id = $1`, [id]);
    await asUser(db, id, (tx) =>
      tx.query(
        `insert into public.artists (id, handle, name, location, location_country, location_source, genres, email_verified)
         values ($1, $2, 'Faker', 'London', 'England', 'manual', '{Indie}', true)`,
        [id, `faker-${id.slice(0, 8)}`]
      )
    );
    expect(await flag("artists", id)).toBe(false);
    await asUser(db, id, (tx) => tx.query(`update public.artists set email_verified = true, bio = 'x' where id = $1`, [id]));
    expect(await flag("artists", id)).toBe(false);
  });
});
