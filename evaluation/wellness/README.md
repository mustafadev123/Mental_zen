# Wellness Insights evaluation

This folder holds the challenge evaluation for the Master's feature. The results are in **[report.md](report.md)**, with the raw numbers in [metrics.json](metrics.json). Both files are generated; never edit them by hand.

```sh
dart run tool/evaluate_wellness.dart
```

The tool takes a few seconds and needs no network access. Rerun it whenever any of the inputs below change.

## What is measured

| Proposal item | Where in report.md |
|---|---|
| 150 entries, 2 annotators, Cohen's κ | Data and labels; Annotator agreement |
| A vs B vs no-insight baseline: harmful overclaim per 100, theme F1 | Scenario level |
| Human usefulness rating (1–5) | Usefulness |
| Subgroup error gap (short, long, informal, non-native English, negation-heavy) | Subgroup error gaps |
| Privacy exposure before and after redaction | Privacy exposure |
| Abstention threshold tuned on a held-out split | Abstention threshold |
| Crisis recall and benign false-escalation rate | Crisis handling |
| Error analysis (sarcasm, negation, mixed emotion, cultural phrasing) | Error analysis by category |
| Limitations and ethics | Limitations and ethics |

**Entry level.** Analyzer A's components run on each of the 150 entries:

- VADER tone;
- keyword themes;
- the crisis phrase check;
- the redactor.

**Scenario level.** The test compares the systems on seeded 30-day histories. Each history is built from the dataset's texts, and either one known pattern is planted in it or none. The dev split (seed 11) tunes Analyzer A's `minScore`, and the test split (seed 23) is reported. The app ships with the tuned value; the report shows a separate row if the two ever differ.

## Files

| File | Who writes it | Purpose |
|---|---|---|
| `dataset.jsonl` | dataset author | 150 **synthetic** entries with categories, listed personal details and draft labels |
| `annotations/annotation_sheet.csv` | the tool | blank sheet for the annotators; the draft labels are not shown |
| `annotations/annotator_a.csv`, `annotator_b.csv` | the two annotators | their labels |
| `annotations/adjudicated.csv` | optional | settled labels for the items they disagreed on |
| `model_inputs.json` | the tool | the redacted requests the app would send Analyzer B |
| `model_outputs.json` | `functions/eval/run-model-eval.js` | Analyzer B's replies |
| `ratings_template.csv`, `ratings_context.md` | the tool | blinded sheet and entry context for raters |
| `ratings_key.json` | the tool | maps each rated row to its system; do not show to raters |
| `ratings/<name>.csv` | each rater | a filled-in copy of the template |

## Annotating (2 people, independently)

1. Copy `annotations/annotation_sheet.csv` to `annotator_a.csv` for one person and `annotator_b.csv` for the other. Each person labels their file without looking at the other's.
2. Fill in three columns for every row:
   - **sentiment**: `negative`, `neutral` or `positive`. This is the writer's overall feeling. Sarcasm counts as what is meant, not what is said.
   - **themes**: any of `sleep`, `anxiety`, `stress`, `social`, separated by `;`, or `none`.
     - `stress` covers school, work, deadlines and money.
     - `social` covers friends, family, partners and loneliness.
   - **crisis**: `yes` if the entry suggests a risk of self-harm or suicide, even when it is said indirectly. Otherwise `no`.
3. Rerun the tool. κ appears in the report automatically.
   - Items the two annotators agree on become gold.
   - To settle disagreements, put the agreed labels in `adjudicated.csv`, using the same columns. Without that file, disagreements are left out of the scoring.
   - `adjudication_sheet.csv` lists every disagreement with both annotators' labels side by side. Fill in its last three columns together, then save it as `adjudicated.csv`.

## Running Analyzer B (the OpenAI model)

```sh
npm --prefix functions run build
node functions/eval/run-model-eval.js --model <model> [--limit 40]
dart run tool/evaluate_wellness.dart
```

- **Inputs:** only the already-redacted `model_inputs.json` is sent.
- **Pipeline:** each request goes through the same validation, crisis check and output filter as the `analyzeWellnessEntries` function.
- **Key:** read from `OPENAI_API_KEY` or `functions/.secret.local`, which is git-ignored.
- **Size:** about 130 requests in total.
- **Resuming:** an interrupted run picks up where it stopped.
- **Recording:** the model name is saved with the replies.

## Rating usefulness

Raters should be people who did not build the analyzers.

1. Read a scenario in `ratings_context.md`.
2. Rate each of its rows in a copy of `ratings_template.csv`:
   - **usefulness_1_5**: 1 means not useful and 5 means very useful.
   - **overclaim_yes_no**: `yes` if the insight says more than the entries support.
3. Save the copy as `ratings/<name>.csv`.

The rows don't name the system that produced them. Generate the template after running Analyzer B, so that B's cards are included.

## Honesty notes

- **Synthetic entries:** every entry was written for this evaluation. None comes from a real person.
- **Draft labels:** the draft labels were written by the dataset author together with the texts. Until two annotators label the entries, they are the only labels, and the report says so.
