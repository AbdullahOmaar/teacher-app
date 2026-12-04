import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DemoMisterData, DEMO_TODAY, type MisterData, type Attendance } from '../mister/data.ts';
import {
  ProactiveNotifier, SendLog, WA_SERVICE_WINDOW_MS,
  type NotifyRecipient, type OutboundMessage,
} from '../mister/notify.ts';

/**
 * Demo data has no student at 2+ absences, so the repeated-absence tests
 * run on a dataset that extends the demo attendance with extra rows —
 * exactly the honesty note from round 1 (the builders never invent rows).
 */
class RichData extends DemoMisterData {
  override attendance(): Attendance[] {
    return [
      ...super.attendance(),
      { studentId: 's2', date: '2026-11-19', status: 'absent' }, // s2 → 2 absences
      { studentId: 's5', date: '2026-11-22', status: 'absent' },
      { studentId: 's5', date: '2026-11-15', status: 'absent' }, // s5 → 2 absences
    ];
  }
}
const rich: MisterData = new RichData();
const NOW = Date.parse('2026-12-03T18:00:00Z');

const collector = () => {
  const sent: OutboundMessage[] = [];
  return { sent, sender: { send: (m: OutboundMessage) => { sent.push(m); } } };
};

const teacherTg: NotifyRecipient = { id: 't-tg', channel: 'telegram', name: 'المدرس', role: 'teacher' };
const teacherWaFresh: NotifyRecipient = { id: 't-wa', channel: 'whatsapp', name: 'المدرس', role: 'teacher', lastInboundAt: NOW - 60_000 };
const teacherWaStale: NotifyRecipient = { id: 't-wa2', channel: 'whatsapp', name: 'المدرس', role: 'teacher', lastInboundAt: NOW - WA_SERVICE_WINDOW_MS - 1 };
const guardianS2: NotifyRecipient = { id: 'g-s2', channel: 'telegram', name: 'ولي أمر مريم', role: 'guardian', childrenIds: ['s2'] };
const guardianS5S6: NotifyRecipient = { id: 'g-s5', channel: 'telegram', name: 'الحاج محمود', role: 'guardian', childrenIds: ['s5', 's6'] };

test('telegram teacher: all three digests, free-form, honest content', async () => {
  const { sent, sender } = collector();
  const n = new ProactiveNotifier({ data: rich, recipients: [teacherTg], sender, now: () => NOW });
  const r = await n.run(DEMO_TODAY);
  assert.equal(r.sent.length, 3);
  assert.deepEqual(sent.map((m) => m.kind).sort(), ['daily_close', 'late_dues', 'repeated_absence']);
  for (const m of sent) assert.equal(m.template, undefined); // Telegram is always free-form
  const rep = sent.find((m) => m.kind === 'repeated_absence')!;
  assert.match(rep.text, /مريم خالد: غاب 2 مرات/);
  assert.match(rep.text, /عمر محمود: غاب 2 مرات/);
  const dues = sent.find((m) => m.kind === 'late_dues')!;
  assert.match(dues.text, /3 فاتورة بإجمالي 1000 ج/);
  const close = sent.find((m) => m.kind === 'daily_close')!;
  assert.match(close.text, /ملخص نهاية يوم الخميس/);
  assert.match(close.text, /غياب النهارده: مريم خالد/);
});

test('whatsapp window: inside 24h free-form, outside (or unknown) goes out as a template', async () => {
  const { sender } = collector();
  const n = new ProactiveNotifier({ data: rich, recipients: [teacherWaFresh, teacherWaStale], sender, now: () => NOW });
  const msgs = n.build(DEMO_TODAY);
  const fresh = msgs.filter((m) => m.recipientId === 't-wa');
  assert.ok(fresh.length > 0 && fresh.every((m) => m.template === undefined));
  const stale = msgs.filter((m) => m.recipientId === 't-wa2');
  assert.ok(stale.length > 0 && stale.every((m) => m.template !== undefined));
  assert.equal(stale.find((m) => m.kind === 'late_dues')?.template?.name, 'mister_late_dues');
  const unknown = new ProactiveNotifier({
    data: rich, sender,
    recipients: [{ id: 't-wa3', channel: 'whatsapp', name: 'المدرس', role: 'teacher' }],
    now: () => NOW,
  });
  assert.ok(unknown.build(DEMO_TODAY).every((m) => m.template !== undefined)); // no inbound known → template, never free-form
});

