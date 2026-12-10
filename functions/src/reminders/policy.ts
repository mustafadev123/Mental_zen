/**
 * Reminder policy (Section 5, controlled reminders). Pure functions only:
 * no Firestore, no clock. The scheduler gathers the facts and this module
 * decides whether a reminder is sent or suppressed, and why.
 */

export type Goal = "check_in" | "journal" | "reflect";
export type Reason =
  | "paused"
  | "quiet_hours"
  | "goal_met"
  | "cap"
  | "no_device";
export type Action = "sent" | "suppressed";

export const GOALS: readonly Goal[] = ["check_in", "journal", "reflect"];
export const DAILY_CAP_MAX = 2;
export const PAUSE_AFTER_IGNORED = 3;
export const MAX_TIMES = 2;
export const MAX_TOKENS = 5;
/** The scheduler runs this often; each run covers the slots since the last. */
export const RUN_INTERVAL_MINUTES = 15;

export interface ReminderSettings {
  enabled: boolean;
  goal: Goal;
  /** "HH:mm", one or two, local time. */
  times: string[];
  /** ISO weekdays, 1 = Monday ... 7 = Sunday. */
  days: number[];
  quietStart: string;
  quietEnd: string;
  dailyCap: number;
  timezone: string;
  tokens: string[];
  /** Set when the user resumes after an auto-pause. */
  resumedAt: Date | null;
}

const HHMM = /^([01][0-9]|2[0-3]):[0-5][0-9]$/;

export function isTime(value: unknown): value is string {
  return typeof value === "string" && HHMM.test(value);
}

export function minutesOf(time: string): number {
  return Number(time.slice(0, 2)) * 60 + Number(time.slice(3, 5));
}

export function isValidTimeZone(zone: unknown): zone is string {
  if (typeof zone !== "string" || zone.length === 0 || zone.length > 64) {
    return false;
  }
  try {
    new Intl.DateTimeFormat("en-US", {timeZone: zone});
    return true;
  } catch {
    return false;
  }
}

/** Null when the stored document is not a usable schedule. */
export function parseSettings(
  data: Record<string, unknown> | undefined,
): ReminderSettings | null {
  if (!data) return null;
  const {goal, times, days, quietStart, quietEnd, dailyCap, timezone} = data;
  if (
    data.enabled !== true ||
    !GOALS.includes(goal as Goal) ||
    !Array.isArray(times) ||
    times.length < 1 ||
    times.length > MAX_TIMES ||
    !times.every(isTime) ||
    !Array.isArray(days) ||
    days.length < 1 ||
    !days.every((d) => Number.isInteger(d) && d >= 1 && d <= 7) ||
    !isTime(quietStart) ||
    !isTime(quietEnd) ||
    !Number.isInteger(dailyCap) ||
    (dailyCap as number) < 1 ||
    !isValidTimeZone(timezone)
  ) {
    return null;
  }
  const tokens = Array.isArray(data.tokens) ?
    data.tokens.filter((t): t is string => typeof t === "string") :
    [];
  const resumed = data.resumedAt as {toDate?: () => Date} | Date | undefined;
  return {
    enabled: true,
    goal: goal as Goal,
    times: [...new Set(times as string[])],
    days: days as number[],
    quietStart: quietStart as string,
    quietEnd: quietEnd as string,
    // Never more than two a day, whatever is stored.
    dailyCap: Math.min(dailyCap as number, DAILY_CAP_MAX),
    timezone: timezone as string,
    tokens: tokens.slice(0, MAX_TOKENS),
    resumedAt: resumed instanceof Date ?
      resumed :
      typeof resumed?.toDate === "function" ? resumed.toDate() : null,
  };
}

/**
 * Inside quiet hours. A window may cross midnight (22:00-07:00); the end
 * minute is not quiet. Equal start and end means no quiet hours.
 */
export function isQuiet(time: string, start: string, end: string): boolean {
  const t = minutesOf(time);
  const s = minutesOf(start);
  const e = minutesOf(end);
  if (s === e) return false;
  return s < e ? t >= s && t < e : t >= s || t < e;
}

export interface LocalMoment {
  /** yyyy-mm-dd in the user's timezone. */
  localDate: string;
  /** HH:mm in the user's timezone. */
  time: string;
  /** ISO weekday, 1 = Monday. */
  weekday: number;
}

const WEEKDAYS: Record<string, number> = {
  Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7,
};
const formatters = new Map<string, Intl.DateTimeFormat>();

