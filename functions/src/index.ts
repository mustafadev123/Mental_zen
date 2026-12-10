import {initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {getFirestore} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {defineSecret} from "firebase-functions/params";
import {onSchedule} from "firebase-functions/v2/scheduler";

import {deleteAccount} from "./account/delete";
import {analyzeWellness, Consent} from "./insights/analyze";
import {openAiModel} from "./insights/model";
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

/**
 * "Delete all my data" (typed DELETE in the app): removes every document
 * under users/{uid} and the Auth user. Idempotent, so the app can retry.
 * Only the caller's own account can be deleted.
 */
export const deleteMyAccount = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in first.");
  }
  const result = await deleteAccount(getFirestore(), getAuth(), uid);
  // The uid only: no personal data in logs.
  console.log("account: deleted", {uid, authDeleted: result.authDeleted});
  return {deleted: true};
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

/** OpenAI key: Secret Manager when deployed, .secret.local in the emulator. */
const openAiKey = defineSecret("OPENAI_API_KEY");

/**
 * Analyzer B of Wellness Insights. Receives text already redacted on the
 * device, checks consent and crisis language, calls the model with a strict
 * schema and filters every card. Kill switch: INSIGHTS_MODEL_ENABLED=false
 * in functions/.env; the model name is OPENAI_MODEL.
 */
export const analyzeWellnessEntries = onCall(
  {secrets: [openAiKey], timeoutSeconds: 60},
  (request) => analyzeWellness(
    {
      async consent(uid) {
        const profile = await getFirestore().doc(`users/${uid}`).get();
        const ai = profile.get("aiConsent") as Partial<Consent> | undefined;
        if (!profile.exists || !ai) return null;
        return {
          insights: ai.insights === true,
          insightsModel: ai.insightsModel === true,
          insightsPaused: ai.insightsPaused === true,
        };
      },
      model() {
        const key = openAiKey.value();
        const model = process.env.OPENAI_MODEL ?? "";
        if (process.env.INSIGHTS_MODEL_ENABLED === "false" || !key || !model) {
          return null;
        }
        return openAiModel({apiKey: key, model});
      },
    },
    request.auth?.uid,
    request.data,
  ),
);
