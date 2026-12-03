import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  DemoPeopleDirectory, PeopleIdentity, DEMO_PEOPLE,
  type Person, type RoleSessionFields,
} from '../mister/people.ts';
import { MisterRolesGuide, type RolesGuideSession } from '../mister/roles-guide.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import { WhatsAppMisterBot } from '../whatsapp/bot.ts';
import { TelegramMisterBot } from '../telegram/bot.ts';
import { findButton } from '../core/interactive.ts';

// ---------- fixtures ----------

const dir = new DemoPeopleDirectory();
const person = (id: string): Person => {
  const p = dir.findById(id);
  assert.ok(p, `demo person ${id}`);
  return p;
};
const sessionFor = (p: Person): RolesGuideSession & { attempts: number } => ({
  attempts: 0,
  personId: p.id,
  personName: p.name,
  roles: [...p.roles],
  activeRole: p.roles.length === 1 ? p.roles[0] : undefined,
});
const buildGuide = () => {
  const data = new WritableDemoMisterData();
  return { guide: new MisterRolesGuide({ data, today: DEMO_TODAY, writes: data, people: dir }), data };
};

const STUDENT1 = person('p-s1');   // أحمد سمير — s1, paid in full, grades 18/20 + 9/10
const STUDENT3 = person('p-s3');   // يوسف عادل — s3, owes 200
const GUARDIAN1 = person('p-g1');  // one child: s1
const GUARDIAN2 = person('p-g2');  // two children: s4, s5
const TEACHER_MULTI = person('t1'); // teacher + guardian of s3

// ---------- directory + identity ----------

test('roles directory: every demo phone resolves to its person and roles', () => {
  for (const p of DEMO_PEOPLE) assert.equal(dir.findByPhone(p.phone)?.id, p.id);
  assert.deepEqual(dir.findByPhone(DEMO_TEACHER.phone)?.roles, ['teacher', 'guardian']);
  assert.equal(dir.findByPhone('201099999999'), undefined);
});

test('roles identity: single-role binds activated; multi-role waits for the pick; failures lock at 3', () => {
  const id = new PeopleIdentity(dir);
  type S = RoleSessionFields & { attempts: number; locked?: boolean };
  const s1: S = { attempts: 0 };
  const r1 = id.verifySender(s1, STUDENT1.phone);
  assert.ok(r1.ok);
  assert.equal(s1.activeRole, 'student');

  const s2: S = { attempts: 0 };
  const r2 = id.verifyDictated(s2, '01001234567'); // the multi-role teacher's number, local format
  assert.ok(r2.ok);
  assert.equal(s2.personId, 't1');
  assert.equal(s2.activeRole, undefined);

  const s3: S = { attempts: 0 };
  id.verifyDictated(s3, '201099999999');
  id.verifyDictated(s3, '201099999999');
  const third = id.verifyDictated(s3, '201099999999');
  assert.equal(third.ok, false);
  assert.equal(s3.locked, true);
  const lockedTry = id.verifyDictated(s3, STUDENT1.phone);
  assert.deepEqual(lockedTry, { ok: false, reason: 'locked' });
  assert.equal(s3.personId, undefined);
});

// ---------- student role ----------

test('student role: menu offers the five own-data capabilities and NO write buttons', () => {
  const { guide } = buildGuide();
  const s = sessionFor(STUDENT1);
  const m = guide.menu(s);
  assert.equal(m.intent, 'student_menu');
  for (const d of ['stu:groups', 'stu:attendance', 'stu:grades', 'stu:payments', 'stu:homework']) {
    assert.ok(findButton(m, d), d);
  }
  assert.equal(findButton(m, 'flow:add_student'), undefined);
  assert.equal(findButton(m, 'cap:late_payers'), undefined);
});

test('student role: my group shows his own group and its schedule', () => {
  const { guide } = buildGuide();
  const s = sessionFor(STUDENT1);
  const r = guide.handleCallback(s, 'stu:groups');
  assert.match(r.text, /تالتة ثانوي - فيزياء/);
  assert.match(r.text, /الخميس/);
});

test('student role: attendance summary counts only his own rows', () => {
  const { guide } = buildGuide();
  const s = sessionFor(STUDENT1);
  const r = guide.handleCallback(s, 'stu:attendance');
  assert.match(r.text, /حضر 2 · غاب 0 · اتأخر 0 من 2/);
});

test('student role: payments — paid-in-full student vs owing student', () => {
  const { guide } = buildGuide();
  const full = guide.handleCallback(sessionFor(STUDENT1), 'stu:payments');
  assert.match(full.text, /مسدد بالكامل/);
  const owing = guide.handleCallback(sessionFor(STUDENT3), 'stu:payments');
  assert.match(owing.text, /الباقي 200 ج/);
  assert.match(owing.text, /إجمالي اللي لسه ما اتدفعش: 200 ج/);
});

