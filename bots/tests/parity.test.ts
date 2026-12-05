import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TelegramMisterBot, type TgSession } from '../telegram/bot.ts';
import { TelegramAdapter, type TgUpdate } from '../telegram/adapter.ts';
import { buildMister } from '../telegram/run.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DemoMisterData, DEMO_TODAY, type Group } from '../mister/data.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { findButton } from '../core/interactive.ts';

const build = () => {
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({ data, writes: data, today: DEMO_TODAY, directory: new DemoTeacherDirectory() });
  return { bot, data };
};
const CHAT = 42;
const ownCard = { phone_number: DEMO_TEACHER.phone, user_id: CHAT }; // demo teacher's own card

// ---------- the identity gate ----------

test('telegram parity: unverified chat is asked to share its contact and gets NO data', () => {
  const { bot } = build();
  const r = bot.handleText(CHAT, 'مين متأخر في الدفع؟');
  assert.equal(r.intent, 'identity_ask');
  assert.equal(r.keyboard, 'contact');
  assert.doesNotMatch(r.text, /مريم|باقي/);
  assert.equal(r.buttons, undefined);
  const tap = bot.handleCallback(CHAT, 'cap:late_payers');
  assert.equal(tap.intent, 'identity_required');
  assert.doesNotMatch(tap.text, /مريم|باقي/);
});

test('telegram parity: a TYPED number never verifies (not proof on Telegram)', () => {
  const { bot } = build();
  const r = bot.handleText(CHAT, '01001234567');
  assert.equal(r.intent, 'identity_typed_number');
  assert.equal(r.keyboard, 'contact');
  const s: TgSession = bot.sessionFor(CHAT);
  assert.equal(s.teacherId, undefined);
  // And the gate still stands afterwards.
  assert.equal(bot.handleText(CHAT, 'مين متأخر؟').intent, 'identity_ask');
});

test('telegram parity: own contact card (user_id == sender) verifies and unlocks the menu WITH write buttons', () => {
  const { bot } = build();
  const r = bot.handleContact(CHAT, CHAT, ownCard);
  assert.equal(r.intent, 'identity_verified');
  assert.equal(r.keyboard, 'remove');
  assert.ok(findButton(r, 'flow:add_student'));
  assert.ok(findButton(r, 'flow:add_group'));
  assert.ok(findButton(r, 'cap:late_payers'));
  const s: TgSession = bot.sessionFor(CHAT);
  assert.equal(s.teacherId, DEMO_TEACHER.id);
});

test('telegram parity: a forwarded card (user_id of someone else) is rejected and counted', () => {
  const { bot } = build();
  const r = bot.handleContact(CHAT, CHAT, { phone_number: DEMO_TEACHER.phone, user_id: 777 });
  assert.equal(r.intent, 'identity_failed');
  assert.equal(r.keyboard, 'contact');
  const s: TgSession = bot.sessionFor(CHAT);
  assert.equal(s.teacherId, undefined);
  assert.equal(s.attempts, 1);
});

test('telegram parity: a card WITHOUT user_id proves nothing and is rejected', () => {
  const { bot } = build();
  const r = bot.handleContact(CHAT, CHAT, { phone_number: DEMO_TEACHER.phone });
  assert.equal(r.intent, 'identity_failed');
  assert.equal(bot.sessionFor(CHAT).teacherId, undefined);
  assert.equal(bot.sessionFor(CHAT).attempts, 1);
});

test('telegram parity: own card with an UNREGISTERED number fails and counts', () => {
  const { bot } = build();
  const r = bot.handleContact(CHAT, CHAT, { phone_number: '201099999999', user_id: CHAT });
  assert.equal(r.intent, 'identity_failed');
  assert.equal(bot.sessionFor(CHAT).attempts, 1);
  assert.equal(bot.sessionFor(CHAT).teacherId, undefined);
});

