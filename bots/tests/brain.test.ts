import { test } from 'node:test';
import assert from 'node:assert/strict';
import { IntentClassifier } from '../core/intent.ts';
import { stemArabicToken, richTokenSimilarity } from '../core/normalize.ts';
import { MisterBot, MISTER_INTENT_REGISTRY } from '../mister/bot.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { AudienceGuide } from '../mister/audience.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { StoreBot } from '../store/bot.ts';
import { DemoStoreData } from '../store/data.ts';
import { findButton } from '../core/interactive.ts';

// ---------------------------------------------------------------------------
// The classifier itself: morphology, typos, decision zones, compound
// ---------------------------------------------------------------------------

const classifier = new IntentClassifier(MISTER_INTENT_REGISTRY);

test('stemming: inflected forms compare equal to their roots', () => {
  assert.equal(stemArabicToken('المتاخرين'), 'متاخر');
  assert.equal(stemArabicToken('عددهم'), 'عدد');
  assert.equal(richTokenSimilarity('المتاخرين', 'متاخر'), 0.95);
  assert.equal(classifier.classify('المتأخرين في الدفع').kind, 'route');
});

test('typo tolerance: a doubled letter still routes', () => {
  const c = classifier.classify('مين متاخر في الدفعع؟');
  assert.equal(c.kind, 'route');
  if (c.kind === 'route') assert.equal(c.name, 'late_payers');
});

test('clarify zone: a bare «اتأخر» is genuinely two readings', () => {
  const c = classifier.classify('مين اتأخر؟');
  assert.equal(c.kind, 'clarify');
  if (c.kind === 'clarify') {
    const names = c.candidates.map((x) => x.name);
    assert.ok(names.includes('late_payers'));
    assert.ok(names.includes('late_today'));
  }
});

test('suppression: absence-with-frequency beats the plain schedule reading', () => {
  const c = classifier.classify('مين مجاش الحصص على طول؟');
  assert.equal(c.kind, 'route');
  if (c.kind === 'route') assert.equal(c.name, 'repeated_absence');
});

test('compound: two clause winners are both reported as parts', () => {
  const c = classifier.classify('مين غاب النهارده وكام طالب عندي؟');
  const names = c.parts.map((p) => p.name);
  assert.ok(names.includes('absent_today'));
  assert.ok(names.includes('count'));
});

test('store veto is exact: «حالة الطلب» is not vetoed by «اطلب»', () => {
  const bot = new StoreBot(new DemoStoreData());
  assert.equal(bot.reply('حالة الطلب ايه؟', {}).intent, 'order_status');
  assert.equal(bot.reply('كنسل الطلب بتاعي', {}).intent, 'cancel');
});

// ---------------------------------------------------------------------------
// New teacher capabilities
// ---------------------------------------------------------------------------

const bot = new MisterBot({ data: new DemoMisterData(), today: DEMO_TODAY });

test('repeated absence: intent + per-student reading when a student is named', () => {
  assert.equal(bot.reply('مين بيغيب كتير؟').intent, 'repeated_absence');
  const named = bot.reply('أحمد سمير بيغيب كتير؟');
  assert.equal(named.intent, 'repeated_absence');
  assert.match(named.text, /أحمد سمير: غاب 0 مرة/);
});

test('homework summary lists who has not submitted', () => {
  const r = bot.reply('مين مسلمش الواجب؟');
  assert.equal(r.intent, 'homework_summary');
  assert.match(r.text, /مريم خالد/);
});

test('collection summary totals the current month', () => {
  const r = bot.reply('حصلت كام الشهر ده؟');
  assert.equal(r.intent, 'collection_summary');
  assert.match(r.text, /1200/);
  assert.match(r.text, /1300/);
});

test('daily summary and alerts roll up today', () => {
  const d = bot.reply('ملخص اليوم');
  assert.equal(d.intent, 'daily_summary');
  assert.match(d.text, /تالتة ثانوي/);
  assert.match(d.text, /1000/);
  const a = bot.reply('عندي تنبيهات؟');
  assert.equal(a.intent, 'alerts');
  assert.match(a.text, /مريم خالد/);
});

test('late today names the late student', () => {
  const r = bot.reply('مين اتأخر عن حصة النهارده؟');
  assert.equal(r.intent, 'late_today');
  assert.match(r.text, /كريم ناصر/);
});

test('compound question answers both parts in one reply', () => {
  const r = bot.reply('مين غاب النهارده وكام طالب عندي؟');
  assert.equal(r.intent, 'compound:absent_today+count');
  assert.match(r.text, /مريم خالد/);
  assert.match(r.text, /إجمالي الطلاب: 7/);
});

// ---------------------------------------------------------------------------
// Guide: clarification buttons + conversation context
// ---------------------------------------------------------------------------

function mkGuide(writesEnabled = true) {
  const data = new WritableDemoMisterData();
  return { guide: new MisterGuide({ data, today: DEMO_TODAY, writes: data, writesEnabled }), data };
}

test('guide renders a clarification as ranked buttons and a tap answers it', () => {
  const { guide } = mkGuide();
  const s: GuideSession = {};
  const r = guide.handleText(s, 'مين اتأخر؟');
  assert.equal(r.intent, 'clarify');
  assert.ok(findButton(r, 'clar:late_payers'));
  assert.ok(findButton(r, 'clar:late_today'));
  const tap = guide.handleCallback(s, 'clar:late_today');
  assert.match(tap.text, /كريم ناصر/);
});

