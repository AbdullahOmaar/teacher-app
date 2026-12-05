import { test } from 'node:test';
import assert from 'node:assert/strict';
import { WhatsAppMisterBot, type WaSession } from '../whatsapp/bot.ts';
import { WhatsAppAdapter, parseWebhook } from '../whatsapp/adapter.ts';
import { normalizePhone, DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DEMO_TODAY } from '../mister/data.ts';
import { findButton, type BotReply } from '../core/interactive.ts';

const build = () => {
  const data = new WritableDemoMisterData();
  const bot = new WhatsAppMisterBot({ data, writes: data, today: DEMO_TODAY, directory: new DemoTeacherDirectory() });
  return { bot, data };
};
const TEACHER_WA = DEMO_TEACHER.phone; // 201001234567 — the demo teacher's own number
const STRANGER = '201099999999';

test('phone normalization: Egyptian formats and Arabic digits', () => {
  assert.equal(normalizePhone('01001234567'), '201001234567');
  assert.equal(normalizePhone('+20 100 123 4567'), '201001234567');
  assert.equal(normalizePhone('00201001234567'), '201001234567');
  assert.equal(normalizePhone('٠١٠٠١٢٣٤٥٦٧'), '201001234567');
  assert.equal(normalizePhone('201001234567'), '201001234567');
  assert.equal(normalizePhone('12345'), undefined);
  assert.equal(normalizePhone('رقم غلط'), undefined);
});

test('webhook parsing: text, button tap, list pick; statuses ignored', () => {
  const payload = {
    entry: [{ changes: [{ value: { messages: [
      { from: '201001234567', id: 'm1', type: 'text', text: { body: 'مين متأخر؟' } },
      { from: '201001234567', id: 'm2', type: 'interactive', interactive: { type: 'button_reply', button_reply: { id: 'cap:late_payers', title: 'المتأخرين' } } },
      { from: '201001234567', id: 'm3', type: 'interactive', interactive: { type: 'list_reply', list_reply: { id: 'cnt:g1', title: 'مجموعة' } } },
      { from: '201001234567', id: 'm4', type: 'image' },
    ], statuses: [{ id: 'm0', status: 'read' }] } }] }],
  };
  const msgs = parseWebhook(payload);
  assert.equal(msgs.length, 3);
  assert.equal(msgs[0].text, 'مين متأخر؟');
  assert.equal(msgs[1].callbackData, 'cap:late_payers');
  assert.equal(msgs[2].callbackData, 'cnt:g1');
  assert.deepEqual(parseWebhook({}), []);
  assert.deepEqual(parseWebhook(null), []);
});

test('sender number matching the directory verifies silently and opens the menu with write buttons', async () => {
  const { bot } = build();
  const r = await bot.handle({ from: TEACHER_WA, text: 'سلام عليكم' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'flow:add_student'));
  assert.ok(findButton(r, 'cap:late_payers'));
});

test('unknown sender is asked for the number and gets NO data before verifying', async () => {
  const { bot } = build();
  const ask = await bot.handle({ from: STRANGER, text: 'مين متأخر في الدفع؟' });
  assert.equal(ask.intent, 'identity_ask');
  assert.doesNotMatch(ask.text, /مريم|باقي|طالب/);
  assert.equal(ask.buttons, undefined);
  const tap = await bot.handle({ from: STRANGER, callbackData: 'cap:late_payers' });
  assert.equal(tap.intent, 'identity_required');
  assert.doesNotMatch(tap.text, /مريم|باقي/);
});

test('wrong dictated number: refused, no data, nothing written, attempts counted', async () => {
  const { bot, data } = build();
  await bot.handle({ from: STRANGER, text: 'اهلا' });
  const wrong = await bot.handle({ from: STRANGER, text: '01009999999' });
  assert.equal(wrong.intent, 'identity_failed');
  assert.doesNotMatch(wrong.text, /مريم|أحمد سمير|باقي/);
  const s: WaSession = bot.sessionFor(STRANGER);
  assert.equal(s.attempts, 1);
  assert.equal(s.teacherId, undefined);
  assert.equal(data.students().length, 7);
});

test('three wrong numbers lock verification; even the right number is then refused in this session', async () => {
  const { bot } = build();
  await bot.handle({ from: STRANGER, text: 'اهلا' });
  await bot.handle({ from: STRANGER, text: '01001111111' });
  await bot.handle({ from: STRANGER, text: '01002222222' });
  const third = await bot.handle({ from: STRANGER, text: '01003333333' });
  assert.equal(third.intent, 'identity_locked');
  const right = await bot.handle({ from: STRANGER, text: '01001234567' });
  assert.equal(right.intent, 'identity_locked');
});

