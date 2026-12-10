import {describe, expect, jest, test} from "@jest/globals";

import {
  analyzeWellness,
  AnalyzeDeps,
  Consent,
  filterCards,
} from "../src/insights/analyze";
import {openAiModel, WellnessModel} from "../src/insights/model";
import {statementViolation} from "../src/insights/safety";

const entry = (text: string, weekday = "Monday", tags = ["exams"]) =>
  ({weekday, tags, text});
const entries = (n = 6, text = "Exams were rough and I felt tired.") =>
  Array.from({length: n}, () => entry(text));

const goodCard = {
  kind: "trigger",
  theme: "exams",
  text: "Entries about exams tend to read more negative.",
  basis: "4 of 6 entries mention exams with a low tone.",
  supportCount: 4,
  confidence: "medium",
  tone: "negative",
};

function deps(
  over: {consent?: Consent | null; model?: WellnessModel | null} = {},
): AnalyzeDeps {
  return {
    consent: async () => over.consent === undefined ?
      {insights: true, insightsModel: true, insightsPaused: false} :
      over.consent,
    model: () => over.model === undefined ?
      {analyze: async () => ({cards: [goodCard]})} :
      over.model,
  };
}

describe("analyzeWellness", () => {
  test("returns filtered cards for a consenting user", async () => {
    const result = await analyzeWellness(deps(), "alice", {entries: entries()});
    expect(result).toEqual({crisis: false, cards: [goodCard], dropped: 0});
  });

  test("requires sign-in, a configured model and consent", async () => {
    await expect(analyzeWellness(deps(), undefined, {entries: entries()}))
      .rejects.toMatchObject({code: "unauthenticated"});
    await expect(analyzeWellness(deps({model: null}), "alice",
      {entries: entries()})).rejects.toMatchObject({code: "failed-precondition"});
    for (const consent of [
      null,
      {insights: false, insightsModel: true, insightsPaused: false},
      {insights: true, insightsModel: false, insightsPaused: false},
      {insights: true, insightsModel: true, insightsPaused: true},
    ]) {
      await expect(analyzeWellness(deps({consent}), "alice",
        {entries: entries()})).rejects.toMatchObject({code: "permission-denied"});
    }
  });

  test("crisis language never reaches the model", async () => {
    const analyze = jest.fn(async () => ({cards: [goodCard]}));
    const result = await analyzeWellness(deps({model: {analyze}}), "alice", {
      entries: [...entries(5), entry("Some nights I want to die.")],
    });
    expect(result).toEqual({crisis: true, cards: [], dropped: 0});
    expect(analyze).not.toHaveBeenCalled();
  });

  test("rejects unredacted or malformed input", async () => {
    for (const bad of [
      {entries: entries(5)},
      {entries: entries(21)},
      {entries: [...entries(5), entry("Call me on 555 0199")]},
      {entries: [...entries(5), entry("mail sam@x.edu")]},
      {entries: [...entries(5), entry("ok", "Someday")]},
      {entries: [...entries(5), entry("x".repeat(801))]},
      {},
    ]) {
      await expect(analyzeWellness(deps(), "alice", bad))
        .rejects.toMatchObject({code: "invalid-argument"});
    }
  });

  test("a model failure is reported as unavailable", async () => {
    const model = {analyze: async () => {
      throw new Error("boom");
    }};
    await expect(analyzeWellness(deps({model}), "alice", {entries: entries()}))
      .rejects.toMatchObject({code: "unavailable"});
  });
});

describe("filterCards", () => {
  test("drops unsafe, unsupported or malformed cards; keeps at most 3", () => {
    const bad = [
      {...goodCard, text: "You are clearly depressed."},
      {...goodCard, text: "Exams lead to stress because of pressure."},
      {...goodCard, supportCount: 2},
      {...goodCard, supportCount: 9},
      {...goodCard, kind: "diagnosis"},
      {...goodCard, text: "You mentioned 3 people at [PLACE]."},
      {...goodCard, basis: "Mentions of suicide appear twice."},
      {...goodCard, text: "word ".repeat(41)},
    ];
    const output = {cards: [...bad, goodCard, goodCard, goodCard, goodCard]};
    const {cards, dropped} = filterCards(output, 6);
    expect(cards).toHaveLength(3);
    expect(dropped).toBe(bad.length + 1);
    expect(filterCards({nope: true}, 6)).toEqual({cards: [], dropped: 0});
  });

  test("the safety rules match the app's", () => {
    expect(statementViolation("Entries about sleep tend to read lower."))
      .toBeNull();
    expect(statementViolation("You always feel bad")).toContain("absolute");
    expect(statementViolation("Signs of a disorder")).toContain("diagnostic");
  });
});

describe("openAiModel", () => {
  test("sends a strict schema and the redacted entries only", async () => {
    let sent: {url: string; init: RequestInit} | undefined;
    const fakeFetch = (async (url: string, init: RequestInit) => {
      sent = {url, init};
      return new Response(JSON.stringify({
        choices: [{message: {content: JSON.stringify({cards: [goodCard]})}}],
      }), {status: 200});
    }) as unknown as typeof fetch;
    const model = openAiModel({apiKey: "sk-test", model: "test-model",
      fetch: fakeFetch});

    expect(await model.analyze(entries(6))).toEqual({cards: [goodCard]});
    expect(sent!.url).toBe("https://api.openai.com/v1/chat/completions");
    const headers = sent!.init.headers as Record<string, string>;
    expect(headers.Authorization).toBe("Bearer sk-test");
    const body = JSON.parse(sent!.init.body as string);
    expect(body.model).toBe("test-model");
    expect(body.response_format.json_schema.strict).toBe(true);
    expect(JSON.parse(body.messages[1].content).entries).toHaveLength(6);
  });

  test("an HTTP error or empty reply throws", async () => {
    const status = (code: number, body: unknown) => (async () =>
      new Response(JSON.stringify(body), {status: code})) as unknown as
      typeof fetch;
    await expect(openAiModel({apiKey: "k", model: "m",
      fetch: status(429, {})}).analyze(entries())).rejects.toThrow("429");
    await expect(openAiModel({apiKey: "k", model: "m",
      fetch: status(200, {choices: [{message: {refusal: "no"}}]})})
      .analyze(entries())).rejects.toThrow("no content");
  });
});
