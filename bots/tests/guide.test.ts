import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MisterGuide, type GuideSession, type GuideFlow } from '../mister/guide.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { flatButtons, findButton, type BotReply } from '../core/interactive.ts';

const readGuide = () => new MisterGuide({ data: new DemoMisterData(), today: DEMO_TODAY });
const writeGuide = () => {
  const data = new WritableDemoMisterData();
  return { guide: new MisterGuide({ data, today: DEMO_TODAY, writes: data, writesEnabled: true }), data };
};
const tap = (g: MisterGuide, s: GuideSession, data: string): BotReply => g.handleCallback(s, data);

test('menu offers every read capability as a button; no write buttons when read-only', () => {
  const m = readGuide().menu();
  for (const d of ['cap:late_payers', 'cap:absent_today', 'cap:schedule_today', 'cap:count', 'cap:schedule', 'cap:capacity', 'cap:ask_student'])
    assert.ok(findButton(m, d), `missing ${d}`);
  assert.equal(findButton(m, 'flow:add_student'), undefined);
  assert.equal(findButton(m, 'flow:add_group'), undefined);
});

test('menu word and greet open the menu', () => {
  const g = readGuide(); const s: GuideSession = {};
  assert.equal(g.handleText(s, 'القائمة').intent, 'menu');
  assert.ok(flatButtons(g.handleText(s, 'سلام عليكم')).length >= 6);
});

test('capability buttons answer exactly like the typed questions', () => {
  const g = readGuide(); const s: GuideSession = {};
  assert.match(tap(g, s, 'cap:late_payers').text, /مريم خالد: باقي 400/);
  assert.match(tap(g, s, 'cap:absent_today').text, /مريم خالد/);
  assert.match(tap(g, s, 'cap:schedule_today').text, /تالتة ثانوي/);
  assert.match(tap(g, s, 'cap:capacity').text, /فاضل 7 مكان/);
});

test('count flow: pick a group by button, never typed', () => {
  const g = readGuide(); const s: GuideSession = {};
  const picker = tap(g, s, 'cap:count');
  assert.ok(findButton(picker, 'cnt:g1'));
  assert.match(tap(g, s, 'cnt:g1').text, /3 طالب من 10/);
  assert.match(tap(g, s, 'cnt:all').text, /إجمالي الطلاب: 7/);
});

test('schedule flow: pick a group by button', () => {
  const g = readGuide(); const s: GuideSession = {};
  tap(g, s, 'cap:schedule');
  assert.match(tap(g, s, 'sch:g2').text, /تانية ثانوي - فيزياء: السبت 3:00 م/);
});

test('ask-student flow: name is free text, answer follows', () => {
  const g = readGuide(); const s: GuideSession = {};
  tap(g, s, 'cap:ask_student');
  assert.match(g.handleText(s, 'كريم ناصر').text, /اتأخر/);
  assert.equal(s.flow, undefined);
});

test('fallback offers the menu buttons instead of a text wall', () => {
  const g = readGuide(); const s: GuideSession = {};
  const r = g.handleText(s, 'زقزقة العصافير فوق الشجرة');
  assert.equal(r.intent, 'fallback');
  assert.ok(findButton(r, 'cap:late_payers'));
});

test('read-only guide refuses write flows by button and by text path stays with the bot refusal', () => {
  const g = readGuide(); const s: GuideSession = {};
  assert.match(tap(g, s, 'flow:add_student').text, /واتساب/);
  assert.equal(s.flow, undefined);
  assert.match(g.handleText(s, 'امسح الطالب عمر').text, /بقرا بس/);
});

// ---------- write flows (writes-enabled sessions) ----------

test('writes-enabled menu shows add buttons', () => {
  const { guide } = writeGuide();
  assert.ok(findButton(guide.menu(), 'flow:add_student'));
  assert.ok(findButton(guide.menu(), 'flow:add_group'));
});

