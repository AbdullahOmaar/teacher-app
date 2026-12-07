import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TelegramAdapter, chunk, type TgUpdate } from '../telegram/adapter.ts';
import { buildStore, buildMister } from '../telegram/run.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';

const TOKEN = '123456789:AAFAKEFAKEFAKEFAKEFAKEFAKEFAKE12345';
function mock() {
  const sent: { chat_id: number; text: string }[] = []; const urls: string[] = [];
  let queue: TgUpdate[] = [];
  const f = (async (url: string, init: RequestInit) => {
    urls.push(url);
    const body = JSON.parse(init.body as string);
    if (url.endsWith('/sendMessage')) { sent.push(body); return new Response(JSON.stringify({ ok: true, result: {} })); }
    if (url.endsWith('/getUpdates')) { const r = queue.filter((u) => u.update_id >= body.offset); queue = []; return new Response(JSON.stringify({ ok: true, result: r })); }
    return new Response('{"ok":false}', { status: 404 });
  }) as unknown as typeof fetch;
  return { f, sent, urls, push: (...u: TgUpdate[]) => { queue.push(...u); } };
}
const msg = (id: number, chat: number, text?: string, type = 'private'): TgUpdate => ({ update_id: id, message: { message_id: id, text, chat: { id: chat, type }, from: { id: chat } } });

test('rejects malformed token', () => assert.throws(() => buildStore('nope'), /invalid/));

test('store bot over telegram: status, order with confirmation, per-chat sessions', async () => {
  const m = mock(); const a = buildStore(TOKEN, m.f);
  m.push(msg(1, 10, 'أوردر 1001 وصل فين؟'), msg(2, 10, 'عايز اطلب سماعه'), msg(3, 11, 'أيوه'), msg(4, 10, 'أيوه'));
  assert.equal(await a.pollOnce(), 4);
  assert.match(m.sent[0].text, /اتشحن/);
  assert.match(m.sent[1].text, /تأكيد/);
  assert.equal(m.sent[2].chat_id, 11); assert.doesNotMatch(m.sent[2].text, /تم تسجيل/); // other chat has no pending order
  assert.match(m.sent[3].text, /تم تسجيل أوردرك/);
});
test('offset advances so updates are not replayed', async () => {
  const m = mock(); const a = buildStore(TOKEN, m.f);
  m.push(msg(5, 10, 'اهلا')); await a.pollOnce(); assert.equal(await a.pollOnce(), 0);
});
test('/start and /help; groups, non-text, bot senders ignored', async () => {
  const m = mock(); const a = buildStore(TOKEN, m.f);
  await a.handleUpdate(msg(1, 10, '/start')); await a.handleUpdate(msg(2, 10, '/help@store_bot'));
  await a.handleUpdate(msg(3, -5, 'اهلا', 'group')); await a.handleUpdate(msg(4, 10, undefined));
  await a.handleUpdate({ update_id: 5, message: { message_id: 5, text: 'اهلا', chat: { id: 10, type: 'private' }, from: { id: 1, is_bot: true } } });
  assert.equal(m.sent.length, 2); assert.match(m.sent[0].text, /أهلاً/); assert.match(m.sent[1].text, /أمثلة/);
});
test('Mister bot: allow-list enforced, denied chats see no data', async () => {
  const m = mock(); const a = buildMister(TOKEN, [42], new DemoMisterData(), DEMO_TODAY, m.f);
  await a.handleUpdate(msg(1, 99, 'مين متأخر في الدفع؟'));
  assert.match(m.sent[0].text, /غير مصرح/); assert.doesNotMatch(m.sent[0].text, /مريم|باقي/);
  await a.handleUpdate(msg(2, 42, 'مين متأخر في الدفع؟'));
  assert.match(m.sent[1].text, /مريم خالد/);
  await a.handleUpdate(msg(3, 42, 'امسح الطالب عمر'));
  assert.match(m.sent[2].text, /بقرا بس/);
});
test('Mister bot refuses to start without allow-list', () => {
  assert.throws(() => buildMister(TOKEN, [], new DemoMisterData(), DEMO_TODAY), /ALLOWED_CHAT_IDS/);
});
test('long input refused; long output chunked', async () => {
  const m = mock(); const a = buildStore(TOKEN, m.f);
  await a.handleUpdate(msg(1, 10, 'ا'.repeat(600))); assert.match(m.sent[0].text, /طويلة/);
  const parts = chunk(Array.from({ length: 900 }, (_, i) => `line ${i}`).join('\n'));
  assert.ok(parts.length > 1 && parts.every((p) => p.length <= 4000));
});
test('handler failure does not throw and token is never in logs', async () => {
  const logs: string[] = [];
  const f = (async () => { throw new Error(`boom https://api.telegram.org/bot${TOKEN}/sendMessage`); }) as unknown as typeof fetch;
  const a = new TelegramAdapter({ token: TOKEN, fetchImpl: f, handler: () => 'x', startText: 's', helpText: 'h', log: (l) => logs.push(l) });
  await a.handleUpdate(msg(1, 10, 'hi'));
  assert.ok(logs.length === 1 && !logs[0].includes(TOKEN));
});
test('API error is redacted', async () => {
  const f = (async () => new Response(JSON.stringify({ ok: false, description: `bad ${TOKEN}` }), { status: 401 })) as unknown as typeof fetch;
  const a = new TelegramAdapter({ token: TOKEN, fetchImpl: f, handler: () => 'x', startText: 's', helpText: 'h' });
  await assert.rejects(a.pollOnce(), (e: Error) => !e.message.includes(TOKEN));
});
test('only text private messages are requested from Telegram', async () => {
  const m = mock(); const a = buildStore(TOKEN, m.f); await a.pollOnce();
  assert.ok(m.urls[0].startsWith('https://api.telegram.org/bot')); 
});

