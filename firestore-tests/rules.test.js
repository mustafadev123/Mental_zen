// Firestore security rules tests. Run against the emulator:
//   firebase emulators:exec --only firestore "npm --prefix firestore-tests test"
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
} from 'firebase/firestore';

const IV = 'AAAAAAAAAAAAAAAA'; // 12 bytes, base64
let env;

const dateId = (offsetDays = 0) => {
  const d = new Date(Date.now() + offsetDays * 86_400_000);
  return d.toISOString().slice(0, 10);
};
const today = dateId();

const db = (uid) =>
  uid ? env.authenticatedContext(uid).firestore() : env.unauthenticatedContext().firestore();

const entry = (overrides = {}) => ({
  ciphertext: 'c2VhbGVkIGJvZHkgd2l0aCB0YWc=',
  iv: IV,
  tags: ['exams'],
  localDate: today,
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
  version: 1,
  ...overrides,
});

const mood = (overrides = {}) => ({
  score: 3,
  tags: ['sleep'],
  localDate: today,
  timezone: 'America/New_York',
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
  ...overrides,
});

/** Writes a document directly, bypassing rules (test setup only). */
const seed = (path, data) =>
  env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-mental-zen',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 18080,
    },
  });
});

beforeEach(() => env.clearFirestore());
after(() => env.cleanup());

describe('ownership', () => {
  test('a user can create and read their own entry', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, 'users/alice/entries/e1'), entry()));
    await assertSucceeds(getDoc(doc(alice, 'users/alice/entries/e1')));
  });

  test("another account cannot read a user's entries or moods", async () => {
    await seed('users/alice/entries/e1', entry({ createdAt: Timestamp.now(), updatedAt: Timestamp.now() }));
    await seed(`users/alice/moods/${today}`, mood({ createdAt: Timestamp.now(), updatedAt: Timestamp.now() }));
    const bob = db('bob');
    await assertFails(getDoc(doc(bob, 'users/alice/entries/e1')));
    await assertFails(getDoc(doc(bob, `users/alice/moods/${today}`)));
    await assertFails(getDoc(doc(bob, 'users/alice')));
  });

  test('signed-out clients cannot read anything private', async () => {
    await seed('users/alice/entries/e1', entry({ createdAt: Timestamp.now(), updatedAt: Timestamp.now() }));
    await assertFails(getDoc(doc(db(null), 'users/alice/entries/e1')));
  });

  test("another account cannot write into a user's data", async () => {
    await assertFails(setDoc(doc(db('bob'), 'users/alice/entries/e1'), entry()));
    await assertFails(setDoc(doc(db('bob'), `users/alice/moods/${today}`), mood()));
  });
});

