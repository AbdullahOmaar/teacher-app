import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MisterBot } from '../mister/bot.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import {
  collectionTotals, collectionText, homeworkRangeText, compareGroupsText, weekWindow,
} from '../mister/reports.ts';
import { findButton, type BotReply } from '../core/interactive.ts';

const data = new DemoMisterData();
const bot = new MisterBot({ data, today: DEMO_TODAY });
const guide = () => new MisterGuide({ data: new DemoMisterData(), today: DEMO_TODAY });
const tap = (g: MisterGuide, s: GuideSession, d: string): BotReply => g.handleCallback(s, d);

// ---------- ranges (shared computations) ----------

test('week window is Sunday..Saturday containing today', () => {
  // DEMO_TODAY = 2026-12-03 (Thursday)
  assert.deepEqual(weekWindow(DEMO_TODAY), { start: '2026-11-29', end: '2026-12-05' });
});

test('collection totals per range read the same invoices honestly', () => {
  const week = collectionTotals(data, DEMO_TODAY, 'week'); // dues on 2026-12-01
  assert.equal(week.invoices, 5);
  assert.equal(week.collected, 900);
  assert.equal(week.expected, 1900);
  assert.equal(week.remaining, 1000);
  const month = collectionTotals(data, DEMO_TODAY, 'month');
  assert.equal(month.invoices, 7);
  assert.equal(month.collected, 1200);
  assert.equal(month.expected, 2500);
  const lastMonth = collectionTotals(data, DEMO_TODAY, 'last_month');
  assert.equal(lastMonth.invoices, 0);
  assert.match(collectionText(data, DEMO_TODAY, 'last_month'), /مفيش فواتير/);
  assert.match(collectionText(data, DEMO_TODAY, 'week'), /الأسبوع ده: حصّلت 900 ج/);
});

test('homework weekly ranges split by due date', () => {
  const nameOf = (sid: string) => data.students().find((s) => s.id === sid)?.name ?? '؟';
  const week = homeworkRangeText(data, DEMO_TODAY, 'week', nameOf);
  assert.match(week, /مراجعة قوانين نيوتن/); // due 2026-11-29
  assert.match(week, /حل مسائل الحركة/); // due 2026-12-05
  assert.doesNotMatch(week, /حل مسائل القوى المتوازنة/); // due 2026-12-06 → next week
  const next = homeworkRangeText(data, DEMO_TODAY, 'next_week', nameOf);
  assert.match(next, /حل مسائل القوى المتوازنة/);
  assert.match(next, /واجب المتجهات/);
});

// ---------- text brain: comparison + ranged readings ----------

test('compare intent: two named groups produce a side-by-side comparison', () => {
  const r = bot.reply('قارن بين تالتة ثانوي وتانية ثانوي');
  assert.equal(r.intent, 'compare_groups');
  assert.match(r.text, /تالتة ثانوي - فيزياء/);
  assert.match(r.text, /تانية ثانوي - فيزياء/);
  assert.match(r.text, /الطلاب: 3 × 2/);
  assert.match(r.text, /نسبة الحضور: 67٪ × 50٪/);
  assert.match(r.text, /التحصيل: 400 ج من 1200 ج × 500 ج من 700 ج/);
});

test('compare intent: one named group asks for the second — never guesses it', () => {
  const r = bot.reply('قارن تالتة ثانوي');
  assert.equal(r.intent, 'compare_groups');
  assert.match(r.text, /هقارن «تالتة ثانوي - فيزياء» بإيه؟/);
});

test('compareGroupsText metrics match the dataset', () => {
  const [g1, g2] = [data.groups()[0], data.groups()[1]];
  const text = compareGroupsText(data, g1, g2);
  assert.match(text, /تسليم الواجبات: 67٪ × 50٪/);
});