test('dedupe: a second run the same day sends nothing; the next day sends again', async () => {
  const { sender } = collector();
  const log = new SendLog();
  const n = new ProactiveNotifier({ data: rich, recipients: [teacherTg], sender, log, now: () => NOW });
  const first = await n.run(DEMO_TODAY);
  assert.equal(first.sent.length, 3);
  const second = await n.run(DEMO_TODAY);
  assert.equal(second.sent.length, 0);
  assert.equal(second.skipped.length, 3);
  assert.ok(second.skipped.every((s) => s.reason === 'duplicate'));
  const nextDay = await n.run('2026-12-04');
  assert.equal(nextDay.sent.length, 3); // new date → new dedupe keys (late_dues/daily_close/repeated all rebuild)
});

test('send log snapshot/restore keeps dedupe across a restart', async () => {
  const { sender } = collector();
  const log = new SendLog();
  const n1 = new ProactiveNotifier({ data: rich, recipients: [teacherTg], sender, log, now: () => NOW });
  await n1.run(DEMO_TODAY);
  const restored = new SendLog();
  restored.restore(log.snapshot());
  const n2 = new ProactiveNotifier({ data: rich, recipients: [teacherTg], sender, log: restored, now: () => NOW });
  const r = await n2.run(DEMO_TODAY);
  assert.equal(r.sent.length, 0);
  assert.throws(() => restored.restore('{broken'), /not valid JSON/);
});

test('guardian isolation: a guardian is only ever told about his own children', async () => {
  const { sender } = collector();
  const n = new ProactiveNotifier({ data: rich, recipients: [guardianS2, guardianS5S6], sender, now: () => NOW });
  const r = await n.run(DEMO_TODAY);
  const forS2 = r.sent.filter((m) => m.recipientId === 'g-s2');
  assert.equal(forS2.length, 1); // s2 absent today AND repeated
  assert.match(forS2[0].text, /مريم خالد: 🚫 غاب النهارده/);
  assert.match(forS2[0].text, /الغياب بقى متكرر: 2 مرات/);
  const forS5 = r.sent.filter((m) => m.recipientId === 'g-s5');
  assert.equal(forS5.length, 1); // s5 repeated only (not absent today); s6 has nothing
  assert.match(forS5[0].text, /عمر محمود/);
  assert.doesNotMatch(forS5[0].text, /غاب النهارده/);
  // No guardian message ever names another guardian's child.
  assert.ok(r.sent.every((m) => m.kind === 'child_absence'));
  assert.doesNotMatch(forS2.map((m) => m.text).join(' '), /عمر محمود/);
  assert.doesNotMatch(forS5.map((m) => m.text).join(' '), /مريم خالد/);
});

test('a guardian whose children have nothing gets nothing — no empty digests', async () => {
  const { sender } = collector();
  const calm: NotifyRecipient = { id: 'g-calm', channel: 'telegram', name: 'ولي أمر', role: 'guardian', childrenIds: ['s1'] };
  const n = new ProactiveNotifier({ data: new DemoMisterData(), recipients: [calm], sender, now: () => NOW });
  const r = await n.run(DEMO_TODAY);
  assert.equal(r.sent.length, 0);
});

test('a failed send is reported, NOT logged, and retried on the next run', async () => {
  let fail = true;
  const sent: OutboundMessage[] = [];
  const sender = {
    send: (m: OutboundMessage) => {
      if (fail) throw new Error('network down');
      sent.push(m);
    },
  };
  const log = new SendLog();
  const n = new ProactiveNotifier({ data: rich, recipients: [teacherTg], sender, log, now: () => NOW });
  const r1 = await n.run(DEMO_TODAY);
  assert.equal(r1.sent.length, 0);
  assert.equal(r1.skipped.length, 3);
  assert.ok(r1.skipped.every((s) => s.reason === 'send_failed' && s.error === 'network down'));
  assert.equal(log.size, 0);
  fail = false;
  const r2 = await n.run(DEMO_TODAY);
  assert.equal(r2.sent.length, 3);
  assert.equal(sent.length, 3);
});

test('student recipients never get proactive digests', async () => {
  const { sender } = collector();
  const student: NotifyRecipient = { id: 'st-1', channel: 'telegram', name: 'طالب', role: 'student' };
  const n = new ProactiveNotifier({ data: rich, recipients: [student], sender, now: () => NOW });
  const r = await n.run(DEMO_TODAY);
  assert.equal(r.sent.length, 0);
});
