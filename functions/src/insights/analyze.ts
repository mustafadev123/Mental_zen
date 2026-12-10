import {HttpsError} from "firebase-functions/v2/https";

import {ModelCard, RedactedEntry, WellnessModel} from "./model";
import {containsCrisisPhrase, looksPersonal, statementViolation} from "./safety";

export const MIN_ENTRIES = 6;
export const MAX_ENTRIES = 20;
export const MAX_TEXT = 800;
const WEEKDAYS = [
  "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
  "Sunday",
];

export interface Consent {
  insights: boolean;
  insightsModel: boolean;
  insightsPaused: boolean;
}

export interface AnalyzeDeps {
  /** The user's AI consent from users/{uid}, or null without a profile. */
  consent(uid: string): Promise<Consent | null>;
  /** Null when the model is switched off or not configured. */
  model(): WellnessModel | null;
}

export interface AnalyzeResult {
  /** Crisis language was found: no model call, no generated text. */
  crisis: boolean;
  cards: ModelCard[];
  /** Cards the model returned that failed validation or the filter. */
  dropped: number;
}

/** Validates the request: redacted entries only, within limits. */
export function parseEntries(data: unknown): RedactedEntry[] {
  const entries = (data as {entries?: unknown})?.entries;
  if (!Array.isArray(entries) ||
    entries.length < MIN_ENTRIES ||
    entries.length > MAX_ENTRIES) {
    throw new HttpsError(
      "invalid-argument",
      `Send ${MIN_ENTRIES} to ${MAX_ENTRIES} entries.`,
    );
  }
  return entries.map((raw) => {
    const e = raw as Partial<RedactedEntry>;
    if (typeof e?.text !== "string" || e.text.trim().length === 0 ||
      e.text.length > MAX_TEXT ||
      !WEEKDAYS.includes(e.weekday as string) ||
      !Array.isArray(e.tags) || e.tags.length > 5 ||
      !e.tags.every((t) => typeof t === "string" && t.length <= 20)) {
      throw new HttpsError("invalid-argument", "Malformed entry.");
    }
    // The app redacts first; refuse anything that still looks personal.
    if (looksPersonal(e.text)) {
      throw new HttpsError("invalid-argument", "Entry was not redacted.");
    }
    return {weekday: e.weekday as string, tags: e.tags, text: e.text};
  });
}

/** Keeps only well-formed, safe cards backed by enough entries. */
export function filterCards(
  output: unknown,
  entryCount: number,
): {cards: ModelCard[]; dropped: number} {
  const raw = (output as {cards?: unknown})?.cards;
  const list = Array.isArray(raw) ? raw : [];
  const cards: ModelCard[] = [];
  for (const item of list) {
    const c = item as Partial<ModelCard>;
    const ok =
      (c.kind === "pattern" || c.kind === "trigger" ||
        c.kind === "correlation") &&
      typeof c.theme === "string" && c.theme.length > 0 &&
      c.theme.length <= 30 &&
      typeof c.text === "string" && statementViolation(c.text) === null &&
      !looksPersonal(c.text) &&
      typeof c.basis === "string" && c.basis.length > 0 &&
      c.basis.length <= 300 &&
      Number.isInteger(c.supportCount) &&
      (c.supportCount as number) >= 3 &&
      (c.supportCount as number) <= entryCount &&
      (c.confidence === "low" || c.confidence === "medium" ||
        c.confidence === "high") &&
      (c.tone === "negative" || c.tone === "positive") &&
      !containsCrisisPhrase(c.text) && !containsCrisisPhrase(c.basis);
    if (ok && cards.length < 3) {
      cards.push({
        kind: c.kind!, theme: c.theme!, text: c.text!.trim(),
        basis: c.basis!.trim(), supportCount: c.supportCount!,
        confidence: c.confidence!, tone: c.tone!,
      });
    }
  }
  return {cards, dropped: list.length - cards.length};
}

/** Analyzer B: consent, validation, crisis check, model, output filter. */
export async function analyzeWellness(
  deps: AnalyzeDeps,
  uid: string | undefined,
  data: unknown,
): Promise<AnalyzeResult> {
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in first.");
  }
  const model = deps.model();
  if (!model) {
    throw new HttpsError("failed-precondition", "The AI model is off.");
  }
  const consent = await deps.consent(uid);
  if (!consent?.insights || !consent.insightsModel || consent.insightsPaused) {
    throw new HttpsError(
      "permission-denied",
      "Wellness Insights with the AI model are not turned on.",
    );
  }
  const entries = parseEntries(data);
  if (entries.some((e) => containsCrisisPhrase(e.text))) {
    return {crisis: true, cards: [], dropped: 0};
  }
  let output: unknown;
  try {
    output = await model.analyze(entries);
  } catch (error) {
    console.error("insights: model call failed", (error as Error).message);
    throw new HttpsError("unavailable", "The AI model is unavailable.");
  }
  const {cards, dropped} = filterCards(output, entries.length);
  // Counts only: no entry or card text is ever logged.
  console.log("insights: analyzed", {entries: entries.length,
    cards: cards.length, dropped});
  return {crisis: false, cards, dropped};
}
