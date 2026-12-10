#!/usr/bin/env node
// Runs Analyzer B (the OpenAI model) on the evaluation's redacted requests.
//
//   npm --prefix functions run build
//   node functions/eval/run-model-eval.js [--model gpt-4o-mini] [--limit 40]
//
// Reads evaluation/wellness/model_inputs.json (written by
// `dart run tool/evaluate_wellness.dart`), sends each request through the
// same validation, crisis check, model call and output filter as the
// analyzeWellnessEntries function (without the consent lookup), and writes
// evaluation/wellness/model_outputs.json. Scenarios that already have a
// reply are skipped, so an interrupted run can be resumed.
//
// The key comes from OPENAI_API_KEY or functions/.secret.local; the model
// from --model, OPENAI_MODEL or functions/.env. Never commit either file.
"use strict";

const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..", "..");
const inputsPath = path.join(root, "evaluation/wellness/model_inputs.json");
const outputsPath = path.join(root, "evaluation/wellness/model_outputs.json");

function readEnvFile(file) {
  if (!fs.existsSync(file)) return {};
  const values = {};
  for (const line of fs.readFileSync(file, "utf8").split(/\r?\n/)) {
    const match = /^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/.exec(line);
    if (match) values[match[1]] = match[2].replace(/^["']|["']$/g, "");
  }
  return values;
}

function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  let insights;
  try {
    insights = {
      ...require("../lib/insights/model.js"),
      ...require("../lib/insights/analyze.js"),
      ...require("../lib/insights/safety.js"),
    };
  } catch {
    console.error("Build the functions first: npm --prefix functions run build");
    process.exit(1);
  }
  if (!fs.existsSync(inputsPath)) {
    console.error("Run `dart run tool/evaluate_wellness.dart` first.");
    process.exit(1);
  }

  const secrets = readEnvFile(path.join(__dirname, "..", ".secret.local"));
  const env = readEnvFile(path.join(__dirname, "..", ".env"));
  const apiKey = process.env.OPENAI_API_KEY || secrets.OPENAI_API_KEY;
  const model = arg("model") || process.env.OPENAI_MODEL || env.OPENAI_MODEL;
  if (!apiKey || !model) {
    console.error(
      "Set OPENAI_API_KEY (functions/.secret.local) and a model " +
      "(--model or OPENAI_MODEL in functions/.env).");
    process.exit(1);
  }
  const limit = Number(arg("limit") || Infinity);

  const {scenarios} = JSON.parse(fs.readFileSync(inputsPath, "utf8"));
  const previous = fs.existsSync(outputsPath) ?
    JSON.parse(fs.readFileSync(outputsPath, "utf8")) : null;
  const results = previous && previous.model === model ?
    previous.results : {};
  const llm = insights.openAiModel({apiKey, model, timeoutMs: 60000});

  const todo = scenarios.filter((s) => !(s.id in results)).slice(0, limit);
  console.log(`${todo.length} requests to send (${model}).`);

  let done = 0;
  async function runOne(scenario) {
    try {
      const entries = insights.parseEntries({entries: scenario.entries});
      if (entries.some((e) => insights.containsCrisisPhrase(e.text))) {
        results[scenario.id] = {crisis: true, cards: [], dropped: 0};
      } else {
        const output = await llm.analyze(entries);
        const {cards, dropped} = insights.filterCards(output, entries.length);
        results[scenario.id] = {crisis: false, cards, dropped};
      }
    } catch (error) {
      results[scenario.id] = {error: String(error.message || error)};
    }
    done++;
    if (done % 10 === 0) console.log(`${done}/${todo.length}`);
  }

  // A few requests at a time.
  const queue = [...todo];
  await Promise.all(Array.from({length: 4}, async () => {
    while (queue.length > 0) await runOne(queue.shift());
  }));

  fs.writeFileSync(outputsPath, JSON.stringify({
    model,
    generatedAt: new Date().toISOString(),
    note: "Analyzer B replies after the server-side filter. Synthetic data.",
    results,
  }, null, 2) + "\n");
  const errors = Object.values(results).filter((r) => r.error).length;
  console.log(`Wrote ${path.relative(root, outputsPath)} ` +
    `(${Object.keys(results).length} replies, ${errors} errors). ` +
    "Now rerun: dart run tool/evaluate_wellness.dart");
}

main();
