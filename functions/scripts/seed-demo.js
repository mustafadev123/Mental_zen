// Seeds a synthetic demo account into the local emulators (demo-mental-zen)
// for demos and screenshots. Emulators only; never run against production.
//
//   npm --prefix functions run demo:seed
//
// Signs in as alex.demo@mentalzen.test / DemoPass123!, recovery passphrase
// "calm river morning" (the app asks for it on first sign-in on a device).
// About 3 weeks of check-ins and 14 journal entries, encrypted exactly like
// the app (AES-256-GCM, key wrapped with PBKDF2 like KeyWrapper). Rerunning
// replaces the account.
"use strict";
process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:18080";
process.env.FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:9099";
const {initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const crypto = require("crypto");

const EMAIL = "alex.demo@mentalzen.test";
const PASSWORD = "DemoPass123!";
const PASSPHRASE = "calm river morning";
const TZ = "America/New_York";

initializeApp({projectId: "demo-mental-zen"});
const db = getFirestore();

function seal(key, text, context) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv("aes-256-gcm", key, iv);
  c.setAAD(Buffer.from(context, "utf8"));
  const body = Buffer.concat([c.update(text, "utf8"), c.final()]);
  return {
    ciphertext: Buffer.concat([body, c.getAuthTag()]).toString("base64"),
    iv: iv.toString("base64"),
  };
}

function at(date, hour) {
  // Local EST (UTC-5) time on a YYYY-MM-DD date.
  return Timestamp.fromDate(new Date(`${date}T${String(hour).padStart(2, "0")}:00:00-05:00`));
}

// Local calendar days counted back from today.
function day(offset) {
  const now = new Date();
  const d = new Date(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate() - offset));
  return d.toISOString().slice(0, 10);
}

// [daysAgo, score, tags, note?]
const moods = [
  [1, 4, ["friends", "exercise"], "Long walk with friends after class."],
  [2, 2, ["work", "sleep"], "Late shift again, barely slept."],
  [3, 3, ["studies"]],
  [4, 4, ["exercise"]],
  [5, 2, ["work"], "Inventory count ran two hours over."],
  [6, 3, ["family"]],
  [7, 5, ["friends"], "Game night, laughed a lot."],
  [8, 2, ["work", "exams"]],
  [9, 3, ["studies"]],
  [10, 4, ["exercise", "sleep"]],
  [11, 2, ["work"]],
  [12, 3, ["family"]],
  [13, 4, ["friends"]],
  [15, 3, ["studies"]],
  [16, 2, ["work"]],
  [17, 4, ["exercise"]],
  [18, 3, ["family"]],
  [19, 3, ["studies"]],
  [20, 4, ["friends"]],
];

// [daysAgo, tags, body]
const entries = [
  [1, ["friends", "exercise"], "Walked around the lake with my study group. The weather was lovely and I felt genuinely relaxed and happy for the first time this week."],
  [2, ["work"], "Another late shift. My manager added extra tasks at the last minute and I felt frustrated, exhausted and ignored. I hate how drained work leaves me."],
  [4, ["exercise"], "Morning run felt great. Proud that I kept the habit going, and my mind felt clear and calm all day."],
  [5, ["work"], "Work was stressful and chaotic. The count ran late, everyone was tense, and I came home angry and worn out."],
  [7, ["friends"], "Board game night was wonderful. We laughed so much and I felt connected and grateful for good friends."],
  [8, ["work", "exams"], "Had to cover a shift the night before my exam. Felt anxious, tired and annoyed that work keeps taking my study time."],
  [9, ["studies"], "Reviewed two chapters for the exam. Steady progress, nothing special."],
  [11, ["work"], "Difficult day at work. A customer yelled at me and I felt upset and unappreciated for the rest of the shift."],
  [12, ["family"], "Called home. Mom asked about classes and we talked about the holidays."],
  [13, ["friends"], "Cooked dinner with friends. It was fun, warm and exactly what I needed. I felt happy and at ease."],
  [16, ["work"], "Work again felt overwhelming. Too many tasks, not enough help, and I left feeling stressed and defeated."],
  [17, ["exercise"], "Yoga class helped a lot. I felt peaceful, strong and pleasantly tired afterwards."],
  [19, ["studies"], "Library session. Finished the lab report draft and planned the week."],
  [20, ["friends"], "Coffee with a friend after class. Great conversation and lots of laughter, I felt light and cheerful."],
];

async function main() {
  const auth = getAuth();
  try {
    const old = await auth.getUserByEmail(EMAIL);
    await db.recursiveDelete(db.doc(`users/${old.uid}`));
    await auth.deleteUser(old.uid);
  } catch (e) {
    if (e.code !== "auth/user-not-found") throw e;
  }
  const user = await auth.createUser({
    email: EMAIL, password: PASSWORD, displayName: "Alex", emailVerified: true,
  });
  const uid = user.uid;
  const userDoc = db.doc(`users/${uid}`);

  // Journal key, backed up with the passphrase exactly like KeyWrapper.
  const key = crypto.randomBytes(32);
  const salt = crypto.randomBytes(16);
  const kek = crypto.pbkdf2Sync(PASSPHRASE, salt, 150000, 32, "sha256");
  const wrapIv = crypto.randomBytes(12);
  const w = crypto.createCipheriv("aes-256-gcm", kek, wrapIv);
  w.setAAD(Buffer.from("mental-zen-key-backup-v1", "utf8"));
  const wrapped = Buffer.concat([w.update(key), w.final(), w.getAuthTag()]);

  const created = at(day(21), 9);
  const batch = db.batch();
  batch.set(userDoc, {
    createdAt: created, updatedAt: created, timezone: TZ,
    aiConsent: {prompts: true, insights: false, insightsModel: false, insightsPaused: false},
  });
  batch.set(userDoc.collection("settings").doc("reminders"), {
    enabled: false, goal: "check_in", times: ["20:00"], days: [1, 2, 3, 4, 5, 6, 7],
    quietStart: "22:00", quietEnd: "07:00", dailyCap: 1, timezone: TZ, updatedAt: created,
  });
  batch.set(userDoc.collection("settings").doc("keyBackup"), {
    kdf: "PBKDF2-HMAC-SHA256", algorithm: "AES-256-GCM", iterations: 150000,
    salt: salt.toString("base64"), iv: wrapIv.toString("base64"),
    wrappedKey: wrapped.toString("base64"), updatedAt: created,
  });
  for (const [ago, score, tags, note] of moods) {
    const date = day(ago);
    const data = {
      score, tags, localDate: date, timezone: TZ,
      createdAt: at(date, 20), updatedAt: at(date, 20),
    };
    if (note) {
      const s = seal(key, note, `users/${uid}/moods/${date}/note`);
      data.noteCiphertext = s.ciphertext;
      data.noteIv = s.iv;
    }
    batch.set(userDoc.collection("moods").doc(date), data);
  }
  for (const [ago, tags, body] of entries) {
    const date = day(ago);
    const ref = userDoc.collection("entries").doc();
    const s = seal(key, body, `users/${uid}/entries/${ref.id}`);
    batch.set(ref, {
      ciphertext: s.ciphertext, iv: s.iv, tags, localDate: date,
      createdAt: at(date, 21), updatedAt: at(date, 21), version: 1,
      moodRef: moods.some((m) => m[0] === ago) ? userDoc.collection("moods").doc(date) : null,
    });
  }
  await batch.commit();
  console.log(JSON.stringify({uid, email: EMAIL, password: PASSWORD, passphrase: PASSPHRASE,
    moods: moods.length, entries: entries.length}));
}

main().catch((e) => { console.error(e); process.exit(1); });
