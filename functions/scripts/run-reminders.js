#!/usr/bin/env node
// Runs one pass of the reminder scheduler against the Firestore emulator.
// The Functions emulator does not fire scheduled functions by itself, and
// FCM cannot be emulated, so deliveries are simulated and printed here; the
// decisions (sent or suppressed, with the reason) are written to
// users/{uid}/reminderLog exactly as the deployed function would.
//
//   npm --prefix functions run build
//   firebase emulators:start --project demo-mental-zen   (another terminal)
//   node functions/scripts/run-reminders.js [--at 2026-12-10T14:00:00Z]
//
// --at runs the pass as if it were that time (UTC), e.g. a reminder slot.
"use strict";

const host = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:18080";
process.env.FIRESTORE_EMULATOR_HOST = host;

const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");

let runner;
try {
  runner = require("../lib/reminders/runner.js");
} catch {
  console.error("Build the functions first: npm --prefix functions run build");
  process.exit(1);
}

function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  const at = arg("at") ? new Date(arg("at")) : new Date();
  if (Number.isNaN(at.getTime())) {
    console.error("--at must be an ISO time, e.g. 2026-12-10T14:00:00Z");
    process.exit(1);
  }
  // Always the demo project: this script never touches production.
  initializeApp({projectId: "demo-mental-zen"});
  const sender = {
    async send(tokens, goal, logId) {
      console.log(`  would send "${goal}" to ${tokens.length} device(s) ` +
        `(log ${logId})`);
      return {delivered: tokens.length, invalidTokens: []};
    },
  };
  console.log(`Reminder pass at ${at.toISOString()} on ${host}`);
  const summary = await runner.runReminders(getFirestore(), at, sender);
  console.log("Summary:", summary);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