describe('journal entries', () => {
  test('plaintext body fields are rejected', async () => {
    await assertFails(
      setDoc(doc(db('alice'), 'users/alice/entries/e1'), entry({ body: 'my secret' })),
    );
  });

  test('ciphertext and a 12-byte IV are required', async () => {
    const alice = db('alice');
    const { ciphertext, ...noCiphertext } = entry();
    await assertFails(setDoc(doc(alice, 'users/alice/entries/e1'), noCiphertext));
    await assertFails(setDoc(doc(alice, 'users/alice/entries/e2'), entry({ iv: 'short' })));
  });

  test('new entries start at version 1 with server timestamps', async () => {
    const alice = db('alice');
    await assertFails(setDoc(doc(alice, 'users/alice/entries/e1'), entry({ version: 2 })));
    await assertFails(
      setDoc(doc(alice, 'users/alice/entries/e2'), entry({ createdAt: Timestamp.fromMillis(0) })),
    );
  });

  test('each save must be exactly the next version', async () => {
    const alice = db('alice');
    const ref = doc(alice, 'users/alice/entries/e1');
    await assertSucceeds(setDoc(ref, entry()));
    const next = (version) => ({
      ciphertext: 'bmV3ZXIgdGV4dA==',
      iv: IV,
      updatedAt: serverTimestamp(),
      version,
    });
    await assertFails(updateDoc(ref, next(1)));
    await assertFails(updateDoc(ref, next(3)));
    await assertSucceeds(updateDoc(ref, next(2)));
  });

  test('createdAt cannot change on update', async () => {
    const alice = db('alice');
    const ref = doc(alice, 'users/alice/entries/e1');
    await assertSucceeds(setDoc(ref, entry()));
    await assertFails(
      updateDoc(ref, { createdAt: Timestamp.fromMillis(0), updatedAt: serverTimestamp(), version: 2 }),
    );
  });

  test('tags: at most 5, each 1-20 characters', async () => {
    const alice = db('alice');
    await assertFails(
      setDoc(doc(alice, 'users/alice/entries/e1'), entry({ tags: ['a', 'b', 'c', 'd', 'e', 'f'] })),
    );
    await assertFails(
      setDoc(doc(alice, 'users/alice/entries/e2'), entry({ tags: ['x'.repeat(21)] })),
    );
    await assertFails(setDoc(doc(alice, 'users/alice/entries/e3'), entry({ tags: [''] })));
    await assertSucceeds(
      setDoc(doc(alice, 'users/alice/entries/e4'), entry({ tags: ['a', 'b', 'c', 'd', 'x'.repeat(20)] })),
    );
  });

  test('entries cannot be dated in the future', async () => {
    await assertFails(
      setDoc(doc(db('alice'), 'users/alice/entries/e1'), entry({ localDate: dateId(3) })),
    );
  });

  test('moodRef may only point to the same user and day', async () => {
    const alice = db('alice');
    await assertSucceeds(
      setDoc(
        doc(alice, 'users/alice/entries/e1'),
        entry({ moodRef: doc(alice, `users/alice/moods/${today}`) }),
      ),
    );
    await assertFails(
      setDoc(
        doc(alice, 'users/alice/entries/e2'),
        entry({ moodRef: doc(alice, `users/bob/moods/${today}`) }),
      ),
    );
    await assertFails(
      setDoc(
        doc(alice, 'users/alice/entries/e3'),
        entry({ moodRef: doc(alice, `users/alice/moods/${dateId(-1)}`) }),
      ),
    );
  });

  test('the owner can delete an entry', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, 'users/alice/entries/e1'), entry()));
    await assertSucceeds(deleteDoc(doc(alice, 'users/alice/entries/e1')));
  });
});

describe('mood check-ins', () => {
  test('one per local day: the document id must equal localDate', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, `users/alice/moods/${today}`), mood()));
    await assertFails(setDoc(doc(alice, 'users/alice/moods/not-a-date'), mood()));
    await assertFails(
      setDoc(doc(alice, `users/alice/moods/${dateId(-1)}`), mood({ localDate: today })),
    );
  });

  test('scores outside 1-5 are rejected', async () => {
    const alice = db('alice');
    for (const score of [0, 6, 2.5]) {
      await assertFails(setDoc(doc(alice, `users/alice/moods/${today}`), mood({ score })));
    }
  });

  test('future-dated check-ins are rejected', async () => {
    const future = dateId(3);
    await assertFails(
      setDoc(doc(db('alice'), `users/alice/moods/${future}`), mood({ localDate: future })),
    );
  });

  test('timezone must look like an IANA name', async () => {
    const alice = db('alice');
    await assertFails(
      setDoc(doc(alice, `users/alice/moods/${today}`), mood({ timezone: 'not a zone!' })),
    );
    await assertSucceeds(
      setDoc(doc(alice, `users/alice/moods/${today}`), mood({ timezone: 'America/Port-au-Prince' })),
    );
  });

  test('an encrypted note needs both ciphertext and IV', async () => {
    const alice = db('alice');
    await assertFails(
      setDoc(doc(alice, `users/alice/moods/${today}`), mood({ noteCiphertext: 'abc=' })),
    );
    await assertSucceeds(
      setDoc(doc(alice, `users/alice/moods/${today}`), mood({ noteCiphertext: 'abc=', noteIv: IV })),
    );
  });

  test('a second check-in the same day edits the first, keeping createdAt', async () => {
    const alice = db('alice');
    const ref = doc(alice, `users/alice/moods/${today}`);
    await assertSucceeds(setDoc(ref, mood()));
    await assertSucceeds(setDoc(ref, { score: 4, updatedAt: serverTimestamp() }, { merge: true }));
    await assertFails(
      setDoc(ref, { createdAt: Timestamp.fromMillis(0), updatedAt: serverTimestamp() }, { merge: true }),
    );
  });
});