test('collection text questions honor the named range', () => {
  const week = bot.reply('حصلت كام الأسبوع ده؟');
  assert.equal(week.intent, 'collection_summary');
  assert.match(week.text, /الأسبوع ده: حصّلت 900 ج من أصل 1900 ج/);
  const lastMonth = bot.reply('تحصيل الشهر اللي فات كام؟');
  assert.equal(lastMonth.intent, 'collection_summary');
  assert.match(lastMonth.text, /مفيش فواتير مستحقة/);
  const month = bot.reply('حصلت كام الشهر ده؟');
  assert.match(month.text, /تحصيل شهر 12/); // unchanged legacy phrasing for the plain month ask
});

test('homework text questions honor the named week', () => {
  const week = bot.reply('واجبات الأسبوع ده');
  assert.equal(week.intent, 'homework_summary');
  assert.match(week.text, /واجبات الأسبوع ده:/);
  assert.doesNotMatch(week.text, /حل مسائل القوى المتوازنة/);
  const next = bot.reply('واجبات الأسبوع الجاي ايه؟');
  assert.match(next.text, /واجبات الأسبوع الجاي:/);
  assert.match(next.text, /حل مسائل القوى المتوازنة/);
});

// ---------- guide: reports menu + button flows ----------

test('menu carries the reports entry; submenu offers all three reports', () => {
  const g = guide(); const s: GuideSession = {};
  assert.ok(findButton(g.menu(), 'cap:reports'));
  const sub = tap(g, s, 'cap:reports');
  assert.equal(sub.intent, 'reports_menu');
  assert.ok(findButton(sub, 'rep:start_compare'));
  assert.ok(findButton(sub, 'rep:start_collection'));
  assert.ok(findButton(sub, 'rep:start_homework'));
});

test('collection report by buttons: pick a range, get its totals', () => {
  const g = guide(); const s: GuideSession = {};
  tap(g, s, 'cap:reports');
  const step = tap(g, s, 'rep:start_collection');
  assert.ok(findButton(step, 'rep:col:week'));
  assert.ok(findButton(step, 'rep:col:last_month'));
  const r = tap(g, s, 'rep:col:week');
  assert.match(r.text, /الأسبوع ده: حصّلت 900 ج/);
  const none = tap(g, s, 'rep:col:last_month');
  assert.match(none.text, /مفيش فواتير/);
});

test('homework report by buttons: weekly range', () => {
  const g = guide(); const s: GuideSession = {};
  tap(g, s, 'cap:reports');
  tap(g, s, 'rep:start_homework');
  const r = tap(g, s, 'rep:hw:next_week');
  assert.match(r.text, /واجبات الأسبوع الجاي:/);
  assert.match(r.text, /حل مسائل القوى المتوازنة/);
});

test('compare flow by buttons: pick A, pick B, comparison lands; same group twice is refused', () => {
  const g = guide(); const s: GuideSession = {};
  tap(g, s, 'cap:reports');
  const a = tap(g, s, 'rep:start_compare');
  assert.ok(findButton(a, 'rep:cmpa:g1'));
  const b = tap(g, s, 'rep:cmpa:g1');
  assert.ok(findButton(b, 'rep:cmpb:g2'));
  assert.ok(findButton(b, 'nav:back')); // second pick can go back to the first
  const same = tap(g, s, 'rep:cmpb:g1');
  assert.equal(same.intent, 'flow_reprompt');
  const r = tap(g, s, 'rep:cmpb:g2');
  assert.equal(r.intent, 'compare_groups');
  assert.match(r.text, /الطلاب: 3 × 2/);
  assert.equal(s.flow, undefined);
});

test('compare flow: back from the second pick returns to the first pick', () => {
  const g = guide(); const s: GuideSession = {};
  tap(g, s, 'rep:start_compare');
  tap(g, s, 'rep:cmpa:g2');
  assert.equal(s.flow?.kind, 'report_compare_b');
  const back = tap(g, s, 'nav:back');
  assert.equal(s.flow?.kind, 'report_compare_a');
  assert.ok(findButton(back, 'rep:cmpa:g1'));
});