test('add student: group tapped first, name typed, phone skipped, confirm writes', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  const picker = tap(guide, s, 'flow:add_student');
  assert.ok(findButton(picker, 'pick:group:g2'));
  const nameStep = tap(guide, s, 'pick:group:g2');
  assert.match(nameStep.text, /اكتب اسم الطالب/);
  const phoneStep = guide.handleText(s, 'طالب تجريبي');
  assert.ok(findButton(phoneStep, 'pick:skip_phone'));
  const confirm = tap(guide, s, 'pick:skip_phone');
  assert.match(confirm.text, /تأكيد الإضافة/);
  assert.match(confirm.text, /طالب تجريبي/);
  const done = tap(guide, s, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  const added = data.students().find((x) => x.name === 'طالب تجريبي');
  assert.ok(added && added.groupId === 'g2');
  assert.equal(s.flow, undefined);
});

test('add student with a dictated phone number', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  guide.handleText(s, 'أضف طالب');
  tap(guide, s, 'pick:group:g1');
  guide.handleText(s, 'طالب برقم');
  const confirm = guide.handleText(s, '0100 555 1234');
  assert.match(confirm.text, /01005551234/);
  tap(guide, s, 'cfm:yes');
  assert.equal(data.students().find((x) => x.name === 'طالب برقم')?.phone, '01005551234');
});

test('add student: cancel at confirm writes nothing', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  const before = data.students().length;
  tap(guide, s, 'flow:add_student');
  tap(guide, s, 'pick:group:g1');
  guide.handleText(s, 'طالب هيتلغي');
  tap(guide, s, 'pick:skip_phone');
  const r = tap(guide, s, 'cfm:no');
  assert.equal(r.intent, 'flow_cancelled');
  assert.equal(data.students().length, before);
});

test('add student: typing a group name at the picker step does not advance the flow', () => {
  const { guide } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_student');
  const r = guide.handleText(s, 'تالتة ثانوي');
  assert.equal(r.intent, 'flow_reprompt');
  assert.equal(s.flow?.kind, 'add_student_group');
  assert.ok(findButton(r, 'pick:group:g1'));
});

test('add group: name typed, billing/price/day/time/capacity all tapped, confirm writes', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_group');
  const billingStep = guide.handleText(s, 'مجموعة المراجعة');
  assert.ok(findButton(billingStep, 'pick:billing:monthly'));
  assert.ok(findButton(billingStep, 'pick:billing:per_session'));
  const priceStep = tap(guide, s, 'pick:billing:monthly');
  assert.ok(findButton(priceStep, 'pick:price:400'));
  const dayStep = tap(guide, s, 'pick:price:400');
  assert.ok(findButton(dayStep, 'pick:day:5'));
  const timeStep = tap(guide, s, 'pick:day:5');
  assert.ok(findButton(timeStep, 'pick:time:2'));
  const capStep = tap(guide, s, 'pick:time:2');
  assert.ok(findButton(capStep, 'pick:cap:20'));
  const confirm = tap(guide, s, 'pick:cap:20');
  assert.match(confirm.text, /شهري ثابت/);
  assert.match(confirm.text, /400 ج/);
  assert.match(confirm.text, /الجمعة/);
  assert.match(confirm.text, /5:00 م/);
  assert.match(confirm.text, /20 طالب/);
  const done = tap(guide, s, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  const added = data.groups().find((x) => x.name === 'مجموعة المراجعة');
  assert.ok(added && added.day === 5 && added.time === '5:00 م' && added.capacity === 20 && added.billing === 'monthly' && added.price === 400);
});

test('add group: cancel mid-flow writes nothing and clears state', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  const before = data.groups().length;
  tap(guide, s, 'flow:add_group');
  guide.handleText(s, 'مجموعة مؤقتة');
  const r = tap(guide, s, 'nav:cancel');
  assert.equal(r.intent, 'flow_cancelled');
  assert.equal(data.groups().length, before);
  assert.equal(s.flow, undefined);
});

test('typed yes/no also resolve a confirmation', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_student');
  tap(guide, s, 'pick:group:g3');
  guide.handleText(s, 'طالب التأكيد النصي');
  tap(guide, s, 'pick:skip_phone');
  const done = guide.handleText(s, 'أيوه');
  assert.equal(done.intent, 'flow_done');
  assert.ok(data.students().some((x) => x.name === 'طالب التأكيد النصي'));
});

// ---------- round 2: back navigation + flow expiry ----------

