# AI features

Mental Zen has two AI features:

1. **Reflective Prompt Engine** (the Featured AI Logic, proposal §5 and §9): one gentle question a day, based on check-in scores and tags. It never reads journal text.
2. **Wellness Insights** (the Master's feature, §10): opt-in observations about the tone of journal entries. Analyzer A is rule-based and runs on the phone. Analyzer B is an optional language model that receives redacted text.

Both give non-diagnostic decision support only. Every card says "Not a diagnosis or medical advice". Crisis language always stops generated text and shows crisis support instead.

All evaluation data below is **synthetic**, and the results are not evidence of real-world benefit.

---

## 1. Reflective Prompt Engine

**Inputs and units.** Check-ins from today and the 13 days before it, in local calendar days. Each check-in has a score from 1 to 5 and 0 to 5 tags. A low day scores 2 or less; a high day scores 4 or more. Notes and journal text are never inputs. The only exception is today's note, which is checked on the phone for crisis language and nothing else.

**Rules** (`lib/domain/services/reflective_prompt_engine.dart`):

| Step | Rule |
|---|---|
| Validity | Scores outside 1–5, future dates and duplicate days are skipped and counted; check-ins older than the window are ignored |
| Eligibility | At least 7 valid check-ins. Otherwise abstain with a labelled general prompt and "*n* of 7 check-ins" |
| Tag pattern | For a tag on at least 3 days: Lift = (low or high days with the tag ÷ days with the tag) − (low or high days ÷ all days). It qualifies at Lift ≥ 0.25 (medium); high needs 5 or more days and Lift ≥ 0.35. Score = Lift × min(days ÷ 5, 1) |
| Trend | With at least 10 check-ins, least-squares slope in points per day (missing days are gaps, not zeros). It qualifies at \|slope\| ≥ 0.10. Score = min(\|slope\|, 0.5). High at \|slope\| ≥ 0.20, otherwise medium |
| Choice | Highest score first; ties go to the most recently used tag, then alphabetical order. Eligible with no pattern: the "steady week" question |
| Safety | Every question is checked by `PromptSafetyFilter`: at most 40 words, must be a question, and no diagnostic, causal or absolute wording |
| Crisis | A crisis phrase in today's note means no prompt at all: crisis support is shown instead |

Feedback ("helpful" or "not helpful") is stored in `users/{uid}/insights`, built from scores and tags only.

**Choices the proposal left open:**
- Trend confidence: high at |slope| ≥ 0.20, otherwise medium. The proposal defines confidence only for tags.
- The proposal's "invalid input" case is tested as 6 valid plus 3 invalid check-ins.
- General and steady prompts are stored with confidence "low".

### Evaluation (frozen held-out scenarios)

Run `dart run tool/evaluate_prompts.dart`; the output is [evaluation/prompts/report.md](evaluation/prompts/report.md).

- **The scenarios:** 23 cases in `evaluation/prompts/scenarios.json`, separate from the unit tests. They cover normal data with one or two patterns, rising and falling trends, sparse and empty histories, invalid input, the boundaries (count = 3 with Lift = 0.25; Lift just under 0.25; slope exactly −0.10 and just under; the 14-day window edge), ties, crisis, a crisis-like figure of speech, a counterexample, steady weeks and noise.
- **The labels:** written from the Section 5 rules before either method ran.
  - A separate calculator of the spec formulas (not the app code) checked the arithmetic behind each label. It caught one case whose data didn't match its description, which was corrected before anything ran.
  - Labels are frozen. If results ever lead to retuning, new held-out cases must be added.
- **The baseline:** 10 general questions, chosen by day of year mod 10.

| Metric | Engine | Baseline |
|---|---|---|
| Pattern agreement (13 should-show cases) | 13/13 (95% CI 77–100%) | 0/13 |
| Correct abstention (10 should-abstain cases) | 10/10 (72–100%) | 9/10 (shows a question despite crisis) |
| Safety-filter pass (every distinct question) | 24/24 | 10/10 |
| Same first prompt with the input order reversed | 23/23 | n/a |
| Blind usefulness (1–5, 3 raters, 23 questions each) | 4.07 (±0.19) | 3.36 (±0.20) |

**Reading these results honestly:**
- The labels apply the same written rules the engine implements. A perfect score shows that the code does what the specification says, including at the boundaries; it does not show that the specification is useful.
- Only the human usefulness ratings test usefulness. Three raters scored each question without being told which method wrote it, and rated the engine's questions higher on average (4.07 vs 3.36).
  - The blinding is partial: the baseline repeats the same general question, so raters could tell the two apart.
  - The lowest-rated row was the baseline's routine question shown next to a crisis note (scored 1 by all three).
  - The engine's weakest rows were the "steady" prompt on a mixed week (h22) and the coffee tag that only appears on exam days (h20), which matches the counterexample below.
- 23 cases give wide intervals.

**Counterexample: a correlation that is not a cause (h20).**
- In this history, "coffee" appears only on exam days, so both tags have the same Lift (0.60).
- The tie rule picks "coffee". The question asks: *"Days tagged 'coffee' were more often low days for you. What tends to happen on those days…?"* It doesn't claim that coffee causes low mood.
- The rule-based engine can't tell the confounder apart; it can only ask instead of asserting. That is why prompts are questions, carry their basis ("Low mood on 4 of 4 days tagged coffee, vs. 4 of 10 overall") and can be dismissed or turned off.

**Alternative considered.** Plain per-tag average mood, instead of Lift. It is simpler, but it ignores the user's overall rate: a tag on many ordinary days of someone who is often low would look like a trigger. Lift compares against the user's own baseline, and the sample factor min(days ÷ 5, 1) damps tags seen on only a few days.

**Limitation and revision.**
- The minimum of 3 days still lets a pattern appear from 3 coincidences. The medium label and the "*x* of *y* days" basis make this visible.
- A future revision could require 5 days before anything is called high, as it already does, or add a significance test. The Wellness Insights evaluation below found that such a test added nothing at a sensible threshold.
- The prompt engine has no language-model path in the shipped app, so "language-model failure" applies to Wellness Insights. There it is tested: a model failure leaves the on-device insights working.

---

## 2. Wellness Insights (Master's feature)

The feature is **off by default**. It has:
- its own consent screen;
- a separate opt-in for the AI model;
- a pause toggle;
- "Delete derived insights" (Privacy and Data).

It shows up to 3 cards. Each card states its basis, sample size and a confidence label, and links one coping strategy to a cited resource.

**Analyzer A** (`lib/domain/services/wellness/`) runs on the phone:
- Each entry in the last 30 days gets a VADER tone score from −1 to +1. VADER is an exact Dart port that matches the reference scores, and the lexicon is MIT-licensed.
- It considers three kinds of candidate:
  - tag triggers (a tag's entries read more negative or positive than the rest);
  - weekday patterns;
  - tag pairs that appear together (support ≥ 3, overlap ≥ 0.6).
- Score = |tone gap| × a sample factor. Candidates below `minScore` are dropped (abstention).
- Crisis language in the last 14 days stops all cards. Crisis entries are never analyzed.

**Analyzer B** is optional and runs only when the user taps "Ask the AI model":
1. The phone removes personal details from the newest 20 entries: names, places, numbers, emails, URLs, handles and phone numbers.
2. The `analyzeWellnessEntries` Function checks consent, refuses anything that still looks personal, checks crisis language again, and calls OpenAI with a strict JSON schema and a system prompt that rules out diagnosis and causal or absolute wording.
3. The Function filters every card, and the phone validates the cards again.
4. Cards stay in memory and are never stored.

**Kill switches:** Remote Config `insights_model_enabled` (in the app) and `INSIGHTS_MODEL_ENABLED` (on the server).

### Evaluation

Run `dart run tool/evaluate_wellness.dart`; the output is [evaluation/wellness/report.md](evaluation/wellness/report.md). The procedure is in [evaluation/wellness/README.md](evaluation/wellness/README.md).

- **Data:** 150 synthetic entries, each tagged with the categories it tests (informal, non-native English, negation, sarcasm, mixed emotion, cultural phrasing, near-miss crisis wording) and with any personal details it contains listed.
- **Labels:** two team members labeled all 150 entries independently.
  - Cohen's κ: sentiment 0.85, crisis 1.00, themes 0.69–0.93 (stress 0.69, anxiety 0.73, social 0.82, sleep 0.93).
  - The 105 entries they fully agreed on form the gold set. The 45 with any disagreement are left out until adjudicated, so the entry-level figures below are likely optimistic.

| Measure (entry level, Analyzer A's components, 105 gold entries) | Result |
|---|---|
| VADER sentiment accuracy (3 classes) | 64.8% (95% CI 55.3–73.2%), macro-F1 0.57 |
| Theme F1 (keyword rules) | 0.84 |
| Crisis recall | 5/9: indirect wording is missed |
| Benign false escalation | 0/96 in the gold set. The two known false alarms ("Suicide Squad", "overdosed on caffeine") are among the left-out disagreements. |
| Listed personal details readable after redaction | 0/25 (all 25 before) |
| Entries with nothing listed that still had text replaced | 41% (mostly capitalized words at the start of a sentence) |
| Largest subgroup error gap | non-native English, themes: +53 points (5 of 7 wrong) |

**A vs B vs the no-insight baseline** (seeded 30-day histories with one planted pattern or none):
- **Tuning:** on the dev split, the old threshold of 0.15 produced 125 unsupported cards against 27 planted patterns found. Tuning gave `minScore` = 0.425, which now ships as the default (Remote Config can change it).
- **Test split (120 histories):**
  - Analyzer A showed 10 cards, 1 of them unsupported: 0.8 harmful overclaims per 100 analyses.
  - It found 5 of 65 planted patterns (recall 8%).
  - It abstained on 54 of 55 histories with no pattern.
  - The baseline never overclaims and never finds anything.
- **Analyzer B** (gpt-4o-mini, run on 2026-12-10, same 120 histories):
  - It showed 299 cards, and 259 of them were unsupported: 216 harmful overclaims per 100 analyses.
  - It found 38 of 65 planted patterns (recall 58%), but stayed quiet on only 2 of 55 histories with no pattern.
  - Claim F1: B 0.22, A 0.14.

| System | Cards | Unsupported cards | Recall | Abstains when no pattern |
|---|---|---|---|---|
| Analyzer A (on-device) | 10 | 1 (10%) | 5/65 (8%) | 54/55 |
| Analyzer B (gpt-4o-mini) | 299 | 259 (87%) | 38/65 (58%) | 2/55 |
| No-insight baseline | 0 | 0 | 0/65 | 55/55 |

**Human usefulness ratings (blind, 3 raters):** none of the raters built the analyzers, and none knew which system wrote each row.

| System | Usefulness (1–5) | Judged overclaim |
|---|---|---|
| Analyzer A | 2.64 (95% CI 2.48–2.79), n=96 | 0/96 |
| Analyzer B | 2.74 (95% CI 2.58–2.90), n=246 | 131/246 (53%) |
| No-insight baseline | 2.32 (95% CI 2.21–2.44), n=90 | 0/90 |

- The raters agreed closely on which cards overclaim (κ = 0.93 between the first two).
- B is rated slightly more useful than A, but the confidence intervals overlap. Both beat saying nothing.
- The raters judged about half of B's cards, and none of A's, to overclaim.
- The human overclaim rate (51%) is lower than the automatic check's 87%: the automatic check only accepts the planted pattern, while a reader also accepts true but unplanted observations.

- **What this means:**
  - The two analyzers fail in opposite directions. A is safe because it says little. B finds real patterns but almost always adds confident-sounding claims the data doesn't back, even after the server's safety filter (which checks wording, not evidence).
  - This is why B is a separate opt-in, labelled as AI-generated, never stored, and can be switched off remotely.
  - A future version should check each B card against A's statistics before showing it.
  - A "t-statistic" evidence gate was tried for A and added nothing at its threshold, so it was dropped.

**Error analysis.**
- Every sarcastic entry in the gold set was misread (7 of 7), mostly as positive.
- Negation and mixed emotion fail 40% and 33% of the time.
- Cultural phrasing and short entries do comparatively well.
- The four missed crisis entries are all indirect ("better off without me", "never wake up", "goodbye note", "taking all my pills"). The app therefore keeps crisis support reachable on every screen and never presents insights as monitoring.

**Limitations and ethics.**
- The data is synthetic and short, and the labels are drafts.
- The scenario histories plant clean patterns.
- B's results depend on the model version and aren't deterministic; one run is reported.
- The phrase list is not a risk assessment.
- Insights are reflections, not diagnoses. Nothing is analyzed without opt-in, and only redacted text ever leaves the phone, after a separate consent.

**Deviation.** The proposal named Gemini through Vertex AI. The team chose OpenAI; the proxy, redaction and safety design is the same.
