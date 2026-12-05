import { test } from 'node:test';
import assert from 'node:assert/strict';
import { WhatsAppMisterBot } from '../whatsapp/bot.ts';
import { TelegramMisterBot } from '../telegram/bot.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import {
  DemoPersonDirectory, RoleIdentity, rolesOf, type RoleSession,
} from '../mister/roles.ts';
import { AudienceGuide } from '../mister/audience.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { findButton } from '../core/interactive.ts';

// Demo persons (mister/roles.ts DEMO_PERSONS) — all invented numbers.
const STUDENT_WA = '201010101010';   // أحمد سمير (s1)
const STUDENT2_WA = '201050505050';  // عمر محمود (s5)
const GUARDIAN_WA = '201060606060';  // الحاج محمود حسن — children s5, s6
const GUARDIAN1_WA = '201070707070'; // أم أحمد سمير — child s1 only
const MULTI_WA = '201030303030';     // أستاذ خالد منصور — teacher t2 + guardian of s2
const STRANGER = '201099999999';

const buildWa = () => {
  const data = new WritableDemoMisterData();
  const bot = new WhatsAppMisterBot({
    data, writes: data, today: DEMO_TODAY,
    directory: new DemoTeacherDirectory(), persons: new DemoPersonDirectory(),
  });
  return { bot, data };
};
const buildTg = () => {
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({
    data, writes: data, today: DEMO_TODAY,
    directory: new DemoTeacherDirectory(), persons: new DemoPersonDirectory(),
  });
  return { bot, data };
};

// ---------- directory & role resolution ----------

test('roles directory: a phone resolves to a person and their roles; multi-role person holds teacher+guardian', () => {
  const dir = new DemoPersonDirectory();
  const teacher = dir.findByPhone(DEMO_TEACHER.phone);
  assert.deepEqual(rolesOf(teacher!), ['teacher']);
  const student = dir.findByPhone(STUDENT_WA);
  assert.equal(student?.studentId, 's1');
  assert.deepEqual(rolesOf(student!), ['student']);
  const guardian = dir.findByPhone(GUARDIAN_WA);
  assert.deepEqual(guardian?.childrenIds, ['s5', 's6']);
  assert.deepEqual(rolesOf(guardian!), ['guardian']);
  const multi = dir.findByPhone(MULTI_WA);
  assert.deepEqual(rolesOf(multi!), ['teacher', 'guardian']);
  assert.equal(dir.findByPhone(STRANGER), undefined);
});

test('roles identity: dictated local-format number resolves a student; activating an unheld role is refused', () => {
  const identity = new RoleIdentity({ persons: new DemoPersonDirectory(), teachers: new DemoTeacherDirectory() });
  const s: RoleSession = { attempts: 0 };
  const r = identity.verifyDictated(s, '01010101010');
  assert.equal(r.ok, true);
  assert.equal(s.activeRole, 'student');
  assert.equal(identity.activateRole(s, 'teacher'), false);
  assert.equal(s.activeRole, 'student');
});

// ---------- WhatsApp: student ----------

test('whatsapp student: own number verifies silently into the STUDENT menu — no teacher capabilities, no write buttons', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: STUDENT_WA, text: 'سلام عليكم' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'stu:grades'));
  assert.ok(findButton(r, 'stu:homework'));
  assert.equal(findButton(r, 'cap:late_payers'), undefined);
  assert.equal(findButton(r, 'flow:add_student'), undefined);
});

test('whatsapp student: every capability answers with HIS OWN data only', async () => {
  const { bot } = buildWa();
  await bot.handle({ from: STUDENT_WA, text: 'ابدأ' });
  const groups = await bot.handle({ from: STUDENT_WA, callbackData: 'stu:groups' });
  assert.match(groups.text, /تالتة ثانوي - فيزياء/);
  assert.match(groups.text, /الخميس/);
  const att = await bot.handle({ from: STUDENT_WA, callbackData: 'stu:attendance' });
  assert.match(att.text, /غبت 0 من 2/);
  const grades = await bot.handle({ from: STUDENT_WA, callbackData: 'stu:grades' });
  assert.match(grades.text, /38\/40/);
  assert.match(grades.text, /27\/30/);
  assert.doesNotMatch(grades.text, /المراجعة النهائية/); // s7's grade title never appears
  const balance = await bot.handle({ from: STUDENT_WA, callbackData: 'stu:balance' });
  assert.match(balance.text, /مسدد بالكامل/);
  const hw = await bot.handle({ from: STUDENT_WA, callbackData: 'stu:homework' });
  assert.match(hw.text, /القوى المتوازنة/);
  assert.match(hw.text, /اتسلم/);
});

