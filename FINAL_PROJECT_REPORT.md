# Mental Zen: final project report

**Team Desi_hackers:** Muhammad Mustufa and Praneeth Shankar Ravuri. CSC 6360, Mobile Application Development.

## Summary

Mental Zen is a Flutter and Firebase wellness journal with:
- daily mood check-ins;
- a journal encrypted end to end;
- honest insights and cited resources;
- reminders that respect quiet hours;
- full privacy controls.

It has two AI features, both described in [AI_FEATURE.md](AI_FEATURE.md):
- a deterministic **Reflective Prompt Engine**, the featured AI logic;
- **Wellness Insights**, the Master's feature, with an analyzer on the phone and an optional language model.

The design is in [ARCHITECTURE.md](ARCHITECTURE.md).

## What was built

| Proposal feature | Status |
|---|---|
| Email, password and Google sign-in; onboarding; profile | Done |
| Optional biometric or PIN app lock | Done |
| Daily mood check-in (1–5, tags, encrypted note) | Done |
| Encrypted journal with autosave, offline drafts and conflict recovery | Done |
| Reflective prompt engine with safety filter, crisis fallback and feedback | Done, evaluated on 23 held-out scenarios |
| Insights: trend chart with gaps, mood by tag, insight detail | Done |
| Resources and crisis support, saved items, offline | Done |
| Reminders with quiet hours: FCM scheduler and delivery log | Done; the scheduler runs on the emulator (see deviations) |
| Wellness Insights (Master's feature): consent, Analyzer A, Analyzer B, evaluation | Done; both analyzers evaluated |
| Recovery passphrase (key backup), JSON export, delete all data | Done |
| Remote Config kill switch and thresholds, Analytics events, Crashlytics | Done (active only in production) |
| CI: format, analyze, tests with coverage, rules and Functions tests, evaluations | Done |

## Deviations from the proposal

The full table is in [ARCHITECTURE.md](ARCHITECTURE.md#deviations-from-the-proposal). In short:
- **No Cloud Storage, and no deployed Functions:** both need the Blaze plan.
  - Export is built on the phone.
  - Deletion falls back to the app when the Function isn't available.
  - The production build switches Analyzer B off.
  - All Functions are tested on the Emulator Suite.
- **OpenAI** replaces Gemini through Vertex AI, with the same proxy, redaction and safety design.

## Verification

These were run on the final code:
- `flutter analyze`: no issues.
- `flutter test`: 265 Flutter tests pass (see [TESTING.md](TESTING.md)).
- Firestore rules: 36 emulator tests pass.
- Cloud Functions: 40 tests pass, including the cascade delete and scheduler tests against the emulator.
- Both evaluation tools produce deterministic reports.
- A full end-to-end run on a physical Android phone found 8 bugs, all fixed (see [TESTING.md](TESTING.md#device-end-to-end-test-2026-12-10)).

## Evaluation results

The numbers below come from the generated reports, [evaluation/prompts/report.md](evaluation/prompts/report.md) and [evaluation/wellness/report.md](evaluation/wellness/report.md). All the data is synthetic.

**Prompt engine vs. the fixed-prompt baseline (23 held-out scenarios):**

| Measure | Engine | Baseline |
|---|---|---|
| Pattern agreement | 13/13 | 0/13 |
| Correct abstention | 10/10 | 9/10 |
| Safety-filter pass | 24/24 | 10/10 |
| Blind usefulness (1–5, 3 raters) | 4.07 | 3.36 |

The labels follow the written rules, so the first three rows show the engine matches its specification. The blind ratings test usefulness: raters scored the engine's questions higher. The blinding is partial, because the baseline's repeated question is recognizable.

**Wellness Insights (Analyzer A):**
- The two annotators agreed well: Cohen's κ 0.85 for sentiment, 1.00 for crisis, 0.69–0.93 for themes.
- On the 105 entries they fully agreed on: sentiment accuracy 64.8% (macro-F1 0.57); theme F1 0.84.
- Crisis recall 5/9. The two known false escalations ("Suicide Squad", "overdosed on caffeine") are among the 45 unadjudicated disagreements.
- 0/25 personal details remain readable after redaction.
- At the tuned threshold, A overclaims 0.8 times per 100 analyses and finds 8% of planted patterns. It is cautious, not sensitive.

**Wellness Insights (Analyzer B, gpt-4o-mini):** finds 58% of planted patterns, but 87% of its 299 cards are unsupported (216 overclaims per 100 analyses). It stays quiet on only 2 of 55 histories with no pattern. See [AI_FEATURE.md](AI_FEATURE.md) for what this means for the design.

**Blind usefulness ratings (3 raters):**
- Mean usefulness on a 1–5 scale: Analyzer B 2.74, Analyzer A 2.64, no-insight baseline 2.32. The intervals for A and B overlap.
- The raters judged 53% of B's cards and none of A's to overclaim (agreement κ = 0.93).

## Still to do (team)

- [x] Two annotators label the 150 entries (gives Cohen's κ).
- [x] Three raters fill in the blinded usefulness sheets for prompts and insights.
- [ ] Fill in [AI_DISCLOSURE.md](AI_DISCLOSURE.md), [CONTRIBUTIONS.md](CONTRIBUTIONS.md) and [docs/UX_EVALUATION.md](docs/UX_EVALUATION.md).
- [ ] Record the demo ([docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md)).
