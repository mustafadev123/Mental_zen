/** What the app sends: redacted text only, plus weekday and tags. */
export interface RedactedEntry {
  weekday: string;
  tags: string[];
  text: string;
}

export interface ModelCard {
  kind: "pattern" | "trigger" | "correlation";
  theme: string;
  text: string;
  basis: string;
  supportCount: number;
  confidence: "low" | "medium" | "high";
  tone: "negative" | "positive";
}

/** A language model that returns the structured output below. */
export interface WellnessModel {
  analyze(entries: RedactedEntry[]): Promise<unknown>;
}

export const SYSTEM_PROMPT = [
  "You read a few short personal journal entries and point out gentle,",
  "non-clinical observations to help the writer reflect.",
  "Rules:",
  "- Never diagnose, name a condition, or suggest treatment or medication.",
  "- No causal or absolute claims. Use tentative words such as \"tend to\"",
  "  or \"often\". Never use: because, always, never, clearly, you are.",
  "- Each observation is one sentence of at most 30 words.",
  "- Report only patterns supported by at least 3 entries, and give",
  "  supportCount honestly. If nothing is clear, return an empty cards list.",
  "- Do not quote the entries, and do not guess who or where [NAME],",
  "  [PLACE] or other placeholders refer to.",
  "- kind: pattern (timing, such as a weekday), trigger (a situation linked",
  "  to lower or higher mood), correlation (two themes that appear together).",
  "- theme: one or two plain words for the topic, such as \"exams\" or",
  "  \"sleep\". tone: whether those entries read negative or positive.",
  "- At most 3 cards.",
].join("\n");

export const OUTPUT_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["cards"],
  properties: {
    cards: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: [
          "kind", "theme", "text", "basis", "supportCount", "confidence",
          "tone",
        ],
        properties: {
          kind: {type: "string", enum: ["pattern", "trigger", "correlation"]},
          theme: {type: "string"},
          text: {type: "string"},
          basis: {type: "string"},
          supportCount: {type: "integer"},
          confidence: {type: "string", enum: ["low", "medium", "high"]},
          tone: {type: "string", enum: ["negative", "positive"]},
        },
      },
    },
  },
} as const;

/** OpenAI Chat Completions with a strict JSON schema. */
export function openAiModel(options: {
  apiKey: string;
  model: string;
  fetch?: typeof fetch;
  timeoutMs?: number;
}): WellnessModel {
  const doFetch = options.fetch ?? fetch;
  return {
    async analyze(entries) {
      const response = await doFetch(
        "https://api.openai.com/v1/chat/completions",
        {
          method: "POST",
          headers: {
            "Authorization": `Bearer ${options.apiKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            model: options.model,
            messages: [
              {role: "system", content: SYSTEM_PROMPT},
              {role: "user", content: JSON.stringify({entries})},
            ],
            response_format: {
              type: "json_schema",
              json_schema: {
                name: "wellness_insights",
                strict: true,
                schema: OUTPUT_SCHEMA,
              },
            },
            max_completion_tokens: 2000,
          }),
          signal: AbortSignal.timeout(options.timeoutMs ?? 25_000),
        },
      );
      if (!response.ok) {
        throw new Error(`model request failed: ${response.status}`);
      }
      const body = await response.json() as {
        choices?: {message?: {content?: string; refusal?: string}}[];
      };
      const message = body.choices?.[0]?.message;
      if (!message?.content) throw new Error("model returned no content");
      return JSON.parse(message.content);
    },
  };
}
