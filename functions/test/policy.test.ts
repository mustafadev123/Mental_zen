import {describe, expect, test} from "@jest/globals";

import {
  decide,
  DecisionContext,
  dueSlots,
  ignoredInARow,
  isQuiet,
  localMoment,
  notificationFor,
  parseSettings,
  ReminderSettings,
} from "../src/reminders/policy";

const settings = (over: Partial<ReminderSettings> = {}): ReminderSettings => ({
  enabled: true,
  goal: "check_in",
  times: ["09:00", "20:00"],
  days: [1, 2, 3, 4, 5, 6, 7],
  quietStart: "22:00",
  quietEnd: "07:00",
  dailyCap: 2,
  timezone: "America/New_York",
  tokens: ["token-a"],
  resumedAt: null,
  ...over,
});

const context = (over: Partial<DecisionContext> = {}): DecisionContext => ({
  sentToday: 0,
  sentBeforeToday: [],
  activeDates: new Set(),
  goalMetToday: false,
  ...over,
});

// Wednesday 2026-12-09.
const slot = (time: string) => ({localDate: "2026-12-09", time, weekday: 3});
const at = (iso: string) => new Date(iso);

describe("quiet hours", () => {
  test("a window crossing midnight covers late night and early morning", () => {
    expect(isQuiet("22:00", "22:00", "07:00")).toBe(true);
    expect(isQuiet("23:59", "22:00", "07:00")).toBe(true);
    expect(isQuiet("00:00", "22:00", "07:00")).toBe(true);
    expect(isQuiet("06:59", "22:00", "07:00")).toBe(true);
    expect(isQuiet("07:00", "22:00", "07:00")).toBe(false);
    expect(isQuiet("21:59", "22:00", "07:00")).toBe(false);
  });

  test("a daytime window, and equal ends meaning none", () => {
    expect(isQuiet("13:00", "12:00", "14:00")).toBe(true);
    expect(isQuiet("14:00", "12:00", "14:00")).toBe(false);
    expect(isQuiet("03:00", "09:00", "09:00")).toBe(false);
  });
});

describe("decide", () => {
  test("sends when nothing applies", () => {
    expect(decide(settings(), slot("09:00"), context())).toEqual({
      action: "sent",
      reason: null,
      sentToday: 1,
      ignoredInARow: 0,
    });
  });

  test("days the user did not pick are skipped without a log", () => {
    expect(decide(settings({days: [1, 2]}), slot("09:00"), context()))
      .toBeNull();
  });

  test("quiet hours suppress", () => {
    expect(decide(settings(), slot("22:30"), context())?.reason)
      .toBe("quiet_hours");
  });

  test("the cap is at most 2, whatever is stored", () => {
    expect(decide(settings(), slot("20:00"), context({sentToday: 2}))?.reason)
      .toBe("cap");
    expect(
      decide(settings({dailyCap: 1}), slot("20:00"), context({sentToday: 1}))
        ?.reason,
    ).toBe("cap");
    expect(
      decide(settings({dailyCap: 5}), slot("20:00"), context({sentToday: 2}))
        ?.reason,
    ).toBe("cap");
  });

  test("a goal already met today suppresses", () => {
    expect(decide(settings(), slot("20:00"), context({goalMetToday: true}))
      ?.reason).toBe("goal_met");
  });

  test("no registered device suppresses", () => {
    expect(decide(settings({tokens: []}), slot("09:00"), context())?.reason)
      .toBe("no_device");
  });

  test("three ignored reminders pause, and pause wins over everything", () => {
    const sentBeforeToday = [
      {localDate: "2026-12-08", createdAt: at("2026-12-08T14:00:00Z")},
      {localDate: "2026-12-07", createdAt: at("2026-12-07T14:00:00Z")},
      {localDate: "2026-12-06", createdAt: at("2026-12-06T14:00:00Z")},
    ];
    expect(decide(settings(), slot("22:30"), context({sentBeforeToday})))
      .toEqual({
        action: "suppressed",
        reason: "paused",
        sentToday: 0,
        ignoredInARow: 3,
      });
    expect(decide(
      settings(),
      slot("09:00"),
      context({sentBeforeToday: sentBeforeToday.slice(0, 2)}),
    )?.action).toBe("sent");
  });
});

