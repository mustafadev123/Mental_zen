# Submission checklist (due 2026-12-13, 11:59 PM ET)

## Done in code

- [x] All proposal features and screens implemented (see [FINAL_PROJECT_REPORT.md](../FINAL_PROJECT_REPORT.md))
- [x] Source formatted; `flutter analyze` clean; Flutter, rules and Functions tests pass
- [x] CI workflow for format, analyze, tests with coverage, emulator tests and evaluations
- [x] Prompt engine evaluation (23 held-out scenarios vs. a baseline)
- [x] Wellness Insights evaluation: Analyzer A, redaction, crisis handling, threshold tuning
- [x] README, ARCHITECTURE, SECURITY, TESTING, USER_GUIDE, AI_FEATURE

## Team actions

- [ ] OpenAI key in `functions/.secret.local` and model in `functions/.env`; run Analyzer B's evaluation, then rerun `dart run tool/evaluate_wellness.dart`
- [ ] Annotators A and B label `evaluation/wellness/annotations/` (Cohen's κ)
- [ ] Raters fill in `evaluation/prompts/ratings_template.csv` and `evaluation/wellness/ratings_template.csv`
- [ ] Deploy the Firestore rules to `mental-zen-desihackers`
- [ ] Set up the Remote Config parameters in the console ([FIREBASE_SETUP.md](FIREBASE_SETUP.md))
- [ ] AI_DISCLOSURE.md, CONTRIBUTIONS.md and UX_EVALUATION.md filled in honestly
- [ ] Demo video recorded ([DEMO_SCRIPT.md](DEMO_SCRIPT.md))
- [ ] Final commit pushed, and CI green on GitHub