test('whatsapp student isolation: free text asking about ANOTHER student answers with his OWN data only — no names, no data of hers', async () => {
  const { bot } = buildWa();
  await bot.handle({ from: STUDENT_WA, text: 'ابدأ' });
  const r = await bot.handle({ from: STUDENT_WA, text: 'حضور مريم خالد' });
  // Capability expansion (owner order): student text is routed — but the
  // answer builder reads ONLY the bound student id, so a question naming
  // another student returns his own attendance, never hers.
  assert.equal(r.intent, 'attendance');
  assert.match(r.text, /حضورك/);
  assert.doesNotMatch(r.text, /مريم/);
  const tap = await bot.handle({ from: STUDENT_WA, callbackData: 'cap:late_payers' });
  assert.doesNotMatch(tap.text, /مريم|باقي 400/);
});

// ---------- WhatsApp: guardian ----------

test('whatsapp guardian (one child): verifies straight into the child menu and reads the child data', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: GUARDIAN1_WA, text: 'اهلا' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'grd:balance:s1'));
  const bal = await bot.handle({ from: GUARDIAN1_WA, callbackData: 'grd:balance:s1' });
  assert.match(bal.text, /مسدد بالكامل/);
  const grades = await bot.handle({ from: GUARDIAN1_WA, callbackData: 'grd:grades:s1' });
  assert.match(grades.text, /درجات أحمد سمير/);
  assert.match(grades.text, /38\/40/);
});

test('whatsapp guardian (two children): picker first, then per-child answers', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: GUARDIAN_WA, text: 'اهلا' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'child:s5'));
  assert.ok(findButton(r, 'child:s6'));
  const menu = await bot.handle({ from: GUARDIAN_WA, callbackData: 'child:s5' });
  assert.equal(menu.intent, 'child_menu');
  const bal = await bot.handle({ from: GUARDIAN_WA, callbackData: 'grd:balance:s5' });
  assert.match(bal.text, /باقي 300/);
  const hw = await bot.handle({ from: GUARDIAN_WA, callbackData: 'grd:homework:s6' });
  assert.match(hw.text, /واجب المتجهات/);
  assert.match(hw.text, /اتسلم/);
});

test('whatsapp guardian isolation: a forged tap for a student who is NOT his child is refused with NO data', async () => {
  const { bot } = buildWa();
  await bot.handle({ from: GUARDIAN_WA, text: 'اهلا' });
  const forged = await bot.handle({ from: GUARDIAN_WA, callbackData: 'grd:grades:s3' });
  assert.equal(forged.intent, 'forbidden');
  assert.doesNotMatch(forged.text, /يوسف|اختبار الحركة|30\/40/);
  const forgedPick = await bot.handle({ from: GUARDIAN_WA, callbackData: 'child:s3' });
  assert.equal(forgedPick.intent, 'forbidden');
  assert.doesNotMatch(forgedPick.text, /يوسف/);
  const byText = await bot.handle({ from: GUARDIAN_WA, text: 'درجات يوسف عادل' });
  assert.doesNotMatch(byText.text, /يوسف|30\/40/);
});

test('audience guide isolation (unit): guardian handlers re-validate membership before reading any row', () => {
  const g = new AudienceGuide({ data: new DemoMisterData() });
  const session = {};
  const ok = g.handleGuardianCallback(session, ['s5'], 'grd:balance:s5');
  assert.match(ok.text, /باقي 300/);
  const no = g.handleGuardianCallback(session, ['s5'], 'grd:balance:s2');
  assert.equal(no.intent, 'forbidden');
  assert.doesNotMatch(no.text, /مريم|400/);
});

// ---------- WhatsApp: multi-role ----------

test('whatsapp multi-role: verification offers the role picker; nothing role-scoped leaks before a pick', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: MULTI_WA, text: 'اهلا' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'role:pick:teacher'));
  assert.ok(findButton(r, 'role:pick:guardian'));
  const early = await bot.handle({ from: MULTI_WA, callbackData: 'cap:late_payers' });
  assert.equal(early.intent, 'role_pick');
  assert.doesNotMatch(early.text, /مريم|باقي/);
  const forged = await bot.handle({ from: MULTI_WA, callbackData: 'role:pick:student' });
  assert.equal(forged.intent, 'role_pick'); // not his role: picker again, nothing bound
  assert.equal(bot.sessionFor(MULTI_WA).activeRole, undefined);
});

