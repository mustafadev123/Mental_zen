# Presentation plan

Team Desi_hackers, graduate track, Mental Zen. Presenters: Muhammad Mustufa and Praneeth Shankar Ravuri.

The recording (14:18) has two parts:
- **Part 1 (0:00–9:45):** the narrated app demo.
- **Part 2 (9:45–14:18):** answers to the required graduate questions (MEN-G1 and MEN-G2) and one lifecycle question per team member's work.

Each answer opens with its question ID on screen. All data shown is synthetic.

## Assignments

| # | Question | Work owned by | Voiced by | Recording time | Evidence shown |
|---|---|---|---|---|---|
| 1 | MEN-G1 (Master's feature) | Muhammad Mustufa | Muhammad Mustufa | 9:45 | [AI_FEATURE.md](../AI_FEATURE.md) §2 results, [evaluation/wellness/](../evaluation/wellness/), Wellness Insights cards in the app |
| 2 | GR-03 (Firebase and reliability) | Muhammad Mustufa | Muhammad Mustufa | 11:31 | [firestore.rules](../firestore.rules), [firestore-tests/rules.test.js](../firestore-tests/rules.test.js), [functions/src/index.ts](../functions/src/index.ts) |
| 3 | MEN-G2 (Master's challenge) | Praneeth Shankar Ravuri | Muhammad Mustufa | 12:04 | Consent and crisis support screens, on-device redaction, [evaluation/prompts/scenarios.json](../evaluation/prompts/scenarios.json) |
| 4 | GR-07 (Testing and engineering rigor) | Praneeth Shankar Ravuri | Muhammad Mustufa | 13:43 | [.github/workflows/flutter-ci.yml](../.github/workflows/flutter-ci.yml), [TESTING.md](../TESTING.md) |

Each assignment matches work the owner did or verified (see [CONTRIBUTIONS.md](../CONTRIBUTIONS.md)). Muhammad Mustufa voiced Praneeth Shankar Ravuri's sections. The slides and narration say so ("Work by Praneeth Shankar Ravuri · presented by Muhammad Mustufa").

## Evidence for each question

### 1. MEN-G1: Muhammad Mustufa

Rule-based vs language-model insights on a de-identified synthetic set.

- **Data:** 150 synthetic entries, labelled independently by both team members (Cohen's κ: sentiment 0.85, crisis 1.00).
- **Systems compared:**
  - Analyzer A: rule-based, runs on the phone.
  - Analyzer B: gpt-4o-mini, sees redacted text only.
  - A no-insight baseline.
- **Harmful overclaim:** A made 0.8 per 100 analyses. B made 216 per 100: 259 of its 299 cards were unsupported.
- **Recall and abstention:**
  - A found 5 of 65 planted patterns and abstained on 54 of 55 histories with no pattern.
  - B found 38 of 65 but abstained on only 2 of 55.
- **Usefulness:** blind ratings by 3 outside raters (1–5 scale).

  | System | Usefulness (95% CI) | Cards judged to overclaim |
  |---|---|---|
  | Analyzer A | 2.64 (2.48–2.79) | 0% |
  | Analyzer B | 2.74 (2.58–2.90) | 53% |
  | No-insight baseline | 2.32 (2.21–2.44) | 0% |

- **Privacy exposure:** 0 of 25 listed personal details were readable after redaction. The cost: 41% of entries with nothing to hide still had text replaced.
- **Subgroup error:** non-native English had the largest gap (themes wrong on 5 of 7). Sarcasm was misread 7 of 7 times.
- **Uncertainty:** every card shows its basis, sample size and a confidence label.
- **Conclusion:** the two analyzers fail in opposite directions. This is why B is a separate opt-in, labelled as AI-generated, never stored, and can be switched off remotely.
- **Next experiment:** check each B card against A's statistics before showing it.

### 2. GR-03: Muhammad Mustufa

- **Trust boundaries:**
  - Firestore rules let each user reach only `users/{uid}`.
  - Journal text and notes are encrypted on the phone (AES-256-GCM), so the server stores ciphertext only.
  - `analyzeWellnessEntries` re-checks consent, personal details and crisis language rather than trusting the client.
- **Repeated delivery:**
  - Account deletion is idempotent: a retry after a partial failure completes cleanly.
  - Reminders keep a delivery log and enforce the daily cap.
- **Evidence:**
  - the rules tests on the emulator;
  - the Functions tests in `functions/test/`;
  - the demo moment where a second account cannot see the first account's data.

### 3. MEN-G2: Praneeth Shankar Ravuri

- **Consent:**
  - Wellness Insights is off by default and has its own consent screen.
  - Sending anything to the AI model needs a separate opt-in.
  - There is a pause toggle and "Delete derived insights".
- **Data minimization:**
  - Reflective prompts use only mood scores and tags.
  - Analyzer B receives only the newest 20 entries, redacted on the phone.
  - The server refuses requests that still look personal.
  - Cards are not stored.
- **Non-diagnostic limits:** every card states "Not a diagnosis or medical advice". The model's instructions forbid diagnosis and causal or absolute wording.
- **Abstention:** with fewer than 7 check-ins, the app shows a labelled general prompt instead of a personal one.
- **Escalation:** a crisis phrase stops all generated text and shows crisis support. This is checked on the phone and again on the server.
- **Intentionally difficult case:**
  - The "benign figure of speech" scenario shows that the app does not over-escalate.
  - Analyzer A misses 4 indirect crisis phrases (for example "better off without me"). This limit is why crisis support stays reachable on every screen and insights are never presented as monitoring.

### 4. GR-07: Praneeth Shankar Ravuri

- **Greatest risks:** a crisis case slipping through, and one user's data reaching another.
- **Coverage:** on every push, CI runs:
  - format and analyze;
  - the unit and widget tests, including the wellness edge cases;
  - the Firestore rules tests on the emulator;
  - both evaluations.
- **What the setup cannot verify:**
  - behavior with real users;
  - crisis language beyond the phrase list;
  - Analyzer B on other model versions (one run is reported).

## Completeness check before submitting

- [x] Both required IDs (MEN-G1, MEN-G2) appear on screen
- [ ] Both presenters speak, each on work they own (only Muhammad Mustufa speaks; Praneeth Shankar Ravuri's sections are credited on screen)
- [ ] No credentials, keys or real personal data are visible (confirm by watching the full video)
- [x] Recording times filled in above