describe('profile and server-owned data', () => {
  const profile = () => ({
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    timezone: 'America/New_York',
    aiConsent: { prompts: true, insights: false },
  });

  test('profile schema is enforced; only the owner can delete it', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, 'users/alice'), profile()));
    await assertFails(setDoc(doc(alice, 'users/alice'), { ...profile(), role: 'admin' }));
    await assertFails(deleteDoc(doc(db('bob'), 'users/alice')));
    await assertSucceeds(deleteDoc(doc(alice, 'users/alice')));
  });

  test('clients cannot write the reminder log', async () => {
    const alice = db('alice');
    await assertFails(setDoc(doc(alice, 'users/alice/reminderLog/r1'), { action: 'sent' }));
  });
});

describe('insights (prompt feedback)', () => {
  const path = `users/alice/insights/${today}_low_tag-exams`;
  const insight = (overrides = {}) => ({
    key: 'low_tag-exams',
    type: 'low_tag',
    text: 'Days tagged "exams" were more often low days for you. What tends to happen on those days?',
    basis: 'Low mood on 4 of 5 days tagged exams, vs. 6 of 14 overall.',
    confidence: 'high',
    source: 'pattern',
    localDate: today,
    feedback: 'helpful',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  });

  test('the owner can record feedback; others cannot', async () => {
    await assertSucceeds(setDoc(doc(db('alice'), path), insight()));
    await assertFails(getDoc(doc(db('bob'), path)));
    await assertFails(setDoc(doc(db('bob'), `users/alice/insights/x`), insight()));
  });

  test('schema: types, sources, confidence and feedback values', async () => {
    const alice = db('alice');
    await assertFails(setDoc(doc(alice, path), insight({ type: 'diagnosis' })));
    await assertFails(setDoc(doc(alice, path), insight({ source: 'gpt' })));
    await assertFails(setDoc(doc(alice, path), insight({ confidence: 'certain' })));
    await assertFails(setDoc(doc(alice, path), insight({ feedback: 'love it' })));
    await assertFails(setDoc(doc(alice, path), insight({ body: 'journal text' })));
    await assertFails(setDoc(doc(alice, path), insight({ localDate: dateId(3) })));
    await assertFails(setDoc(doc(alice, path), insight({ text: 'x'.repeat(401) })));
  });

  test('only the feedback can change, and insights can be deleted', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, path), insight()));
    await assertSucceeds(
      updateDoc(doc(alice, path), { feedback: 'not_helpful', updatedAt: serverTimestamp() }),
    );
    await assertFails(
      updateDoc(doc(alice, path), { text: 'Changed?', updatedAt: serverTimestamp() }),
    );
    await assertSucceeds(deleteDoc(doc(alice, path)));
  });
});

