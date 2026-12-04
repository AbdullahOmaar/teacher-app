import type { MisterData, Group } from './data.ts';

/**
 * Deeper reports for the Mister bot (round 2): group comparison,
 * collection over a chosen date range, and homework over a weekly range.
 *
 * One computation home shared by the free-text brain (mister/bot.ts) and
 * the button flows (mister/guide.ts), so a number can never differ
 * between the typed question and the tapped report.
 *
 * Ranges are honest about the demo dataset's shape: invoices carry a
 * `due` date and a `month`, so day/week ranges filter on `due`, and
 * month ranges filter on `month`. A range with nothing in it reports
 * zero — it never invents rows.
 */

export type CollectionRange = 'today' | 'yesterday' | 'week' | 'last_week' | 'month' | 'last_month' | 'all';
export type HomeworkRange = 'week' | 'next_week' | 'all';

export const COLLECTION_RANGE_LABELS: Record<CollectionRange, string> = {
  today: 'النهارده',
  yesterday: 'امبارح',
  week: 'الأسبوع ده',
  last_week: 'الأسبوع اللي فات',
  month: 'الشهر ده',
  last_month: 'الشهر اللي فات',
  all: 'الكل من الأول',
};

export const HOMEWORK_RANGE_LABELS: Record<HomeworkRange, string> = {
  week: 'الأسبوع ده',
  next_week: 'الأسبوع الجاي',
  all: 'الكل',
};

export function addDays(iso: string, days: number): string {
  const d = new Date(iso + 'T12:00:00Z');
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Sunday..Saturday window containing `iso` (the dataset's week convention). */
export function weekWindow(iso: string): { start: string; end: string } {
  const dow = new Date(iso + 'T12:00:00Z').getUTCDay();
  return { start: addDays(iso, -dow), end: addDays(iso, 6 - dow) };
}

export function nextWeekWindow(iso: string): { start: string; end: string } {
  const w = weekWindow(iso);
  return { start: addDays(w.start, 7), end: addDays(w.end, 7) };
}

function monthShift(iso: string, delta: number): string {
  const [y, m] = iso.slice(0, 7).split('-').map(Number);
  const d = new Date(Date.UTC(y, m - 1 + delta, 1));
  return d.toISOString().slice(0, 7);
}

export interface CollectionTotals {
  collected: number;
  expected: number;
  remaining: number;
  invoices: number;
}

/** Collection totals over a range: paid sums of the invoices in range. */
export function collectionTotals(data: MisterData, today: string, range: CollectionRange): CollectionTotals {
  const week = weekWindow(today);
  const lastWeek = { start: addDays(week.start, -7), end: addDays(week.end, -7) };
  const month = today.slice(0, 7);
  const rows = data.invoices().filter((i) => {
    switch (range) {
      case 'today': return i.due === today;
      case 'yesterday': return i.due === addDays(today, -1);
      case 'week': return i.due >= week.start && i.due <= week.end;
      case 'last_week': return i.due >= lastWeek.start && i.due <= lastWeek.end;
      case 'month': return i.month === month;
      case 'last_month': return i.month === monthShift(today, -1);
      case 'all': return true;
    }
  });
  const collected = rows.reduce((a, i) => a + i.paid, 0);
  const expected = rows.reduce((a, i) => a + i.amount, 0);
  return { collected, expected, remaining: expected - collected, invoices: rows.length };
}

export function collectionText(data: MisterData, today: string, range: CollectionRange): string {
  const t = collectionTotals(data, today, range);
  const label = COLLECTION_RANGE_LABELS[range];
  if (!t.invoices) return `تحصيل ${label}: مفيش فواتير مستحقة في النطاق ده.`;
  return `تحصيل ${label}: حصّلت ${t.collected} ج من أصل ${t.expected} ج (${t.invoices} فاتورة)، ولسه باقي ${t.remaining} ج عند الطلاب.`;
}

/** Homework lines for one range: each item with who has not submitted yet. */
export function homeworkRangeText(
  data: MisterData,
  today: string,
  range: HomeworkRange,
  nameOf: (sid: string) => string,
): string {
  const win = range === 'week' ? weekWindow(today) : range === 'next_week' ? nextWeekWindow(today) : undefined;
  const rows = data.homework()
    .filter((h) => !win || (h.due >= win.start && h.due <= win.end))
    .sort((a, b) => a.due.localeCompare(b.due));
  const label = HOMEWORK_RANGE_LABELS[range];
  if (!rows.length) return `واجبات ${label}: مفيش واجبات تسليمها في النطاق ده.`;
  const lines = rows.map((h) => {
    const missing = data.submissions().filter((s) => s.homeworkId === h.id && s.status === 'missing').map((s) => nameOf(s.studentId));
    const gname = data.groups().find((x) => x.id === h.groupId)?.name ?? '';
    return `• ${h.title} (${gname}، التسليم ${h.due.slice(8)}/${h.due.slice(5, 7)}): ${missing.length ? 'لسه مسلمش: ' + missing.join('، ') : 'الكل سلّم ✅'}`;
  });
  return `واجبات ${label}:\n` + lines.join('\n');
}

interface GroupMetrics {
  students: number;
  presentRate: number | null;
  absences: number;
  homeworkRate: number | null;
  collected: number;
  expected: number;
}

function groupMetrics(data: MisterData, g: Group): GroupMetrics {
  const sids = new Set(data.students().filter((s) => s.groupId === g.id).map((s) => s.id));
  const att = data.attendance().filter((a) => sids.has(a.studentId));
  const present = att.filter((a) => a.status === 'present' || a.status === 'late').length;
  const hws = data.homework().filter((h) => h.groupId === g.id);
  let subTotal = 0;
  let subDone = 0;
  for (const h of hws) {
    for (const s of data.submissions()) {
      if (s.homeworkId !== h.id) continue;
      subTotal++;
      if (s.status === 'submitted') subDone++;
    }
  }
  const inv = data.invoices().filter((i) => sids.has(i.studentId));
  return {
    students: sids.size,
    presentRate: att.length ? Math.round((present / att.length) * 100) : null,
    absences: att.filter((a) => a.status === 'absent').length,
    homeworkRate: subTotal ? Math.round((subDone / subTotal) * 100) : null,
    collected: inv.reduce((a, i) => a + i.paid, 0),
    expected: inv.reduce((a, i) => a + i.amount, 0),
  };
}

const pct = (v: number | null): string => (v === null ? '—' : `${v}٪`);

/** Side-by-side comparison of two groups over the same metrics. */
export function compareGroupsText(data: MisterData, a: Group, b: Group): string {
  const ma = groupMetrics(data, a);
  const mb = groupMetrics(data, b);
  const lines = [
    `مقارنة «${a.name}» × «${b.name}»:`,
    `👥 الطلاب: ${ma.students} × ${mb.students}`,
    `🗓️ نسبة الحضور: ${pct(ma.presentRate)} × ${pct(mb.presentRate)} (غياب ${ma.absences} × ${mb.absences})`,
    `📝 تسليم الواجبات: ${pct(ma.homeworkRate)} × ${pct(mb.homeworkRate)}`,
    `💰 التحصيل: ${ma.collected} ج من ${ma.expected} ج × ${mb.collected} ج من ${mb.expected} ج`,
  ];
  return lines.join('\n');
}
