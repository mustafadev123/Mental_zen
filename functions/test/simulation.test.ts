import {describe, expect, test} from "@jest/globals";

import {
  decide,
  Decision,
  dueSlots,
  isQuiet,
  localMoment,
  PastSend,
  ReminderSettings,
} from "../src/reminders/policy";

interface Logged extends Decision {
  logId: string;
  localDate: string;
  time: string;
  createdAt: Date;
}

/**
 * Runs the scheduler policy every 15 minutes for 14 days, keeping the log
 * and the user's check-ins the way the runner does.
 */
function simulate(
  settings: ReminderSettings,
  checkIns: Record<string, string>,
  options: {resumeAt?: Date} = {},
): Logged[] {
  const start = Date.UTC(2026, 9, 26, 4, 0); // Oct 26, 00:00 in New York
  const log = new Map<string, Logged>();
  for (let t = start; t < start + 14 * 86_400_000; t += 15 * 60_000) {
    const now = new Date(t);
    if (options.resumeAt && now >= options.resumeAt) {
      settings = {...settings, resumedAt: options.resumeAt};
    }
    const current = localMoment(now, settings.timezone);
    const active = (date: string) => checkIns[date] !== undefined &&
      (date < current.localDate ||
        (date === current.localDate && checkIns[date] <= current.time));
    for (const slot of dueSlots(now, settings)) {
      if (log.has(slot.logId)) continue;
      const events = [...log.values()].filter((e) => e.action === "sent");
      const sentBeforeToday: PastSend[] = events
        .filter((e) => e.localDate < slot.localDate)
        .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
      const dates = new Set(sentBeforeToday.map((e) => e.localDate));
      const decision = decide(settings, slot, {
        sentToday: events.filter((e) => e.localDate === slot.localDate).length,
        sentBeforeToday,
        activeDates: new Set([...dates].filter(active)),
        goalMetToday: active(slot.localDate),
      });
      if (decision) {
        log.set(slot.logId, {
          ...decision,
          logId: slot.logId,
          localDate: slot.localDate,
          time: slot.time,
          createdAt: now,
        });
      }
    }
  }
  return [...log.values()];
}

const base: ReminderSettings = {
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
};

const day = (n: number) => {
  const d = new Date(Date.UTC(2026, 9, 26 + n));
  return d.toISOString().slice(0, 10);
};

function invariants(log: Logged[], settings: ReminderSettings) {
  const ids = log.map((e) => e.logId);
  expect(new Set(ids).size).toBe(ids.length);
  const sentPerDay = new Map<string, number>();
  for (const e of log.filter((x) => x.action === "sent")) {
    expect(isQuiet(e.time, settings.quietStart, settings.quietEnd)).toBe(false);
    sentPerDay.set(e.localDate, (sentPerDay.get(e.localDate) ?? 0) + 1);
  }
  for (const count of sentPerDay.values()) {
    expect(count).toBeLessThanOrEqual(Math.min(settings.dailyCap, 2));
  }
}

describe("simulated 14 days (crossing the daylight-saving change)", () => {
  // Checks in at 10:00 on the first three days, then stops; resumes on day 9.
  const checkIns = {[day(0)]: "10:00", [day(1)]: "10:00", [day(2)]: "10:00"};

  test("every slot is decided once, with quiet hours and cap respected", () => {
    const settings = {...base, times: ["09:00", "22:30"]};
    const log = simulate(settings, checkIns);
    invariants(log, settings);
    // 2 slots a day for 14 days, including Nov 1 when clocks go back.
    expect(log).toHaveLength(28);
    expect(log.filter((e) => e.time === "22:30")
      .every((e) => e.reason === "quiet_hours" || e.reason === "paused"))
      .toBe(true);
  });

  test("pauses after 3 unanswered reminders and stays paused", () => {
    const log = simulate(base, checkIns);
    invariants(log, base);
    const byId = new Map(log.map((e) => [e.logId, e]));
    // Days 0-2: morning sent, evening skipped because the user checked in.
    expect(byId.get(`${day(0)}_0900`)?.action).toBe("sent");
    expect(byId.get(`${day(0)}_2000`)?.reason).toBe("goal_met");
    // Days 3-4: no check-ins, both reminders sent (cap 2).
    for (const n of [3, 4]) {
      expect(byId.get(`${day(n)}_0900`)?.action).toBe("sent");
      expect(byId.get(`${day(n)}_2000`)?.action).toBe("sent");
    }
    // Day 5 onwards: 4 ignored reminders, so everything is paused.
    for (let n = 5; n < 14; n++) {
      expect(byId.get(`${day(n)}_0900`)?.reason).toBe("paused");
      expect(byId.get(`${day(n)}_2000`)?.reason).toBe("paused");
    }
    expect(byId.get(`${day(5)}_0900`)?.ignoredInARow).toBe(4);
  });

  test("resuming sends again, and a check-in stops the evening one", () => {
    const resumeAt = new Date(Date.UTC(2026, 10, 4, 17, 0)); // day 9, noon
    const log = simulate(base, {...checkIns, [day(10)]: "10:00"}, {resumeAt});
    invariants(log, base);
    const byId = new Map(log.map((e) => [e.logId, e]));
    expect(byId.get(`${day(9)}_0900`)?.reason).toBe("paused");
    expect(byId.get(`${day(9)}_2000`)?.action).toBe("sent");
    expect(byId.get(`${day(10)}_0900`)?.action).toBe("sent");
    expect(byId.get(`${day(10)}_2000`)?.reason).toBe("goal_met");
  });

  test("a cap of 1 suppresses the second reminder of the day", () => {
    const settings = {...base, dailyCap: 1};
    const log = simulate(settings, {});
    invariants(log, settings);
    const byId = new Map(log.map((e) => [e.logId, e]));
    expect(byId.get(`${day(0)}_0900`)?.action).toBe("sent");
    expect(byId.get(`${day(0)}_2000`)?.reason).toBe("cap");
    // Three ignored sends (days 0-2) pause from day 3.
    expect(byId.get(`${day(3)}_0900`)?.reason).toBe("paused");
  });

  test("only the chosen weekdays are considered", () => {
    const settings = {...base, days: [6, 7]};
    const log = simulate(settings, {});
    expect(new Set(log.map((e) => localMoment(
      new Date(`${e.localDate}T12:00:00Z`), "UTC").weekday)))
      .toEqual(new Set([6, 7]));
  });
});