test('whatsapp multi-role: guardian pick scopes to his child only; switch then teacher pick unlocks writes', async () => {
  const { bot, data } = buildWa();
  await bot.handle({ from: MULTI_WA, text: 'اهلا' });
  const asGuardian = await bot.handle({ from: MULTI_WA, callbackData: 'role:pick:guardian' });
  assert.equal(asGuardian.intent, 'role_selected');
  assert.ok(findButton(asGuardian, 'grd:balance:s2'));
  const bal = await bot.handle({ from: MULTI_WA, callbackData: 'grd:balance:s2' });
  assert.match(bal.text, /باقي 400/);
  const other = await bot.handle({ from: MULTI_WA, callbackData: 'grd:balance:s1' });
  assert.equal(other.intent, 'forbidden');

  const picker = await bot.handle({ from: MULTI_WA, callbackData: 'role:switch' });
  assert.equal(picker.intent, 'role_pick');
  const asTeacher = await bot.handle({ from: MULTI_WA, callbackData: 'role:pick:teacher' });
  assert.equal(asTeacher.intent, 'role_selected');
  assert.ok(findButton(asTeacher, 'flow:add_student'));
  await bot.handle({ from: MULTI_WA, callbackData: 'flow:add_student' });
  await bot.handle({ from: MULTI_WA, callbackData: 'pick:group:g1' });
  await bot.handle({ from: MULTI_WA, text: 'طالب الأدوار' });
  await bot.handle({ from: MULTI_WA, callbackData: 'pick:skip_phone' });
  const before = data.students().length;
  const done = await bot.handle({ from: MULTI_WA, callbackData: 'cfm:yes' });
  assert.equal(done.intent, 'flow_done');
  assert.equal(data.students().length, before + 1);
});

// ---------- WhatsApp: regressions through the person directory ----------

test('whatsapp teacher via the person directory: single-role teacher still lands directly on the teacher menu', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: DEMO_TEACHER.phone, text: 'سلام عليكم' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'flow:add_student'));
  assert.equal(bot.sessionFor(DEMO_TEACHER.phone).activeRole, 'teacher');
});

test('whatsapp roles: the 3-attempt lockout applies with the person directory too', async () => {
  const { bot } = buildWa();
  await bot.handle({ from: STRANGER, text: 'اهلا' });
  await bot.handle({ from: STRANGER, text: '01001111111' });
  await bot.handle({ from: STRANGER, text: '01002222222' });
  const third = await bot.handle({ from: STRANGER, text: '01003333333' });
  assert.equal(third.intent, 'identity_locked');
  const student = await bot.handle({ from: STRANGER, text: STUDENT_WA });
  assert.equal(student.intent, 'identity_locked');
});

// ---------- Telegram: student / guardian / multi-role ----------

test('telegram student: own contact card verifies into the student menu; answers are his own', () => {
  const { bot } = buildTg();
  const chat = 101;
  const r = bot.handleContact(chat, chat, { phone_number: STUDENT_WA, user_id: chat });
  assert.equal(r.intent, 'identity_verified');
  assert.equal(r.keyboard, 'remove');
  assert.ok(findButton(r, 'stu:grades'));
  assert.equal(findButton(r, 'flow:add_student'), undefined);
  const bal = bot.handleCallback(chat, 'stu:balance');
  assert.match(bal.text, /مسدد بالكامل/);
  const grades = bot.handleCallback(chat, 'stu:grades');
  assert.match(grades.text, /38\/40/);
  assert.doesNotMatch(grades.text, /المراجعة النهائية/);
});

test('telegram guardian: own card verifies; picker for two children; forged child tap refused with no data', () => {
  const { bot } = buildTg();
  const chat = 102;
  const r = bot.handleContact(chat, chat, { phone_number: GUARDIAN_WA, user_id: chat });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'child:s5'));
  assert.ok(findButton(r, 'child:s6'));
  const att = bot.handleCallback(chat, 'grd:att:s6');
  assert.match(att.text, /مفيش حضور مسجل/);
  const forged = bot.handleCallback(chat, 'grd:att:s1');
  assert.equal(forged.intent, 'forbidden');
  assert.doesNotMatch(forged.text, /أحمد سمير|حضر/);
});

test('telegram guardian isolation: a card carrying a STUDENT number but someone else\'s user_id never binds', () => {
  const { bot } = buildTg();
  const chat = 103;
  const r = bot.handleContact(chat, chat, { phone_number: STUDENT_WA, user_id: 999 });
  assert.equal(r.intent, 'identity_failed');
  assert.equal(bot.sessionFor(chat).personId, undefined);
});

test('telegram multi-role: card verifies into the picker; teacher pick and guardian pick both work', () => {
  const { bot } = buildTg();
  const chat = 104;
  const r = bot.handleContact(chat, chat, { phone_number: MULTI_WA, user_id: chat });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'role:pick:teacher'));
  assert.ok(findButton(r, 'role:pick:guardian'));
  const asTeacher = bot.handleCallback(chat, 'role:pick:teacher');
  assert.equal(asTeacher.intent, 'role_selected');
  assert.ok(findButton(asTeacher, 'flow:add_student'));
  const picker = bot.handleCallback(chat, 'role:switch');
  assert.equal(picker.intent, 'role_pick');
  const asGuardian = bot.handleCallback(chat, 'role:pick:guardian');
  assert.equal(asGuardian.intent, 'role_selected');
  assert.ok(findButton(asGuardian, 'grd:balance:s2'));
});