describe("ignored in a row", () => {
  const sends = [
    {localDate: "2026-12-08", createdAt: at("2026-12-09T01:00:00Z")},
    {localDate: "2026-12-08", createdAt: at("2026-12-08T14:00:00Z")},
    {localDate: "2026-12-07", createdAt: at("2026-12-07T14:00:00Z")},
    {localDate: "2026-12-06", createdAt: at("2026-12-06T14:00:00Z")},
  ];

  test("counts until the first answered day", () => {
    expect(ignoredInARow(sends, new Set(), null)).toBe(4);
    expect(ignoredInARow(sends, new Set(["2026-12-07"]), null)).toBe(2);
    expect(ignoredInARow(sends, new Set(["2026-12-08"]), null)).toBe(0);
  });

  test("resuming starts the count again", () => {
    expect(ignoredInARow(sends, new Set(), at("2026-12-08T12:00:00Z")))
      .toBe(2);
  });
});

describe("local time and due slots", () => {
  test("local date, time and weekday follow the user's timezone", () => {
    // 03:30 UTC on Dec 10 is 22:30 on Wednesday Dec 9 in New York.
    expect(localMoment(at("2026-12-10T03:30:00Z"), "America/New_York"))
      .toEqual({localDate: "2026-12-09", time: "22:30", weekday: 3});
    expect(localMoment(at("2026-12-10T03:30:00Z"), "Asia/Kolkata"))
      .toEqual({localDate: "2026-12-10", time: "09:00", weekday: 4});
  });

  test("a slot is due in the run that covers it, and only that one", () => {
    const s = settings({times: ["09:00"]});
    expect(dueSlots(at("2026-12-09T14:00:00Z"), s).map((d) => d.logId))
      .toEqual(["2026-12-09_0900"]);
    expect(dueSlots(at("2026-12-09T14:14:59Z"), s)).toHaveLength(1);
    expect(dueSlots(at("2026-12-09T14:15:00Z"), s)).toHaveLength(0);
    expect(dueSlots(at("2026-12-09T13:59:00Z"), s)).toHaveLength(0);
  });

  test("a run spanning midnight finds the slot on the right day", () => {
    const s = settings({times: ["23:55"], timezone: "UTC"});
    const due = dueSlots(at("2026-12-10T00:05:00Z"), s);
    expect(due.map((d) => d.logId)).toEqual(["2026-12-09_2355"]);
  });

  test("daylight saving: a repeated time keeps one id, a skipped one never fires", () => {
    const s = settings({times: ["01:30"]});
    // Nov 1 2026: 01:30 happens twice in New York.
    const first = dueSlots(at("2026-11-01T05:30:00Z"), s);
    const second = dueSlots(at("2026-11-01T06:30:00Z"), s);
    expect(first[0].logId).toBe("2026-11-01_0130");
    expect(second[0].logId).toBe(first[0].logId);
    // Mar 8 2026: 02:30 does not exist in New York.
    const spring = settings({times: ["02:30"]});
    const runs = [0, 15, 30, 45, 60, 75, 90].map((m) =>
      dueSlots(new Date(Date.UTC(2026, 2, 8, 6, 45 + m)), spring));
    expect(runs.flat()).toHaveLength(0);
  });
});

describe("parseSettings", () => {
  const valid = {
    enabled: true,
    goal: "journal",
    times: ["08:00"],
    days: [1, 3, 5],
    quietStart: "22:00",
    quietEnd: "07:00",
    dailyCap: 1,
    timezone: "Europe/Berlin",
    tokens: ["t1"],
  };

  test("accepts a valid schedule", () => {
    expect(parseSettings(valid)).toMatchObject({goal: "journal", dailyCap: 1});
  });

  test("rejects disabled or malformed schedules", () => {
    expect(parseSettings({...valid, enabled: false})).toBeNull();
    expect(parseSettings({...valid, goal: "streak"})).toBeNull();
    expect(parseSettings({...valid, times: []})).toBeNull();
    expect(parseSettings({...valid, times: ["1:00"]})).toBeNull();
    expect(parseSettings({...valid, times: ["08:00", "09:00", "10:00"]}))
      .toBeNull();
    expect(parseSettings({...valid, days: [0]})).toBeNull();
    expect(parseSettings({...valid, timezone: "Mars/Olympus"})).toBeNull();
    expect(parseSettings({...valid, dailyCap: 0})).toBeNull();
    expect(parseSettings(undefined)).toBeNull();
  });
});

test("notification text never includes personal data", () => {
  for (const goal of ["check_in", "journal", "reflect"] as const) {
    const {title, body} = notificationFor(goal);
    expect(title).toBe("Mental Zen");
    expect(body.length).toBeLessThan(80);
  }
});