test('correct dictated number (any format) verifies and unlocks the guide', async () => {
  const { bot } = build();
  await bot.handle({ from: STRANGER, text: 'اهلا' });
  const r = await bot.handle({ from: STRANGER, text: '٠١٠٠ ١٢٣٤ ٥٦٧' });
  assert.equal(r.intent, 'identity_verified');
  const late = await bot.handle({ from: STRANGER, callbackData: 'cap:late_payers' });
  assert.match(late.text, /مريم خالد: باقي 400/);
});

test('verified teacher adds a student end-to-end over WhatsApp taps', async () => {
  const { bot, data } = build();
  await bot.handle({ from: TEACHER_WA, text: 'ابدأ' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'flow:add_student' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:group:g3' });
  await bot.handle({ from: TEACHER_WA, text: 'طالب واتساب' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:skip_phone' });
  const before = data.students().length;
  const done: BotReply = await bot.handle({ from: TEACHER_WA, callbackData: 'cfm:yes' });
  assert.equal(done.intent, 'flow_done');
  assert.equal(data.students().length, before + 1);
  assert.ok(data.students().some((x) => x.name === 'طالب واتساب' && x.groupId === 'g3'));
});

test('verified teacher adds a group end-to-end over WhatsApp taps', async () => {
  const { bot, data } = build();
  await bot.handle({ from: TEACHER_WA, text: 'ابدأ' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'flow:add_group' });
  await bot.handle({ from: TEACHER_WA, text: 'مجموعة واتساب' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:billing:per_session' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:price:60' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:day:1' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:time:3' });
  await bot.handle({ from: TEACHER_WA, callbackData: 'pick:cap:15' });
  const done: BotReply = await bot.handle({ from: TEACHER_WA, callbackData: 'cfm:yes' });
  assert.equal(done.intent, 'flow_done');
  assert.ok(data.groups().some((x) => x.name === 'مجموعة واتساب' && x.day === 1 && x.capacity === 15 && x.billing === 'per_session' && x.price === 60));
});

test('adapter renders replies: text / button message (<=3) / list message (>3), token redacted from errors', async () => {
  const sent: Record<string, unknown>[] = [];
  const adapter = new WhatsAppAdapter({
    phoneNumberId: '123456', accessToken: 'SECRET-TOKEN',
    fetchImpl: (async (url: string, init: RequestInit) => {
      sent.push(JSON.parse(init.body as string));
      assert.match(String(url), /123456\/messages/);
      assert.equal((init.headers as Record<string, string>).authorization, 'Bearer SECRET-TOKEN');
      return new Response('{}', { status: 200 });
    }) as unknown as typeof fetch,
  });
  await adapter.sendReply('201001234567', { intent: 'x', text: 'نص بس' });
  assert.equal((sent[0] as { type: string }).type, 'text');
  await adapter.sendReply('201001234567', { intent: 'x', text: 'اختار', buttons: [[{ label: 'أيوه', data: 'cfm:yes' }, { label: 'لا', data: 'cfm:no' }]] });
  const btnMsg = sent[1] as { interactive: { type: string; action: { buttons: { reply: { id: string } }[] } } };
  assert.equal(btnMsg.interactive.type, 'button');
  assert.equal(btnMsg.interactive.action.buttons[0].reply.id, 'cfm:yes');
  const many = Array.from({ length: 5 }, (_, i) => [{ label: `اختيار ${i}`, data: `pick:${i}` }]);
  await adapter.sendReply('201001234567', { intent: 'x', text: 'اختار', buttons: many });
  const listMsg = sent[2] as { interactive: { type: string; action: { sections: { rows: { id: string }[] }[] } } };
  assert.equal(listMsg.interactive.type, 'list');
  assert.equal(listMsg.interactive.action.sections[0].rows.length, 5);

  const failing = new WhatsAppAdapter({
    phoneNumberId: '1', accessToken: 'SECRET-TOKEN',
    fetchImpl: (async () => new Response('bad SECRET-TOKEN', { status: 401 })) as unknown as typeof fetch,
  });
  await assert.rejects(failing.send({ to: '2', type: 'text' }), (e: Error) => !e.message.includes('SECRET-TOKEN'));
});