test('student role: grades and homework are his own — no other student leaks in', () => {
  const { guide } = buildGuide();
  const s = sessionFor(STUDENT1);
  const grades = guide.handleCallback(s, 'stu:grades');
  assert.match(grades.text, /18\/20/);
  assert.match(grades.text, /9\/10/);
  assert.doesNotMatch(grades.text, /14\/20/); // مريم's grade
  assert.doesNotMatch(grades.text, /16\/20/); // يوسف's grade
  const hw = guide.handleCallback(s, 'stu:homework');
  assert.match(hw.text, /مراجعة قوانين نيوتن/);
  assert.match(hw.text, /✅ اتسلّم/);
  assert.doesNotMatch(hw.text, /حل مسائل القصور الذاتي/); // another group's homework
  for (const cap of ['stu:groups', 'stu:attendance', 'stu:grades', 'stu:payments', 'stu:homework']) {
    const r = guide.handleCallback(s, cap);
    assert.doesNotMatch(r.text, /مريم خالد/, cap);
  }
});

// ---------- guardian role ----------

test('guardian role: one child goes straight to that child\'s menu and data', () => {
  const { guide } = buildGuide();
  const s = sessionFor(GUARDIAN1);
  const m = guide.menu(s);
  assert.equal(m.intent, 'guardian_menu');
  assert.equal(s.childId, 's1');
  const att = guide.handleCallback(s, 'grd:attendance');
  assert.match(att.text, /حضور أحمد سمير/);
  assert.match(att.text, /حضر 2/);
});

test('guardian role: two children — picker first, then the picked child\'s data only', () => {
  const { guide } = buildGuide();
  const s = sessionFor(GUARDIAN2);
  const entry = guide.menu(s);
  assert.equal(entry.intent, 'guardian_pick_child');
  assert.ok(findButton(entry, 'grd:child:s4'));
  assert.ok(findButton(entry, 'grd:child:s5'));
  const picked = guide.handleCallback(s, 'grd:child:s4');
  assert.equal(picked.intent, 'guardian_child_set');
  assert.equal(s.childId, 's4');
  const grades = guide.handleCallback(s, 'grd:grades');
  assert.match(grades.text, /19\/20/); // سلمى's grade
  assert.doesNotMatch(grades.text, /16\/20/); // يوسف is NOT his child
  const pay = guide.handleCallback(s, 'grd:payments');
  assert.match(pay.text, /مسدد بالكامل/);
  // Switch to the other child: عمر owes 300.
  guide.handleCallback(s, 'grd:children');
  guide.handleCallback(s, 'grd:child:s5');
  const pay5 = guide.handleCallback(s, 'grd:payments');
  assert.match(pay5.text, /إجمالي اللي لسه ما اتدفعش: 300 ج/);
});

test('guardian isolation: a forged child tap is rejected and binds nothing', () => {
  const { guide } = buildGuide();
  const s = sessionFor(GUARDIAN2);
  guide.menu(s); // picker shown, nothing selected
  const forged = guide.handleCallback(s, 'grd:child:s3'); // يوسف — not his child
  assert.equal(forged.intent, 'guardian_child_rejected');
  assert.equal(s.childId, undefined);
  const after = guide.handleCallback(s, 'grd:attendance');
  assert.equal(after.intent, 'guardian_pick_child'); // still no child selected
  assert.doesNotMatch(after.text, /يوسف عادل/);
});

test('guardian isolation: forged tap AFTER a valid pick keeps the real child', () => {
  const { guide } = buildGuide();
  const s = sessionFor(GUARDIAN2);
  guide.handleCallback(s, 'grd:child:s4');
  const forged = guide.handleCallback(s, 'grd:child:s1');
  assert.equal(forged.intent, 'guardian_child_rejected');
  assert.equal(s.childId, 's4');
  const att = guide.handleCallback(s, 'grd:attendance');
  assert.match(att.text, /حضور سلمى حسن/);
});

// ---------- multi-role person ----------

test('multi-role: picker first, guardian entry works, role switch reaches the full teacher guide', () => {
  const { guide } = buildGuide();
  const s = sessionFor(TEACHER_MULTI);
  const m = guide.menu(s);
  assert.equal(m.intent, 'role_pick');
  assert.ok(findButton(m, 'role:teacher'));
  assert.ok(findButton(m, 'role:guardian'));

  const asGuardian = guide.handleCallback(s, 'role:guardian');
  assert.equal(asGuardian.intent, 'role_set');
  assert.equal(s.childId, 's3'); // his only child auto-selected

  const picker = guide.handleCallback(s, 'role:pick');
  assert.equal(picker.intent, 'role_pick');
  assert.equal(s.activeRole, undefined);

  const asTeacher = guide.handleCallback(s, 'role:teacher');
  assert.equal(asTeacher.intent, 'role_set');
  assert.ok(findButton(asTeacher, 'flow:add_student')); // teacher writes unlocked in teacher role
  assert.ok(findButton(asTeacher, 'cap:late_payers'));

  const rejected = guide.handleCallback(sessionFor(TEACHER_MULTI), 'role:student');
  assert.equal(rejected.intent, 'role_rejected');
});