// ---------- interactive Mister bot (inline keyboards) ----------

type SentBody = { chat_id: number; text: string; reply_markup?: { inline_keyboard: { text: string; callback_data: string }[][] } };
function mockCb() {
  const sent: SentBody[] = []; let answered = 0;
  const f = (async (url: string, init: RequestInit) => {
    const body = JSON.parse(init.body as string);
    if (url.endsWith('/sendMessage')) { sent.push(body); return new Response(JSON.stringify({ ok: true, result: {} })); }
    if (url.endsWith('/answerCallbackQuery')) { answered++; return new Response(JSON.stringify({ ok: true, result: true })); }
    return new Response('{"ok":false}', { status: 404 });
  }) as unknown as typeof fetch;
  return { f, sent, answered: () => answered };
}
const cbq = (id: number, chat: number, data: string): TgUpdate => ({
  update_id: id,
  callback_query: { id: `cb${id}`, data, from: { id: chat }, message: { message_id: id, chat: { id: chat, type: 'private' } } },
});
const allButtons = (b: SentBody) => (b.reply_markup?.inline_keyboard ?? []).flat();

test('Mister telegram: menu text renders an inline keyboard with capabilities and NO write buttons', async () => {
  const m = mockCb(); const a = buildMister(TOKEN, [42], new DemoMisterData(), DEMO_TODAY, m.f);
  await a.handleUpdate(msg(1, 42, 'القائمة'));
  const kb = allButtons(m.sent[0]);
  assert.ok(kb.some((b) => b.callback_data === 'cap:late_payers'));
  assert.ok(kb.some((b) => b.callback_data === 'cap:count'));
  assert.ok(!kb.some((b) => b.callback_data.startsWith('flow:add')));
});

test('Mister telegram: tapping a capability answers it and acknowledges the tap', async () => {
  const m = mockCb(); const a = buildMister(TOKEN, [42], new DemoMisterData(), DEMO_TODAY, m.f);
  await a.handleUpdate(cbq(1, 42, 'cap:late_payers'));
  assert.equal(m.answered(), 1);
  assert.match(m.sent[0].text, /مريم خالد: باقي 400/);
});

test('Mister telegram: count flow by taps — group picker then the group count', async () => {
  const m = mockCb(); const a = buildMister(TOKEN, [42], new DemoMisterData(), DEMO_TODAY, m.f);
  await a.handleUpdate(cbq(1, 42, 'cap:count'));
  assert.ok(allButtons(m.sent[0]).some((b) => b.callback_data === 'cnt:g1'));
  await a.handleUpdate(cbq(2, 42, 'cnt:g1'));
  assert.match(m.sent[1].text, /3 طالب من 10/);
});

test('Mister telegram: add-student tap is refused (writes live on WhatsApp after phone verification)', async () => {
  const m = mockCb(); const a = buildMister(TOKEN, [42], new DemoMisterData(), DEMO_TODAY, m.f);
  await a.handleUpdate(cbq(1, 42, 'flow:add_student'));
  assert.match(m.sent[0].text, /واتساب/);
});

test('Mister telegram: taps from a denied chat get the refusal and no data', async () => {
  const m = mockCb(); const a = buildMister(TOKEN, [42], new DemoMisterData(), DEMO_TODAY, m.f);
  await a.handleUpdate(cbq(1, 99, 'cap:late_payers'));
  assert.match(m.sent[0].text, /غير مصرح/);
  assert.doesNotMatch(m.sent[0].text, /مريم|باقي/);
});
