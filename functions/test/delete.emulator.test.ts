/**
 * Cascade deletion against the Firestore emulator:
 *   firebase emulators:exec --project demo-mental-zen --only firestore \
 *     "npm --prefix functions test"
 * Skipped when no emulator is running.
 */
import {afterAll, beforeEach, describe, expect, test} from "@jest/globals";
import {deleteApp, initializeApp} from "firebase-admin/app";
import {getFirestore, Timestamp} from "firebase-admin/firestore";

import {AccountAuth, deleteAccount} from "../src/account/delete";

const emulator = process.env.FIRESTORE_EMULATOR_HOST;
const maybe = emulator ? describe : describe.skip;

maybe("deleteAccount (Firestore emulator)", () => {
  const app = initializeApp({projectId: "demo-mental-zen"}, "delete-test");
  const db = getFirestore(app);

  class FakeAuth implements AccountAuth {
    users = new Set(["alice", "bob"]);
    failNext = false;
    async deleteUser(uid: string) {
      if (this.failNext) {
        this.failNext = false;
        throw Object.assign(new Error("unavailable"), {code: "auth/internal"});
      }
      if (!this.users.delete(uid)) {
        throw Object.assign(new Error("gone"), {code: "auth/user-not-found"});
      }
    }
  }

  async function seed(uid: string) {
    const now = Timestamp.now();
    await db.doc(`users/${uid}`).set({createdAt: now, timezone: "UTC"});
    await db.doc(`users/${uid}/entries/e1`).set({ciphertext: "x", iv: "y"});
    await db.doc(`users/${uid}/moods/2026-12-01`).set({score: 3});
    await db.doc(`users/${uid}/insights/i1`).set({key: "k"});
    await db.doc(`users/${uid}/savedResources/box-breathing`).set({
      savedAt: now,
    });
    await db.doc(`users/${uid}/reminderLog/l1`).set({outcome: "sent"});
    await db.doc(`users/${uid}/settings/reminders`).set({enabled: true});
    await db.doc(`users/${uid}/settings/keyBackup`).set({salt: "s"});
  }

  async function count(uid: string) {
    let total = (await db.doc(`users/${uid}`).get()).exists ? 1 : 0;
    for (const c of await db.doc(`users/${uid}`).listCollections()) {
      total += (await c.get()).size;
    }
    return total;
  }

  beforeEach(async () => {
    await fetch(
      `http://${emulator}/emulator/v1/projects/demo-mental-zen/databases/(default)/documents`,
      {method: "DELETE"},
    );
    await seed("alice");
    await seed("bob");
  });

  afterAll(() => deleteApp(app));

  test("removes every document and the Auth user, nobody else's", async () => {
    const auth = new FakeAuth();
    expect(await count("alice")).toBe(8);

    const result = await deleteAccount(db, auth, "alice");

    expect(result).toEqual({authDeleted: true});
    expect(await count("alice")).toBe(0);
    expect(auth.users.has("alice")).toBe(false);
    expect(await count("bob")).toBe(8);
    expect(auth.users.has("bob")).toBe(true);
  });

  test("a retry after a partial failure finishes without errors", async () => {
    const auth = new FakeAuth();
    auth.failNext = true;
    await expect(deleteAccount(db, auth, "alice")).rejects.toThrow();
    // Firestore was already cleared; Auth failed.
    expect(await count("alice")).toBe(0);
    expect(auth.users.has("alice")).toBe(true);

    expect(await deleteAccount(db, auth, "alice"))
      .toEqual({authDeleted: true});
    // And once more, with nothing left at all.
    expect(await deleteAccount(db, auth, "alice"))
      .toEqual({authDeleted: false});
  });

  test("rejects a malformed uid", async () => {
    await expect(deleteAccount(db, new FakeAuth(), "../bob"))
      .rejects.toThrow("Invalid uid.");
    expect(await count("bob")).toBe(8);
  });
});
