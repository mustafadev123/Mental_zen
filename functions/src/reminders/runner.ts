import {
  DocumentReference,
  FieldValue,
  Firestore,
  Timestamp,
} from "firebase-admin/firestore";

import {
  decide,
  dueSlots,
  Goal,
  parseSettings,
  PastSend,
  ReminderSettings,
} from "./policy";

/** Delivers one reminder to a user's devices. */
export interface ReminderSender {
  send(
    tokens: string[],
    goal: Goal,
    logId: string,
  ): Promise<{delivered: number; invalidTokens: string[]}>;
}

export interface RunSummary {
  sent: number;
  suppressed: number;
}

const ALREADY_EXISTS = 6;

/**
 * One scheduler run. Safe to repeat: every slot has one log document
 * (users/{uid}/reminderLog/{yyyy-mm-dd}_{HHmm}) created with create(), so
 * a slot is decided, and a reminder sent, at most once.
 */
export async function runReminders(
  db: Firestore,
  now: Date,
  sender: ReminderSender,
): Promise<RunSummary> {
  const summary: RunSummary = {sent: 0, suppressed: 0};
  const enabled = await db
    .collectionGroup("settings")
    .where("enabled", "==", true)
    .get();
  for (const doc of enabled.docs) {
    const userRef = doc.ref.parent.parent;
    if (doc.id !== "reminders" || !userRef) continue;
    const settings = parseSettings(doc.data());
    if (!settings) continue;
    try {
      await runForUser(userRef, doc.ref, settings, now, sender, summary);
    } catch (error) {
      // One user's failure never blocks everyone else's reminders.
      console.error("reminders: user run failed", userRef.id, error);
    }
  }
  return summary;
}

async function runForUser(
  userRef: DocumentReference,
  settingsRef: DocumentReference,
  settings: ReminderSettings,
  now: Date,
  sender: ReminderSender,
  summary: RunSummary,
): Promise<void> {
  for (const slot of dueSlots(now, settings)) {
    const logRef = userRef.collection("reminderLog").doc(slot.logId);
    if ((await logRef.get()).exists) continue;

    const recent = await userRef
      .collection("reminderLog")
      .orderBy("createdAt", "desc")
      .limit(30)
      .get();
    let sentToday = 0;
    const sentBeforeToday: PastSend[] = [];
    for (const event of recent.docs) {
      const data = event.data();
      if (data.action !== "sent" || typeof data.localDate !== "string") {
        continue;
      }
      if (data.localDate === slot.localDate) {
        sentToday++;
      } else if (data.localDate < slot.localDate) {
        sentBeforeToday.push({
          localDate: data.localDate,
          createdAt: (data.createdAt as Timestamp).toDate(),
        });
      }
    }

    const dates = [
      slot.localDate,
      ...new Set(sentBeforeToday.slice(0, 5).map((s) => s.localDate)),
    ];
    const activity = await activityOn(userRef, dates);
    const today = activity.get(slot.localDate)!;
    const decision = decide(settings, slot, {
      sentToday,
      sentBeforeToday,
      activeDates: new Set(
        dates.filter((d) => activity.get(d)!.mood || activity.get(d)!.entry),
      ),
      goalMetToday: settings.goal === "check_in" ? today.mood :
        settings.goal === "journal" ? today.entry :
          today.mood || today.entry,
    });
    if (!decision) continue;

    try {
      await logRef.create({
        localDate: slot.localDate,
        time: slot.time,
        goal: settings.goal,
        action: decision.action,
        reason: decision.reason,
        sentToday: decision.sentToday,
        dailyCap: settings.dailyCap,
        quietStart: settings.quietStart,
        quietEnd: settings.quietEnd,
        ignoredInARow: decision.ignoredInARow,
        scheduledFor: Timestamp.fromDate(slot.at),
        createdAt: Timestamp.fromDate(now),
      });
    } catch (error) {
      // Another run already took this slot.
      if ((error as {code?: number}).code === ALREADY_EXISTS) continue;
      throw error;
    }

    if (decision.action === "suppressed") {
      summary.suppressed++;
      continue;
    }
    const result = await sender.send(settings.tokens, settings.goal, slot.logId);
    if (result.invalidTokens.length > 0) {
      await settingsRef.update({
        tokens: FieldValue.arrayRemove(...result.invalidTokens),
      });
    }
    if (result.delivered === 0) {
      await logRef.update({
        action: "suppressed",
        reason: "no_device",
        sentToday: decision.sentToday - 1,
      });
      summary.suppressed++;
    } else {
      summary.sent++;
    }
  }
}

/** Whether each local day has a check-in and/or a journal entry. */
async function activityOn(
  userRef: DocumentReference,
  dates: string[],
): Promise<Map<string, {mood: boolean; entry: boolean}>> {
  const result = new Map<string, {mood: boolean; entry: boolean}>();
  await Promise.all(dates.map(async (date) => {
    const [mood, entries] = await Promise.all([
      userRef.collection("moods").doc(date).get(),
      userRef.collection("entries").where("localDate", "==", date).limit(1)
        .get(),
    ]);
    result.set(date, {mood: mood.exists, entry: !entries.empty});
  }));
  return result;
}