describe('saved resources and the resource catalog', () => {
  const path = 'users/alice/savedResources/box-breathing';

  test('the owner can save, save again and remove a bookmark', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, path), { savedAt: serverTimestamp() }));
    await assertSucceeds(setDoc(doc(alice, path), { savedAt: serverTimestamp() }));
    await assertSucceeds(getDoc(doc(alice, path)));
    await assertSucceeds(deleteDoc(doc(alice, path)));
  });

  test('others cannot read or write bookmarks', async () => {
    await assertSucceeds(setDoc(doc(db('alice'), path), { savedAt: serverTimestamp() }));
    await assertFails(getDoc(doc(db('bob'), path)));
    await assertFails(setDoc(doc(db('bob'), path), { savedAt: serverTimestamp() }));
    await assertFails(deleteDoc(doc(db('bob'), path)));
    await assertFails(getDoc(doc(db(null), path)));
  });

  test('a bookmark holds only a server savedAt and a plain id', async () => {
    const alice = db('alice');
    await assertFails(setDoc(doc(alice, path), { savedAt: Timestamp.fromMillis(0) }));
    await assertFails(
      setDoc(doc(alice, path), { savedAt: serverTimestamp(), note: 'private' }),
    );
    await assertFails(setDoc(doc(alice, path), {}));
    await assertFails(
      setDoc(doc(alice, 'users/alice/savedResources/Bad_Id!'), { savedAt: serverTimestamp() }),
    );
  });

  test('resources are readable when signed in and never writable', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'resources/box-breathing'), { title: 'Box breathing' });
    });
    await assertSucceeds(getDoc(doc(db('alice'), 'resources/box-breathing')));
    await assertFails(getDoc(doc(db(null), 'resources/box-breathing')));
    await assertFails(setDoc(doc(db('alice'), 'resources/new'), { title: 'Mine' }));
    await assertFails(deleteDoc(doc(db('alice'), 'resources/box-breathing')));
  });
});

describe('reminder settings and log', () => {
  const path = 'users/alice/settings/reminders';
  const settings = (overrides = {}) => ({
    enabled: true,
    goal: 'check_in',
    times: ['09:00', '20:00'],
    days: [1, 2, 3, 4, 5],
    quietStart: '22:00',
    quietEnd: '07:00',
    dailyCap: 2,
    timezone: 'America/New_York',
    updatedAt: serverTimestamp(),
    ...overrides,
  });

  test('the owner can save valid settings, register a device and resume', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, path), settings()));
    await assertSucceeds(
      setDoc(doc(alice, path), settings({ tokens: ['fcm-token'], resumedAt: serverTimestamp() })),
    );
    await assertSucceeds(getDoc(doc(alice, path)));
    await assertFails(getDoc(doc(db('bob'), path)));
    await assertFails(setDoc(doc(db('bob'), path), settings()));
  });

  test('schema: goal, times, days, quiet hours and the cap of 2', async () => {
    const alice = db('alice');
    await assertFails(setDoc(doc(alice, path), settings({ goal: 'streak' })));
    await assertFails(setDoc(doc(alice, path), settings({ times: [] })));
    await assertFails(setDoc(doc(alice, path), settings({ times: ['9:00'] })));
    await assertFails(setDoc(doc(alice, path), settings({ times: ['09:00', '09:00'] })));
    await assertFails(
      setDoc(doc(alice, path), settings({ times: ['08:00', '12:00', '18:00'] })),
    );
    await assertFails(setDoc(doc(alice, path), settings({ days: [] })));
    await assertFails(setDoc(doc(alice, path), settings({ days: [0, 8] })));
    await assertFails(setDoc(doc(alice, path), settings({ quietEnd: '22:00' })));
    await assertFails(setDoc(doc(alice, path), settings({ quietStart: '25:00' })));
    await assertFails(setDoc(doc(alice, path), settings({ dailyCap: 3 })));
    await assertFails(setDoc(doc(alice, path), settings({ dailyCap: 0 })));
    await assertFails(setDoc(doc(alice, path), settings({ frequency: 'hourly' })));
    await assertFails(
      setDoc(doc(alice, path), settings({ tokens: ['1', '2', '3', '4', '5', '6'] })),
    );
    await assertFails(setDoc(doc(alice, path), settings({ updatedAt: Timestamp.fromMillis(0) })));
    const { goal, ...missingGoal } = settings();
    await assertFails(setDoc(doc(alice, path), missingGoal));
  });

  test('resumedAt must come from the server clock', async () => {
    const alice = db('alice');
    await assertFails(
      setDoc(doc(alice, path), settings({ resumedAt: Timestamp.fromMillis(0) })),
    );
  });

  test('clients cannot write the reminder log, only delete their own', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'users/alice/reminderLog/2026-12-09_0900'), {
        action: 'sent',
      });
    });
    const alice = db('alice');
    await assertSucceeds(getDoc(doc(alice, 'users/alice/reminderLog/2026-12-09_0900')));
    await assertFails(getDoc(doc(db('bob'), 'users/alice/reminderLog/2026-12-09_0900')));
    await assertFails(
      updateDoc(doc(alice, 'users/alice/reminderLog/2026-12-09_0900'), { action: 'suppressed' }),
    );
    await assertFails(deleteDoc(doc(db('bob'), 'users/alice/reminderLog/2026-12-09_0900')));
    await assertSucceeds(deleteDoc(doc(alice, 'users/alice/reminderLog/2026-12-09_0900')));
  });
});