export function localMoment(instant: Date, timeZone: string): LocalMoment {
  let format = formatters.get(timeZone);
  if (!format) {
    format = new Intl.DateTimeFormat("en-US", {
      timeZone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      weekday: "short",
      hourCycle: "h23",
    });
    formatters.set(timeZone, format);
  }
  const parts: Record<string, string> = {};
  for (const part of format.formatToParts(instant)) {
    parts[part.type] = part.value;
  }
  return {
    localDate: `${parts.year}-${parts.month}-${parts.day}`,
    time: `${parts.hour}:${parts.minute}`,
    weekday: WEEKDAYS[parts.weekday],
  };
}

export interface DueSlot extends LocalMoment {
  /** The instant the slot fell on. */
  at: Date;
  /** Stable log document id: one log per slot, so retries are harmless. */
  logId: string;
}

/**
 * Reminder times that fell in (now - interval, now]. Walking the minutes
 * handles midnight and daylight-saving changes: a skipped local time never
 * occurs and a repeated one maps to the same log id.
 */
export function dueSlots(
  now: Date,
  settings: Pick<ReminderSettings, "times" | "timezone">,
  intervalMinutes = RUN_INTERVAL_MINUTES,
): DueSlot[] {
  const end = Math.floor(now.getTime() / 60_000) * 60_000;
  const due = new Map<string, DueSlot>();
  for (let i = intervalMinutes - 1; i >= 0; i--) {
    const at = new Date(end - i * 60_000);
    const moment = localMoment(at, settings.timezone);
    if (!settings.times.includes(moment.time)) continue;
    const logId = `${moment.localDate}_${moment.time.replace(":", "")}`;
    if (!due.has(logId)) due.set(logId, {...moment, at, logId});
  }
  return [...due.values()];
}

export interface PastSend {
  localDate: string;
  createdAt: Date;
}

/**
 * Reminders sent before today, newest first, that the user did not come
 * back for (no check-in or entry that day), counted until the first one
 * they did answer or until they resumed.
 */
export function ignoredInARow(
  sentBeforeToday: PastSend[],
  activeDates: ReadonlySet<string>,
  resumedAt: Date | null,
): number {
  let count = 0;
  for (const send of sentBeforeToday) {
    if (resumedAt && send.createdAt.getTime() <= resumedAt.getTime()) break;
    if (activeDates.has(send.localDate)) break;
    count++;
  }
  return count;
}

export interface DecisionContext {
  /** Reminders already sent today. */
  sentToday: number;
  sentBeforeToday: PastSend[];
  activeDates: ReadonlySet<string>;
  /** The goal is already done today (e.g. checked in). */
  goalMetToday: boolean;
}

export interface Decision {
  action: Action;
  reason: Reason | null;
  /** Sent today including this one. */
  sentToday: number;
  ignoredInARow: number;
}

/**
 * Null when the day is not one the user picked (nothing to explain).
 * Otherwise the first rule that applies, in this order: paused, quiet
 * hours, goal met, daily cap, no device; else sent.
 */
export function decide(
  settings: ReminderSettings,
  slot: LocalMoment,
  context: DecisionContext,
): Decision | null {
  if (!settings.days.includes(slot.weekday)) return null;
  const ignored = ignoredInARow(
    context.sentBeforeToday,
    context.activeDates,
    settings.resumedAt,
  );
  const suppress = (reason: Reason): Decision => ({
    action: "suppressed",
    reason,
    sentToday: context.sentToday,
    ignoredInARow: ignored,
  });
  if (ignored >= PAUSE_AFTER_IGNORED) return suppress("paused");
  if (isQuiet(slot.time, settings.quietStart, settings.quietEnd)) {
    return suppress("quiet_hours");
  }
  if (context.goalMetToday) return suppress("goal_met");
  if (context.sentToday >= Math.min(settings.dailyCap, DAILY_CAP_MAX)) {
    return suppress("cap");
  }
  if (settings.tokens.length === 0) return suppress("no_device");
  return {
    action: "sent",
    reason: null,
    sentToday: context.sentToday + 1,
    ignoredInARow: ignored,
  };
}

/** Notification copy: never personal data, never journal or mood content. */
export function notificationFor(goal: Goal): {title: string; body: string} {
  switch (goal) {
  case "journal":
    return {
      title: "Mental Zen",
      body: "A few lines in your journal, whenever you're ready.",
    };
  case "reflect":
    return {
      title: "Mental Zen",
      body: "Today's reflective prompt is waiting for you.",
    };
  default:
    return {
      title: "Mental Zen",
      body: "A 10-second mood check-in, whenever you're ready.",
    };
  }
}
