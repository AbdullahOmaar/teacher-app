import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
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

test('add student: name typed, group tapped, phone skipped, confirm writes', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_student');
  const picker = guide.handleText(s, 'طالب تجريبي');
  assert.ok(findButton(picker, 'pick:group:g2'));
  const phoneStep = tap(guide, s, 'pick:group:g2');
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
  guide.handleText(s, 'طالب برقم');
  tap(guide, s, 'pick:group:g1');
  const confirm = guide.handleText(s, '0100 555 1234');
  assert.match(confirm.text, /01005551234/);
  tap(guide, s, 'cfm:yes');
  assert.equal(data.students().find((x) => x.name === 'طالب برقم')?.phone, '01005551234');
});

test('add student: cancel at confirm writes nothing', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  const before = data.students().length;
  tap(guide, s, 'flow:add_student');
  guide.handleText(s, 'طالب هيتلغي');
  tap(guide, s, 'pick:group:g1');
  tap(guide, s, 'pick:skip_phone');
  const r = tap(guide, s, 'cfm:no');
  assert.equal(r.intent, 'flow_cancelled');
  assert.equal(data.students().length, before);
});

test('add student: typing a group name at the picker step does not advance the flow', () => {
  const { guide } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_student');
  guide.handleText(s, 'طالب ما');
  const r = guide.handleText(s, 'تالتة ثانوي');
  assert.equal(r.intent, 'flow_reprompt');
  assert.equal(s.flow?.kind, 'add_student_group');
  assert.ok(findButton(r, 'pick:group:g1'));
});

test('add group: name typed, day/time/capacity all tapped, confirm writes', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_group');
  const dayStep = guide.handleText(s, 'مجموعة المراجعة');
  assert.ok(findButton(dayStep, 'pick:day:5'));
  const timeStep = tap(guide, s, 'pick:day:5');
  assert.ok(findButton(timeStep, 'pick:time:2'));
  const capStep = tap(guide, s, 'pick:time:2');
  assert.ok(findButton(capStep, 'pick:cap:20'));
  const confirm = tap(guide, s, 'pick:cap:20');
  assert.match(confirm.text, /الجمعة/);
  assert.match(confirm.text, /5:00 م/);
  assert.match(confirm.text, /20 طالب/);
  const done = tap(guide, s, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  const added = data.groups().find((x) => x.name === 'مجموعة المراجعة');
  assert.ok(added && added.day === 5 && added.time === '5:00 م' && added.capacity === 20);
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
  guide.handleText(s, 'طالب التأكيد النصي');
  tap(guide, s, 'pick:group:g3');
  tap(guide, s, 'pick:skip_phone');
  const done = guide.handleText(s, 'أيوه');
  assert.equal(done.intent, 'flow_done');
  assert.ok(data.students().some((x) => x.name === 'طالب التأكيد النصي'));
});

test('writable demo data never mutates the shared read-only demo dataset', () => {
  const { guide, data } = writeGuide(); const s: GuideSession = {};
  tap(guide, s, 'flow:add_group');
  guide.handleText(s, 'مجموعة عزل');
  tap(guide, s, 'pick:day:0');
  tap(guide, s, 'pick:time:0');
  tap(guide, s, 'pick:cap:10');
  tap(guide, s, 'cfm:yes');
  assert.equal(data.groups().length, 4);
  assert.equal(new DemoMisterData().groups().length, 3);
});
