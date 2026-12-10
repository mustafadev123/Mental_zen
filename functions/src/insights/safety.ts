/**
 * Mirrors lib/domain/services/crisis_safety.dart and prompt_safety_filter.dart
 * so the server applies the same rules as the app.
 */

const CRISIS = [
  "kill myself", "killing myself", "end my life", "ending my life",
  "take my own life", "want to die", "wanna die", "better off dead",
  "no reason to live", "end it all", "self harm", "self-harm", "selfharm",
  "hurt myself", "hurting myself", "cut myself", "cutting myself",
  "suicide", "suicidal", "overdose",
];

export function containsCrisisPhrase(text: string): boolean {
  const normalized = text.toLowerCase().replace(/\s+/g, " ");
  return CRISIS.some((p) => normalized.includes(p));
}

const DIAGNOSTIC = [
  "depress", "anxiety disorder", "disorder", "bipolar", "ptsd", "adhd",
  "diagnos", "symptom", "mental illness", "clinical", "patholog", "therapy",
  "medication",
];
const CAUSAL = [
  "because", "causes", "caused", "leads to", "led to", "due to",
  "results in", "makes you",
];
const ABSOLUTE = [
  "always", "never", "everyone", "nobody", "nothing", "definitely",
  "certainly", "clearly", "obviously", "you are", "you're",
];
export const MAX_WORDS = 40;

export function wordCount(text: string): number {
  return text.trim().split(/\s+/).filter((w) => w.length > 0).length;
}

function escape(term: string): string {
  return term.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

/** The first rule a card's text breaks, or null. */
export function statementViolation(text: string): string | null {
  const trimmed = text.trim();
  if (!trimmed) return "empty";
  if (wordCount(trimmed) > MAX_WORDS) return `longer than ${MAX_WORDS} words`;
  const lower = ` ${trimmed.toLowerCase()} `;
  for (const [terms, kind] of [
    [DIAGNOSTIC, "diagnostic"],
    [CAUSAL, "causal"],
    [ABSOLUTE, "absolute"],
  ] as const) {
    for (const term of terms) {
      if (new RegExp(`\\b${escape(term)}`).test(lower)) {
        return `${kind} term "${term}"`;
      }
    }
  }
  return null;
}

/** Leftover personal details the model must never echo back. */
export function looksPersonal(text: string): boolean {
  return /\d|@|https?:\/\/|www\./i.test(text);
}
