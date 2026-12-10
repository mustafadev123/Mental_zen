import {initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {getFirestore} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {onSchedule} from "firebase-functions/v2/scheduler";

import {notificationFor, RUN_INTERVAL_MINUTES} from "./reminders/policy";
import {ReminderSender, runReminders} from "./reminders/runner";

initializeApp();

/**
 * A real, authenticated readiness check for emulator and deployment
 * verification. It performs no reads or writes of private wellness data.
 */
export const ping = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Authentication is required.");
  }

  await getAuth().getUser(request.auth.uid);
  return {ok: true};
});

const STALE_TOKEN_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument",
]);

/** FCM delivery. The message carries no personal or wellness data. */
const fcmSender: ReminderSender = {
  async send(tokens, goal, logId) {
    const response = await getMessaging().sendEachForMulticast({
      tokens,
      notification: notificationFor(goal),
      data: {type: "reminder", goal, logId},
      android: {priority: "normal"},
    });
    const invalidTokens = response.responses.flatMap((r, i) =>
      !r.success && STALE_TOKEN_CODES.has(r.error?.code ?? "") ?
        [tokens[i]] : []);
    return {delivered: response.successCount, invalidTokens};
  },
};

/**
 * Reminder scheduler: decides every due slot (send or suppress, with the
 * reason) and writes users/{uid}/reminderLog. Clients cannot write the log.
 */
export const sendReminders = onSchedule(
  {
    schedule: `every ${RUN_INTERVAL_MINUTES} minutes`,
    timeZone: "Etc/UTC",
    retryCount: 0,
  },
  async () => {
    const summary = await runReminders(getFirestore(), new Date(), fcmSender);
    console.log("reminders: run complete", summary);
  },
);
