import { tokens } from './normalize.ts';

/**
 * Relative-date resolution for the bots: «امبارح»، «بكره»، «يوم السبت»
 * resolve to concrete ISO dates against the session's "today", so a
 * question about a day that is not today is answered for THAT day
 * instead of silently falling back to today's data.
 *
 * Resolution is word-based on normalized tokens. Explicit relative words
 * (امبارح/بكره/أول امبارح/بعد بكره) win first; a bare weekday name is
 * direction-sensitive — the caller says whether it means the most recent
 * past occurrence (records: absence, lateness) or the next future one
 * (plans: schedule, homework due). "Today" itself resolves when its own
 * words appear (النهارده/اليوم) and when the weekday IS today.
 */

export interface DayScope {
  /** ISO date (yyyy-mm-dd). */
  date: string;
  /** Arabic label for answers («امبارح»، «يوم السبت»). */
  label: string;
}

export const DAY_NAMES_AR = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];

/** Weekday name (normalized spelling) → JS day-of-week (0 = Sunday). */
const WEEKDAY_TOKENS: Record<string, number> = {
  الاحد: 0, الحد: 0,
  الاتنين: 1, الاثنين: 1,
  التلات: 2, الثلاثاء: 2,
  الاربع: 3, الاربعاء: 3,
  الخميس: 4,
  الجمعه: 5,
  السبت: 6,
};

export function addDays(iso: string, days: number): string {
  const d = new Date(iso + 'T12:00:00Z');
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

function dayOfWeek(iso: string): number {
  return new Date(iso + 'T12:00:00Z').getUTCDay();
}

/**
 * Resolve the day a text refers to, or null when it names no day.
 * `direction` only disambiguates bare weekday names.
 */
export function resolveDayScope(text: string, today: string, direction: 'past' | 'future'): DayScope | null {
  const toks = tokens(text);
  const has = (w: string) => toks.includes(w);
  const pair = (a: string, b: string) => toks.some((t, i) => t === a && toks[i + 1] === b);

  if (pair('اول', 'امبارح') || pair('اول', 'امس')) return { date: addDays(today, -2), label: 'أول امبارح' };
  if (has('امبارح') || has('امس')) return { date: addDays(today, -1), label: 'امبارح' };
  if (pair('بعد', 'بكره')) return { date: addDays(today, 2), label: 'بعد بكره' };
  if (has('بكره') || has('غدا')) return { date: addDays(today, 1), label: 'بكره' };
  if (has('النهارده') || has('اليوم')) return { date: today, label: 'النهارده' };

  for (const t of toks) {
    const target = WEEKDAY_TOKENS[t];
    if (target === undefined) continue;
    const dow = dayOfWeek(today);
    const delta = direction === 'past'
      ? -((dow - target + 7) % 7)
      : (target - dow + 7) % 7;
    const date = addDays(today, delta);
    return { date, label: date === today ? 'النهارده' : `يوم ${DAY_NAMES_AR[target]}` };
  }
  return null;
}