test('back button walks the add-group flow backwards step by step', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  const kind = () => (s.flow as GuideFlow | undefined)?.kind; // fresh read (assert.equal narrows)
  tap(guide, s, 'flow:add_group');
  guide.handleText(s, 'مجموعة الرجوع');
  tap(guide, s, 'pick:billing:monthly');
  tap(guide, s, 'pick:price:300');
  assert.equal(kind(), 'add_group_day');
  const toPrice = tap(guide, s, 'nav:back');
  assert.equal(kind(), 'add_group_price');
  assert.ok(findButton(toPrice, 'pick:price:250'));
  const toBilling = tap(guide, s, 'nav:back');
  assert.equal(kind(), 'add_group_billing');
  assert.ok(findButton(toBilling, 'pick:billing:per_session'));
  // Forward again with different choices — the write carries the NEW values.
  tap(guide, s, 'pick:billing:per_session');
  tap(guide, s, 'pick:price:75');
  tap(guide, s, 'pick:day:3');
  tap(guide, s, 'pick:time:0');
  tap(guide, s, 'pick:cap:10');
  const done = tap(guide, s, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  const added = data.groups().find((x) => x.name === 'مجموعة الرجوع');
  assert.ok(added && added.billing === 'per_session' && added.price === 75 && added.day === 3);
});

test('back from add-student confirm returns to the phone step; typed «رجوع» also goes back', () => {
  const { guide } = writeGuide(); const s: GuideSession = {};
  const kind = () => (s.flow as GuideFlow | undefined)?.kind;
  tap(guide, s, 'flow:add_student');
  tap(guide, s, 'pick:group:g1');
  guide.handleText(s, 'طالب الرجوع');
  tap(guide, s, 'pick:skip_phone');
  assert.equal(kind(), 'add_student_confirm');
  const phoneStep = tap(guide, s, 'nav:back');
  assert.equal(kind(), 'add_student_phone');
  assert.ok(findButton(phoneStep, 'pick:skip_phone'));
  const nameStep = guide.handleText(s, 'رجوع');
  assert.equal(kind(), 'add_student_name');
  assert.match(nameStep.text, /اكتب اسم الطالب/);
});

test('every multi-step flow step offers back + cancel (first steps: cancel only)', () => {
  const { guide } = writeGuide(); const s: GuideSession = {};
  const first = tap(guide, s, 'flow:add_student'); // group picker = first step
  assert.ok(findButton(first, 'nav:cancel'));
  const nameStep = tap(guide, s, 'pick:group:g1');
  assert.ok(findButton(nameStep, 'nav:back'));
  assert.ok(findButton(nameStep, 'nav:cancel'));
});

test('flow expiry: idle past the TTL drops the flow with a clear notice; activity slides the window', () => {
  let now = 1_000_000;
  const data = new WritableDemoMisterData();
  const guide = new MisterGuide({ data, today: DEMO_TODAY, writes: data, writesEnabled: true, now: () => now, flowTtlMs: 60_000 });
  const s: GuideSession = {};
  tap(guide, s, 'flow:add_student');
  now += 50_000; // still inside the window — and this tap slides it
  tap(guide, s, 'pick:group:g1');
  assert.equal(s.flow?.kind, 'add_student_name');
  now += 50_000; // 100s since start, but only 50s since last activity
  guide.handleText(s, 'طالب الجلسة');
  assert.equal(s.flow?.kind, 'add_student_phone');
  now += 61_000; // idle past the TTL now
  const expired = guide.handleText(s, '01005551234');
  assert.equal(expired.intent, 'session_expired');
  assert.match(expired.text, /انتهت الجلسة/);
  assert.equal(s.flow, undefined);
  assert.equal(data.students().some((x) => x.name === 'طالب الجلسة'), false); // nothing half-written
  // And the guide is fully usable right after.
  assert.equal(guide.handleText(s, 'مين متأخر في الدفع؟').intent, 'late_payers');
});

test('writable demo data never mutates the shared read-only demo dataset', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_group');
  guide.handleText(s, 'مجموعة عزل');
  tap(guide, s, 'pick:billing:per_session');
  tap(guide, s, 'pick:price:50');
  tap(guide, s, 'pick:day:0');
  tap(guide, s, 'pick:time:0');
  tap(guide, s, 'pick:cap:10');
  tap(guide, s, 'cfm:yes');
  assert.equal(data.groups().length, 4);
  assert.equal(new DemoMisterData().groups().length, 3);
});
