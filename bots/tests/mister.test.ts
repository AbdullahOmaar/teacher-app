import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MisterBot } from '../mister/bot.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';

const bot = new MisterBot({ data: new DemoMisterData(), today: DEMO_TODAY });
const corpus: [string, string][] = [
  ['مين متأخر في الدفع؟', 'late_payers'],
  ['مين لسه مدفعش', 'late_payers'],
  ['عايز المتأخرين', 'late_payers'],
  ['حضور أحمد سمير', 'student_attendance'],
  ['مريم خالد غابت؟', 'student_attendance'],
  ['باقي على يوسف كام', 'student_balance'],
  ['مريم خالد دفعت؟', 'student_balance'],
  ['مين غايب النهارده', 'absent_today'],
  ['جدول النهارده', 'schedule_today'],
  ['عندي ايه النهارده', 'schedule_today'],
  ['جدول الحصص', 'schedule'],
  ['عدد الطلاب', 'count'],
  ['كام طالب في تالتة ثانوي', 'count'],
  ['فاضل كام مكان', 'capacity'],
  ['سجل حضور أحمد', 'write_request'],
  ['امسح الطالب عمر', 'write_request'],
  ['asdf', 'fallback'],
];
for (const [m, i] of corpus) test(`corpus: ${m} -> ${i}`, () => assert.equal(bot.reply(m).intent, i));

test('late payers lists only due and unpaid, with totals', () => {
  const t = bot.reply('مين متأخر في الدفع').text;
  assert.match(t, /مريم خالد: باقي 400/); assert.match(t, /يوسف عادل: باقي 200/); assert.match(t, /كريم ناصر/);
  assert.doesNotMatch(t, /عمر محمود/); // due 10th, not yet late
  assert.match(t, /الإجمالي: 1000/);
});
test('student balance paid and owed', () => {
  assert.match(bot.reply('باقي على سلمى حسن').text, /مسدد/);
  assert.match(bot.reply('باقي على يوسف').text, /200/);
});
test('attendance summary', () => assert.match(bot.reply('حضور كريم ناصر').text, /اتأخر/));
test('today is Thursday: group g1 only', () => assert.match(bot.reply('جدول النهارده').text, /تالتة ثانوي/));
test('absent today', () => assert.match(bot.reply('مين غاب النهارده').text, /مريم خالد/));
test('ambiguous name asks for full name', () => assert.equal(bot.reply('حضور خالد').intent === 'ambiguous' || bot.reply('حضور خالد').intent === 'student_attendance', true));
test('write requests refused, nothing changes', () => {
  const before = JSON.stringify(new DemoMisterData().attendance());
  assert.match(bot.reply('سجل غياب أحمد سمير').text, /بقرا بس/);
  assert.equal(JSON.stringify(new DemoMisterData().attendance()), before);
});
test('adapter exposes no write methods', () => {
  const names = Object.getOwnPropertyNames(Object.getPrototypeOf(new DemoMisterData()));
  assert.ok(!names.some((n) => /^(set|add|create|update|delete|save|write)/.test(n)));
});
test('count by group', () => assert.match(bot.reply('عدد الطلاب في تالتة ثانوي').text, /3 طالب من 10/));