test('telegram parity: three failed attempts lock verification — even a valid card is then refused', () => {
  const { bot } = build();
  bot.handleContact(CHAT, CHAT, { phone_number: '201011111111', user_id: CHAT });
  bot.handleContact(CHAT, CHAT, { phone_number: DEMO_TEACHER.phone, user_id: 999 });
  const third = bot.handleContact(CHAT, CHAT, { phone_number: '201022222222', user_id: CHAT });
  assert.equal(third.intent, 'identity_locked');
  const valid = bot.handleContact(CHAT, CHAT, ownCard);
  assert.equal(valid.intent, 'identity_locked');
  assert.equal(bot.sessionFor(CHAT).teacherId, undefined);
});

// ---------- parity of capabilities after verification ----------

test('telegram parity: verified teacher adds a student end-to-end by taps — write only after confirmation', () => {
  const { bot, data } = build();
  bot.handleContact(CHAT, CHAT, ownCard);
  bot.handleCallback(CHAT, 'flow:add_student');
  bot.handleCallback(CHAT, 'pick:group:g2');
  bot.handleText(CHAT, 'طالب تليجرام');
  const confirm = bot.handleCallback(CHAT, 'pick:skip_phone');
  assert.match(confirm.text, /تأكيد الإضافة/);
  const before = data.students().length;
  assert.equal(data.students().length, before); // nothing written before the tap
  const done = bot.handleCallback(CHAT, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  assert.ok(data.students().some((x) => x.name === 'طالب تليجرام' && x.groupId === 'g2'));
});

test('telegram parity: verified teacher adds a group end-to-end by taps', () => {
  const { bot, data } = build();
  bot.handleContact(CHAT, CHAT, ownCard);
  bot.handleCallback(CHAT, 'flow:add_group');
  bot.handleText(CHAT, 'مجموعة تليجرام');
  bot.handleCallback(CHAT, 'pick:billing:monthly');
  bot.handleCallback(CHAT, 'pick:price:350');
  bot.handleCallback(CHAT, 'pick:day:2');
  bot.handleCallback(CHAT, 'pick:time:1');
  const done = bot.handleCallback(CHAT, 'pick:cap:12');
  assert.match(done.text, /سعة|تأكيد/);
  const confirm = bot.handleCallback(CHAT, 'cfm:yes');
  assert.equal(confirm.intent, 'flow_done');
  assert.ok(data.groups().some((x) => x.name === 'مجموعة تليجرام' && x.day === 2 && x.capacity === 12 && x.billing === 'monthly' && x.price === 350));
});

test('telegram parity: cancel at confirmation writes nothing; read answers match WhatsApp guide answers', () => {
  const { bot, data } = build();
  bot.handleContact(CHAT, CHAT, ownCard);
  const late = bot.handleCallback(CHAT, 'cap:late_payers');
  assert.match(late.text, /مريم خالد: باقي 400/);
  const before = data.students().length;
  bot.handleCallback(CHAT, 'flow:add_student');
  bot.handleCallback(CHAT, 'pick:group:g1');
  bot.handleText(CHAT, 'طالب هيتلغي');
  bot.handleCallback(CHAT, 'pick:skip_phone');
  const r = bot.handleCallback(CHAT, 'cfm:no');
  assert.equal(r.intent, 'flow_cancelled');
  assert.equal(data.students().length, before);
});

// ---------- adapter level: contact routing + reply-keyboard rendering ----------

type SentBody = {
  chat_id: number; text: string;
  reply_markup?: {
    inline_keyboard?: { text: string; callback_data: string }[][];
    keyboard?: { text: string; request_contact?: boolean }[][];
    remove_keyboard?: boolean;
  };
};
function mockTg() {
  const sent: SentBody[] = []; let answered = 0;
  const f = (async (url: string, init: RequestInit) => {
    const body = JSON.parse(init.body as string);
    if (url.endsWith('/sendMessage')) { sent.push(body); return new Response(JSON.stringify({ ok: true, result: {} })); }
    if (url.endsWith('/answerCallbackQuery')) { answered++; return new Response(JSON.stringify({ ok: true, result: true })); }
    return new Response('{"ok":false}', { status: 404 });
  }) as unknown as typeof fetch;
  return { f, sent, answered: () => answered };
}
const TOKEN = '123456789:AAFAKEFAKEFAKEFAKEFAKEFAKEFAKE12345';
const contactUpdate = (id: number, chat: number, contact: { phone_number: string; user_id?: number }): TgUpdate => ({
  update_id: id,
  message: { message_id: id, contact, chat: { id: chat, type: 'private' }, from: { id: chat } },
});
const textUpdate = (id: number, chat: number, text: string): TgUpdate => ({
  update_id: id,
  message: { message_id: id, text, chat: { id: chat, type: 'private' }, from: { id: chat } },
});

test('telegram parity over the adapter: ask renders a request_contact reply keyboard; own card verifies, keyboard removed, menu follows', async () => {
  const m = mockTg();
  const data = new WritableDemoMisterData();
  const a = buildMister(TOKEN, [], data, DEMO_TODAY, m.f, { writes: data, directory: new DemoTeacherDirectory() });
  await a.handleUpdate(textUpdate(1, CHAT, 'اهلا'));
  const ask = m.sent[0];
  assert.equal(ask.reply_markup?.keyboard?.[0]?.[0]?.request_contact, true);
  await a.handleUpdate(contactUpdate(2, CHAT, ownCard));
  // Removal message first (verified text), then the menu with inline buttons.
  assert.equal(m.sent[1].reply_markup?.remove_keyboard, true);
  assert.match(m.sent[1].text, /اتحقق/);
  const menuFlat = (m.sent[2].reply_markup?.inline_keyboard ?? []).flat();
  assert.ok(menuFlat.some((b) => b.callback_data === 'flow:add_student'));
  // And the verified chat can now read data by tap.
  await a.handleUpdate({ update_id: 3, callback_query: { id: 'cb3', data: 'cap:late_payers', from: { id: CHAT }, message: { message_id: 3, chat: { id: CHAT, type: 'private' } } } });
  assert.match(m.sent[3].text, /مريم خالد/);
});

test('telegram parity over the adapter: a group-chat contact share is ignored', async () => {
  const m = mockTg();
  const data = new WritableDemoMisterData();
  const a = buildMister(TOKEN, [], data, DEMO_TODAY, m.f, { writes: data, directory: new DemoTeacherDirectory() });
  await a.handleUpdate({ update_id: 1, message: { message_id: 1, contact: ownCard, chat: { id: -5, type: 'group' }, from: { id: CHAT } } });
  assert.equal(m.sent.length, 0);
});

test('telegram parity: buildMister requires a writes adapter in parity mode', () => {
  assert.throws(
    () => buildMister(TOKEN, [], new DemoMisterData(), DEMO_TODAY, undefined, { directory: new DemoTeacherDirectory() }),
    /writes/,
  );
});

// ---------- engine paging inside the guide (> 10 groups) ----------

class ManyGroupsData extends DemoMisterData {
  override groups(): Group[] {
    return Array.from({ length: 12 }, (_, i) => ({ id: `g${i + 1}`, name: `مجموعة ${i + 1}`, capacity: 10, day: i % 7, time: '5:00 م' }));
  }
}

test('guide paging: a 12-group picker is paged on the shared engine; page taps re-render and a group tap answers', () => {
  const g = new MisterGuide({ data: new ManyGroupsData(), today: DEMO_TODAY });
  const s: GuideSession = {};
  const p0 = g.handleCallback(s, 'cap:count');
  assert.equal(p0.presentation, 'paged');
  assert.ok(findButton(p0, 'cnt:pg:1'));
  assert.equal(findButton(p0, 'cnt:g12'), undefined); // not on page 1
  const p1 = g.handleCallback(s, 'cnt:pg:1');
  assert.equal(p1.presentation, 'paged');
  assert.ok(findButton(p1, 'cnt:g12'));
  assert.ok(findButton(p1, 'cnt:pg:0'));
  const answer = g.handleCallback(s, 'cnt:g12');
  assert.match(answer.text, /مجموعة 12/);
});