test('multi-role: free text before picking a role returns the picker', () => {
  const { guide } = buildGuide();
  const s = sessionFor(TEACHER_MULTI);
  const r = guide.handleText(s, 'سلام عليكم');
  assert.equal(r.intent, 'role_pick');
});

// ---------- WhatsApp channel, all-roles mode ----------

const buildWa = () => {
  const data = new WritableDemoMisterData();
  const bot = new WhatsAppMisterBot({
    data, writes: data, today: DEMO_TODAY,
    directory: new DemoTeacherDirectory(), people: new DemoPeopleDirectory(),
  });
  return { bot, data };
};

test('whatsapp roles: a student number verifies into the STUDENT menu — no teacher data, no writes', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: STUDENT1.phone, text: 'سلام عليكم' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'stu:payments'));
  assert.equal(findButton(r, 'flow:add_student'), undefined);
  assert.equal(findButton(r, 'cap:late_payers'), undefined);
  const s = bot.sessionFor(STUDENT1.phone);
  assert.equal(s.activeRole, 'student');
  const pay = await bot.handle({ from: STUDENT1.phone, callbackData: 'stu:payments' });
  assert.match(pay.text, /مسدد بالكامل/);
  assert.doesNotMatch(pay.text, /مريم/);
});

test('whatsapp roles: a guardian verifies, picks a child by tap, and reads that child only', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: GUARDIAN2.phone, text: 'اهلا' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'grd:child:s4'));
  await bot.handle({ from: GUARDIAN2.phone, callbackData: 'grd:child:s5' });
  const pay = await bot.handle({ from: GUARDIAN2.phone, callbackData: 'grd:payments' });
  assert.match(pay.text, /عمر محمود/);
  assert.match(pay.text, /300 ج/);
});

test('whatsapp roles: the multi-role teacher gets the role picker, then teacher writes', async () => {
  const { bot } = buildWa();
  const r = await bot.handle({ from: DEMO_TEACHER.phone, text: 'سلام' });
  assert.equal(r.intent, 'identity_verified');
  assert.ok(findButton(r, 'role:teacher'));
  assert.ok(findButton(r, 'role:guardian'));
  const asTeacher = await bot.handle({ from: DEMO_TEACHER.phone, callbackData: 'role:teacher' });
  assert.equal(asTeacher.intent, 'role_set');
  assert.ok(findButton(asTeacher, 'flow:add_student'));
});

test('whatsapp roles: an unknown number still gets NOTHING in all-roles mode', async () => {
  const { bot } = buildWa();
  const ask = await bot.handle({ from: '201099999999', text: 'مين متأخر في الدفع؟' });
  assert.equal(ask.intent, 'identity_ask');
  assert.doesNotMatch(ask.text, /مريم|باقي|طالب/);
  assert.equal(ask.buttons, undefined);
});

// ---------- Telegram channel, all-roles mode ----------

const buildTg = () => {
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({
    data, writes: data, today: DEMO_TODAY,
    directory: new DemoTeacherDirectory(), people: new DemoPeopleDirectory(),
  });
  return { bot, data };
};
const TG_CHAT = 42;

test('telegram roles: a student contact card verifies into the student menu', () => {
  const { bot } = buildTg();
  const r = bot.handleContact(TG_CHAT, TG_CHAT, { phone_number: STUDENT3.phone, user_id: TG_CHAT });
  assert.equal(r.intent, 'identity_verified');
  assert.equal(r.keyboard, 'remove');
  assert.ok(findButton(r, 'stu:payments'));
  assert.equal(findButton(r, 'flow:add_student'), undefined);
  const pay = bot.handleCallback(TG_CHAT, 'stu:payments');
  assert.match(pay.text, /الباقي 200 ج/);
});

test('telegram roles: typed number still never verifies; forged card counts a failure', () => {
  const { bot } = buildTg();
  const typed = bot.handleText(TG_CHAT, STUDENT1.phone);
  assert.equal(typed.intent, 'identity_typed_number');
  assert.equal(bot.sessionFor(TG_CHAT).personId, undefined);
  const forged = bot.handleContact(TG_CHAT, TG_CHAT, { phone_number: STUDENT1.phone, user_id: 999 });
  assert.equal(forged.intent, 'identity_failed');
  assert.equal(bot.sessionFor(TG_CHAT).attempts, 1);
  assert.equal(bot.sessionFor(TG_CHAT).personId, undefined);
});

// ---------- plain demo data (no writes wrapper) also serves roles ----------

test('roles guide works on the read-only demo dataset too', () => {
  const guide = new MisterRolesGuide({ data: new DemoMisterData(), today: DEMO_TODAY, people: dir });
  const s = sessionFor(STUDENT3);
  const hw = guide.handleCallback(s, 'stu:homework');
  assert.match(hw.text, /حل مسائل القصور الذاتي/);
  assert.match(hw.text, /✅ اتسلّم/);
});
