/**
 * Runs the scheduler against the Firestore emulator:
 *   firebase emulators:exec --project demo-mental-zen --only firestore \
 *     "npm --prefix functions test"
 * Skipped when no emulator is running.
 */
import {afterAll, beforeEach, describe, expect, test} from "@jest/globals";
import {deleteApp, initializeApp} from "firebase-admin/app";
import {getFirestore, Timestamp} from "firebase-admin/firestore";

import {Goal} from "../src/reminders/policy";
import {ReminderSender, runReminders} from "../src/reminders/runner";

const emulator = process.env.FIRESTORE_EMULATOR_HOST;
const maybe = emulator ? describe : describe.skip;

maybe("runReminders (Firestore emulator)", () => {
  const app = initializeApp({projectId: "demo-mental-zen"}, "runner-test");
  const db = getFirestore(app);

  class FakeSender implements ReminderSender {
    calls: {tokens: string[]; goal: Goal; logId: string}[] = [];
    invalid: string[] = [];
    async send(tokens: string[], goal: Goal, logId: string) {
      this.calls.push({tokens, goal, logId});
      const ok = tokens.filter((t) => !this.invalid.includes(t));
      return {delivered: ok.length, invalidTokens: this.invalid};
    }
  }

  // 09:00 on Wednesday Dec 9 2026 in New York.
  const nineAm = new Date("2026-12-09T14:05:00Z");
  const settings = {
    enabled: true,
    goal: "check_in",
    times: ["09:00", "20:00"],
    days: [1, 2, 3, 4, 5, 6, 7],
    quietStart: "22:00",
    quietEnd: "07:00",
    dailyCap: 2,
    timezone: "America/New_York",
    tokens: ["token-a", "token-b"],
    updatedAt: Timestamp.now(),
  };
  const log = (uid: string, id: string) =>
    db.doc(`users/${uid}/reminderLog/${id}`).get();

  beforeEach(async () => {
    await fetch(
      `http://${emulator}/emulator/v1/projects/demo-mental-zen/databases/(default)/documents`,
      {method: "DELETE"},
    );
  });

  afterAll(() => deleteApp(app));

  test("sends once per slot and logs why, even when run twice", async () => {
    await db.doc("users/alice/settings/reminders").set(settings);
    const sender = new FakeSender();

    expect(await runReminders(db, nineAm, sender))
      .toEqual({sent: 1, suppressed: 0});
    expect(await runReminders(db, nineAm, sender))
      .toEqual({sent: 0, suppressed: 0});

    expect(sender.calls).toEqual([{
      tokens: ["token-a", "token-b"],
      goal: "check_in",
      logId: "2026-12-09_0900",
    }]);
    const event = (await log("alice", "2026-12-09_0900")).data()!;
    expect(event).toMatchObject({
      localDate: "2026-12-09",
      time: "09:00",
      action: "sent",
      reason: null,
      sentToday: 1,
      dailyCap: 2,
      ignoredInARow: 0,
    });
  });

  test("a check-in today suppresses the reminder as goal met", async () => {
    await db.doc("users/bob/settings/reminders").set(settings);
    await db.doc("users/bob/moods/2026-12-09").set({score: 4});
    const sender = new FakeSender();

    expect(await runReminders(db, nineAm, sender))
      .toEqual({sent: 0, suppressed: 1});
    expect(sender.calls).toHaveLength(0);
    expect((await log("bob", "2026-12-09_0900")).data()?.reason)
      .toBe("goal_met");
  });

  test("three unanswered reminders pause; journaling counts as answering",
    async () => {
      await db.doc("users/cara/settings/reminders").set(settings);
      for (const [date, hour] of [
        ["2026-12-08", "20"], ["2026-12-08", "09"], ["2026-12-07", "09"],
      ]) {
        await db.doc(`users/cara/reminderLog/${date}_${hour}00`).set({
          localDate: date,
          action: "sent",
          createdAt: Timestamp.fromDate(new Date(`${date}T${hour}:00:00Z`)),
        });
      }
      const sender = new FakeSender();
      await runReminders(db, nineAm, sender);
      expect((await log("cara", "2026-12-09_0900")).data())
        .toMatchObject({action: "suppressed", reason: "paused",
          ignoredInARow: 3});

      // An entry on Dec 8 means those reminders were answered.
      await db.doc("users/dan/settings/reminders").set(settings);
      for (const [date, hour] of [
        ["2026-12-08", "20"], ["2026-12-08", "09"], ["2026-12-07", "09"],
      ]) {
        await db.doc(`users/dan/reminderLog/${date}_${hour}00`).set({
          localDate: date,
          action: "sent",
          createdAt: Timestamp.fromDate(new Date(`${date}T${hour}:00:00Z`)),
        });
      }
      await db.collection("users/dan/entries").add({localDate: "2026-12-08"});
      await runReminders(db, nineAm, sender);
      expect((await log("dan", "2026-12-09_0900")).data()?.action)
        .toBe("sent");
    });

  test("stale tokens are removed; no delivery is logged as no device",
    async () => {
      await db.doc("users/erin/settings/reminders")
        .set({...settings, tokens: ["dead"]});
      const sender = new FakeSender();
      sender.invalid = ["dead"];

      expect(await runReminders(db, nineAm, sender))
        .toEqual({sent: 0, suppressed: 1});
      expect((await db.doc("users/erin/settings/reminders").get())
        .data()?.tokens).toEqual([]);
      expect((await log("erin", "2026-12-09_0900")).data())
        .toMatchObject({action: "suppressed", reason: "no_device",
          sentToday: 0});
    });

  test("disabled or invalid settings are ignored", async () => {
    await db.doc("users/fay/settings/reminders")
      .set({...settings, enabled: false});
    await db.doc("users/gus/settings/reminders")
      .set({...settings, timezone: "Not/AZone"});
    await db.doc("users/hal/settings/other").set(settings);
    const sender = new FakeSender();

    expect(await runReminders(db, nineAm, sender))
      .toEqual({sent: 0, suppressed: 0});
    expect(sender.calls).toHaveLength(0);
  });
});
