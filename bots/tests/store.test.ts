import { test } from 'node:test';
import assert from 'node:assert/strict';
import { StoreBot, type Session } from '../store/bot.ts';
import { DemoStoreData } from '../store/data.ts';
import { normalize } from '../core/normalize.ts';

const mk = () => { const d = new DemoStoreData(); return { d, bot: new StoreBot(d), s: {} as Session }; };
const say = (x: ReturnType<typeof mk>, t: string) => x.bot.reply(t, x.s);

test('normalize digits, tashkeel, alef/yaa', () => {
  assert.equal(normalize('أُوردر ١٠٠١؟'), 'اوردر 1001');
  assert.equal(normalize('مَدرسة'), 'مدرسه');
});

// Corpus: [message, expected intent]
const corpus: [string, string][] = [
  ['أوردر 1001 وصل فين؟', 'order_status'],
  ['اوردر ١٠٠١', 'order_status'],
  ['طلبي رقم 1002 حالته ايه', 'order_status'],
  ['السلام عليكم', 'greet'],
  ['ازيك', 'greet'],
  ['بكام السماعة', 'price'],
  ['سعر الشاحن', 'price'],
  ['كفر موبايل بكام', 'price'],
  ['السماعه متوفرة؟', 'stock'],
  ['الشاحن موجود', 'stock'],
  ['عندكم ايه', 'list'],
  ['عايز اكلم موظف', 'human'],
  ['عندي شكوى', 'human'],
  ['شكرا ليك', 'thanks'],
  ['blah blah', 'fallback'],
  ['عايز اطلب سماعه', 'new_order'],
  ['عاوز كفرين', 'new_order'],
];
for (const [msg, intent] of corpus) {
  test(`corpus: ${msg} -> ${intent}`, () => assert.equal(say(mk(), msg).intent, intent));
}

test('status shows Arabic status and eta', () => {
  const r = say(mk(), 'أوردر 1001 وصل فين؟');
  assert.match(r.text, /اتشحن/); assert.match(r.text, /بكرة/);
});
test('unknown order id', () => assert.match(say(mk(), 'اوردر 9999').text, /مش لاقي/));
test('asks for id then answers', () => {
  const x = mk(); say(x, 'عايز اتابع الاوردر'); assert.match(say(x, '1002').text, /قيد المراجعة/);
});
test('new order needs confirmation, then creates and decrements stock', () => {
  const x = mk();
  const r1 = say(x, 'عايز اطلب 2 كفر'); assert.match(r1.text, /180 جنيه/);
  assert.equal(x.d.getOrder(1004), undefined);
  const r2 = say(x, 'ايوه'); assert.equal(r2.intent, 'create_confirmed');
  assert.equal(x.d.getOrder(1004)?.items[0].qty, 2);
  assert.equal(x.d.products().find((p) => p.id === 'p3')!.stock, 38);
});
test('declining does not create', () => {
  const x = mk(); say(x, 'عايز اطلب سماعه'); say(x, 'لا'); assert.equal(x.d.getOrder(1004), undefined);
});
test('out of stock product is refused', () => assert.match(say(mk(), 'عايز اطلب شاحن').text, /خلص/));
test('over-stock quantity refused', () => assert.match(say(mk(), 'عايز اطلب 50 سماعه').text, /12/));
test('cancel pending order needs confirmation', () => {
  const x = mk(); const r = say(x, 'الغي اوردر 1002'); assert.match(r.text, /تأكيد/);
  assert.equal(x.d.getOrder(1002)!.status, 'pending');
  say(x, 'أيوه'); assert.equal(x.d.getOrder(1002)!.status, 'cancelled');
});
test('cannot cancel shipped order', () => {
  const x = mk(); assert.match(say(x, 'الغي اوردر 1001').text, /مينفعش/); assert.equal(x.d.getOrder(1001)!.status, 'shipped');
});
test('cancel uses last order in conversation', () => {
  const x = mk(); say(x, 'اوردر 1002'); assert.match(say(x, 'الغي الاوردر').text, /#1002/);
});
test('pending question abandoned when user changes topic', () => {
  const x = mk(); say(x, 'عايز اطلب سماعه'); say(x, 'بكام الكفر'); assert.equal(x.s.pending, undefined);
});
test('typo tolerance', () => assert.equal(say(mk(), 'بكام السماعه البلوتوس').intent, 'price'));