test('guide context: a fragment after today-absence resolves to late-to-class', () => {
  const { guide } = mkGuide();
  const s: GuideSession = {};
  guide.handleText(s, 'مين غاب النهارده؟');
  const r = guide.handleText(s, 'ومين اتأخر؟');
  assert.equal(r.intent, 'late_today');
  assert.match(r.text, /كريم ناصر/);
});

test('guide context: «وكام عددهم؟» after late payers counts the late payers', () => {
  const { guide } = mkGuide();
  const s: GuideSession = {};
  guide.handleText(s, 'مين متأخر في الدفع؟');
  const r = guide.handleText(s, 'وكام عددهم؟');
  assert.match(r.text, /عدد المتأخرين في الدفع: 3/);
});

test('guide menu carries the daily summary button', () => {
  const { guide } = mkGuide();
  const s: GuideSession = {};
  const menu = guide.handleText(s, 'سلام عليكم');
  assert.ok(findButton(menu, 'cap:daily'));
  const daily = guide.handleCallback(s, 'cap:daily');
  assert.match(daily.text, /ملخص اليوم/);
});

// ---------------------------------------------------------------------------
// Guided extra-session creation (buttons only, explicit confirmation)
// ---------------------------------------------------------------------------

test('add-session flow: pick group, day, time, confirm — then it shows in today schedule', () => {
  const { guide, data } = mkGuide();
  const s: GuideSession = {};
  const start = guide.handleText(s, 'ضيف حصة');
  assert.ok(findButton(start, 'pick:sess:g2'));
  const day = guide.handleCallback(s, 'pick:sess:g2');
  assert.ok(findButton(day, 'pick:sessdate:0'));
  const time = guide.handleCallback(s, 'pick:sessdate:0');
  assert.ok(findButton(time, 'pick:sesstime:1'));
  const confirm = guide.handleCallback(s, 'pick:sesstime:1');
  assert.match(confirm.text, /تأكيد الحصة الإضافية/);
  assert.equal(data.extraSessions().length, 0); // nothing written before the explicit confirm
  const done = guide.handleCallback(s, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  assert.equal(data.extraSessions().length, 1);
  const today = guide.handleText(s, 'جدول النهارده');
  assert.match(today.text, /تانية ثانوي/);
  assert.match(today.text, /إضافية/);
});

test('add-session flow: declining at confirmation writes nothing', () => {
  const { guide, data } = mkGuide();
  const s: GuideSession = {};
  guide.handleText(s, 'ضيف حصة');
  guide.handleCallback(s, 'pick:sess:g1');
  guide.handleCallback(s, 'pick:sessdate:1');
  guide.handleCallback(s, 'pick:sesstime:0');
  const r = guide.handleCallback(s, 'cfm:no');
  assert.equal(r.intent, 'flow_cancelled');
  assert.equal(data.extraSessions().length, 0);
});

test('add-session is refused on a read-only (unverified) guide', () => {
  const { guide } = mkGuide(false);
  const s: GuideSession = {};
  const r = guide.handleCallback(s, 'flow:add_session');
  assert.equal(r.intent, 'write_request');
});

// ---------------------------------------------------------------------------
// Audience: new capabilities + isolation of the new surface
// ---------------------------------------------------------------------------

const audience = new AudienceGuide({ data: new DemoMisterData(), today: DEMO_TODAY });

test('student: upcoming session and daily brief, by button and by text', () => {
  const up = audience.handleStudentCallback('s1', 'stu:upcoming');
  assert.equal(up.intent, 'upcoming');
  assert.match(up.text, /النهارده/);
  const daily = audience.handleStudentText('s1', 'ملخصي اليوم');
  assert.equal(daily.intent, 'daily');
  assert.match(daily.text, /ملخصك اليوم/);
});

test('student isolation (new surface): asking by text for another student grades returns ONLY his own', () => {
  const r = audience.handleStudentText('s1', 'درجات مريم خالد');
  assert.equal(r.intent, 'grades');
  assert.match(r.text, /38\/40/); // his own grade
  assert.doesNotMatch(r.text, /مريم|34\/40/); // never her name, never her grade
});

test('guardian: absence alerts span his own children only', () => {
  const alerts = audience.handleGuardianText({}, ['s2'], 'فيه تنبيهات غياب؟');
  assert.equal(alerts.intent, 'absence_alerts');
  assert.match(alerts.text, /مريم خالد/);
  const quiet = audience.handleGuardianText({}, ['s5', 's6'], 'فيه تنبيهات غياب؟');
  assert.equal(quiet.intent, 'absence_alerts');
  assert.match(quiet.text, /مفيش تنبيهات غياب/);
});

test('guardian: per-child text needs a selection; with one it answers for that child', () => {
  const pick = audience.handleGuardianText({}, ['s5', 's6'], 'حضور ابني ايه؟');
  assert.equal(pick.intent, 'pick_child');
  const one = audience.handleGuardianText({ childId: 's5' }, ['s5', 's6'], 'حضور ابني ايه؟');
  assert.equal(one.intent, 'attendance');
  assert.match(one.text, /عمر محمود/);
});

test('guardian isolation (new surface): a forged daily tap for a non-child is refused with no data', () => {
  const r = audience.handleGuardianCallback({}, ['s5'], 'grd:daily:s3');
  assert.equal(r.intent, 'forbidden');
  assert.doesNotMatch(r.text, /يوسف/);
  const ok = audience.handleGuardianCallback({}, ['s5'], 'grd:daily:s5');
  assert.equal(ok.intent, 'daily');
  assert.match(ok.text, /عمر محمود/);
});
