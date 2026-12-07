import { test } from 'node:test';
import assert from 'node:assert/strict';
import { richTokenSimilarity } from '../core/normalize.ts';
import { MisterBot } from '../mister/bot.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { findButton } from '../core/interactive.ts';

// ---------------------------------------------------------------------------
// Round 3: root skeleton + n-grams, entity-aware scoring, negation /
// exception scope, relative dates, correction learning, channel compression
// ---------------------------------------------------------------------------

const bot = new MisterBot({ data: new DemoMisterData(), today: DEMO_TODAY });

test('skeleton: alef-unstable spellings of متأخر compare near-equal', () => {
  assert.ok(richTokenSimilarity('متخر', 'متاخر') >= 0.93);
  assert.ok(richTokenSimilarity('ماتخر', 'متاخر') >= 0.93);
  assert.ok(richTokenSimilarity('متااخر', 'متاخر') >= 0.93);
});

test('skeleton does not collapse distinct words of one root family', () => {
  // الطلب (the order) must not become اطلب (order!): raw skeletons differ.
  assert.ok(richTokenSimilarity('الطلب', 'اطلب') < 0.9);
  // شاحن (charger) must not become شحنة (shipment).
  assert.ok(richTokenSimilarity('الشاحن', 'شحنه') < 0.9);
});

test('stem anagram: transposed derived forms still match', () => {
  assert.equal(bot.reply('مين الميدونين؟').intent, 'late_payers');
  assert.equal(bot.reply('وريني جدول الحصص').intent, 'schedule');
});

test('merged and split tokens recover the cue word', () => {
  assert.equal(bot.reply('مينمتأخر في الدفع؟').intent, 'late_payers');
  assert.equal(bot.reply('مين مت أخر في الدفع؟').intent, 'late_payers');
});

test('entity demotion: a list question with no named student routes, not clarify', () => {
  assert.equal(bot.reply('مين متأخر في الدفع؟').intent, 'late_payers');
});

test('present_today: presence questions and negation contrast', () => {
  assert.equal(bot.reply('مين حضر النهارده؟').intent, 'present_today');
  assert.equal(bot.reply('مش الغايبين — الحاضرين').intent, 'present_today');
  assert.equal(bot.reply('مين مش غايب النهارده؟').intent, 'present_today');
  const r = bot.reply('مين حضر النهارده؟');
  assert.ok(r.text.includes('أحمد سمير'));
  assert.ok(!r.text.includes('مريم خالد'));
});

test('exception scope: «إلا» removes exactly the named student', () => {
  const r = bot.reply('مين متأخر في الدفع إلا مريم خالد؟');
  assert.equal(r.intent, 'late_payers');
  assert.ok(!r.text.includes('مريم خالد'));
  assert.ok(r.text.includes('600'));
});

test('correction strip: «لا قصدي…» keeps only the corrected question', () => {
  assert.equal(bot.reply('لا قصدي مين غاب النهارده').intent, 'absent_today');
});

test('relative dates resolve to day ranges', () => {
  const sat = bot.reply('مين غاب يوم السبت؟');
  assert.equal(sat.intent, 'absent_today');
  assert.ok(sat.text.includes('سلمى حسن'));
  const y = bot.reply('مين غاب امبارح؟');
  assert.equal(y.intent, 'absent_today');
  assert.ok(y.text.includes('مفيش غياب مسجل امبارح'));
  const sched = bot.reply('حصص يوم السبت');
  assert.equal(sched.intent, 'schedule_today');
  assert.ok(sched.text.includes('تانية ثانوي'));
});

test('learning: clarify → pick → the same ask routes directly', () => {
  const guide = new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY });
  const session: GuideSession = {};
  assert.equal(guide.handleText(session, 'مين اتأخر؟').intent, 'clarify');
  assert.equal(guide.handleCallback(session, 'clar:late_today').intent, 'late_today');
  assert.equal(guide.handleText(session, 'مين اتأخر؟').intent, 'late_today');
});

test('learning: identity pick signals resolve a repeated ambiguity silently', () => {
  const guide = new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY });
  const session: GuideSession = { picks: { late_payers: 3 } };
  assert.equal(guide.handleText(session, 'مين اتأخر؟').intent, 'late_payers');
});

test('channel compression: WhatsApp compresses, التفاصيل كاملة restores', () => {
  const plain = new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY });
  const full = plain.handleText({}, 'ملخص اليوم').text;

  const wa = new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY, channel: 'whatsapp' });
  const session: GuideSession = {};
  const r = wa.handleText(session, 'ملخص اليوم');
  assert.equal(r.intent, 'daily_summary');
  assert.ok(r.text.includes('ولسه في'));
  assert.ok(findButton(r, 'more:full'));
  const detail = wa.handleCallback(session, 'more:full');
  assert.equal(detail.intent, 'detail');
  assert.equal(detail.text, full);
});

test('channel compression: Telegram shows the full text by default', () => {
  const tg = new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY, channel: 'telegram' });
  const session: GuideSession = {};
  const r = tg.handleText(session, 'ملخص اليوم');
  assert.equal(r.intent, 'daily_summary');
  assert.ok(!r.text.includes('ولسه في'));
  assert.equal(findButton(r, 'more:full'), undefined);
});