describe('recovery key backup', () => {
  const path = 'users/alice/settings/keyBackup';
  const backup = (overrides = {}) => ({
    kdf: 'PBKDF2-HMAC-SHA256',
    algorithm: 'AES-256-GCM',
    iterations: 150000,
    salt: 'AAAAAAAAAAAAAAAAAAAAAA==', // 16 bytes
    iv: IV,
    wrappedKey: 'A'.repeat(64), // 48 bytes: 32-byte key + 16-byte tag
    updatedAt: serverTimestamp(),
    ...overrides,
  });

  test('the owner can store, replace, read and delete the wrapped key', async () => {
    const alice = db('alice');
    await assertSucceeds(setDoc(doc(alice, path), backup()));
    await assertSucceeds(setDoc(doc(alice, path), backup({ iterations: 200000 })));
    await assertSucceeds(getDoc(doc(alice, path)));
    await assertFails(getDoc(doc(db('bob'), path)));
    await assertFails(setDoc(doc(db('bob'), path), backup()));
    await assertSucceeds(deleteDoc(doc(alice, path)));
  });

  test('only a wrapped 256-bit key with strong PBKDF2 settings is accepted', async () => {
    const alice = db('alice');
    await assertFails(setDoc(doc(alice, path), backup({ rawKey: 'A'.repeat(44) })));
    await assertFails(setDoc(doc(alice, path), backup({ iterations: 1000 })));
    await assertFails(setDoc(doc(alice, path), backup({ wrappedKey: 'short' })));
    await assertFails(setDoc(doc(alice, path), backup({ kdf: 'none' })));
    await assertFails(setDoc(doc(alice, path), backup({ updatedAt: Timestamp.fromMillis(0) })));
  });
});

describe('AI consent (Wellness Insights)', () => {
  const profile = (aiConsent) => ({
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    timezone: 'America/New_York',
    aiConsent,
  });

  test('accepts the model opt-in and pause flags', async () => {
    const alice = db('alice');
    await assertSucceeds(
      setDoc(
        doc(alice, 'users/alice'),
        profile({ prompts: true, insights: true, insightsModel: true, insightsPaused: false }),
      ),
    );
  });

  test('rejects unknown, missing or non-boolean consent flags', async () => {
    const alice = db('alice');
    await assertFails(
      setDoc(doc(alice, 'users/alice'), profile({ prompts: true, insights: true, share: true })),
    );
    await assertFails(setDoc(doc(alice, 'users/alice'), profile({ prompts: true })));
    await assertFails(
      setDoc(
        doc(alice, 'users/alice'),
        profile({ prompts: true, insights: true, insightsModel: 'yes' }),
      ),
    );
    await assertFails(
      setDoc(
        doc(alice, 'users/alice'),
        profile({ prompts: true, insights: true, insightsPaused: 1 }),
      ),
    );
  });
});
