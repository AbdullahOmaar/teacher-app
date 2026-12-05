import type { MisterData } from './data.ts';
import { btn, type BotReply } from '../core/interactive.ts';
import { viewStep, presentationForCount } from '../core/engine.ts';
import { normalize } from '../core/normalize.ts';
import { IntentClassifier, type IntentSpec } from '../core/intent.ts';

/**
 * Audience guide: the student and guardian sides of the Mister bot
 * (owner decision 2026-12-03 — the bot serves every role).
 *
 * Scoping is by construction, not by filtering after the fact:
 * - A student session is bound to ONE student id (from the verified phone
 *   profile). Student callbacks carry no student id at all — there is
 *   nothing a tap can point at outside the student's own record.
 * - A guardian session is bound to the verified children id list. Every
 *   per-child callback embeds a student id, and every handler re-validates
 *   it against that list before reading a single row. A forged tap for a
 *   student who is not the guardian's child gets a refusal with NO data —
 *   not even the student's name.
 * - Free text on this side NEVER reaches the teacher bot (which searches
 *   students by name across the whole dataset). Text only re-opens the
 *   role's own menu.
 *
 * Read-only: no write method is reachable from this guide.
 */

export interface AudienceSession {
  /** Guardian's currently selected child (menu context). */
  childId?: string;
}

export interface AudienceDeps {
  data: MisterData;
  /** ISO date (yyyy-mm-dd) the bot treats as "today". Defaults to the real today. */
  today?: string;
}

const DAY_NAMES = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];
const MENU_WORDS = ['القايمه', 'ابدا', 'الرئيسيه', 'menu'];
const FORBIDDEN = 'الطالب ده مش من أولادك المسجلين عندنا، فمقدرش أعرض بياناته.';

/**
 * Free-text intent registries for the audience side — declared data for
 * the shared probabilistic classifier (core/intent.ts). The intents map
 * 1:1 onto this guide's own answer builders, so a routed text question
 * can only ever reach the SAME scoped answers the buttons reach: the
 * student's own record, or the guardian's selected child. Text routing
 * adds understanding, never reach.
 */
const STUDENT_INTENTS: IntentSpec[] = [
  { name: 'attendance', label: 'حضوري', example: 'حضوري ايه؟', groups: [{ cues: ['حضور', 'حضوري', 'غياب', { text: 'غبت', weight: 0.95 }, { text: 'غايب', weight: 0.9 }, { text: 'حضر', weight: 0.85 }] }], boosters: ['كام', 'مره'] },
  { name: 'grades', label: 'درجاتي', example: 'درجاتي كام؟', groups: [{ cues: ['درجات', 'درجاتي', 'نتيجه', 'نتيجتي', { text: 'جبت كام', weight: 0.9 }, { text: 'تقدير', weight: 0.85 }] }] },
  { name: 'balance', label: 'اللي عليا', example: 'عليا كام؟', groups: [{ cues: ['فلوس', 'مصاريف', { text: 'مصاريفي', weight: 0.95 }, { text: 'عليا', weight: 0.9 }, { text: 'باقي', weight: 0.9 }, { text: 'حسابي', weight: 0.9 }, { text: 'مستحقات', weight: 0.85 }, { text: 'دفع', weight: 0.85 }] }] },
  { name: 'homework', label: 'واجباتي', example: 'واجباتي ايه؟', groups: [{ cues: ['واجب', 'واجبات', 'واجباتي', { text: 'تسليم', weight: 0.85 }, { text: 'سلمت', weight: 0.85 }] }] },
  {
    name: 'upcoming', label: 'حصصي الجاية', example: 'حصصي الجاية امتى؟',
    groups: [
      { cues: ['حصص', 'حصه', { text: 'جلسه', weight: 0.85 }] },
      { cues: ['الجايه', 'الجاي', { text: 'القادمه', weight: 0.9 }, { text: 'بكره', weight: 0.85 }] },
    ],
    suppresses: ['groups'],
  },
  { name: 'groups', label: 'مجموعتي', example: 'مجموعتي امتى؟', groups: [{ cues: ['مجموعه', 'مجموعتي', { text: 'مواعيدي', weight: 0.9 }, { text: 'جدولي', weight: 0.9 }, { text: 'حصصي', weight: 0.85 }] }], boosters: ['امتي'] },
  { name: 'daily', label: 'ملخصي اليوم', example: 'ملخصي اليوم', groups: [{ cues: ['ملخص', 'ملخصي', { text: 'يومي', weight: 0.85 }, { text: 'اخباري', weight: 0.85 }] }], boosters: ['اليوم', 'النهارده'] },
];

const GUARDIAN_INTENTS: IntentSpec[] = [
  { name: 'attendance', label: 'حضوره', example: 'حضور ابني ايه؟', groups: [{ cues: ['حضور', 'غياب', { text: 'غاب', weight: 0.95 }, { text: 'حضر', weight: 0.9 }] }], boosters: ['ابني', 'ابنتي'] },
  { name: 'grades', label: 'درجاته', example: 'درجات ابني كام؟', groups: [{ cues: ['درجات', { text: 'نتيجه', weight: 0.9 }] }], boosters: ['ابني', 'ابنتي'] },
  { name: 'balance', label: 'مدفوعاته', example: 'ابني عليه فلوس كام؟', groups: [{ cues: ['فلوس', 'مصاريف', { text: 'عليه', weight: 0.9 }, { text: 'باقي', weight: 0.9 }, { text: 'دفع', weight: 0.85 }] }], boosters: ['ابني', 'ابنتي'] },
  { name: 'homework', label: 'واجباته', example: 'واجبات ابني ايه؟', groups: [{ cues: ['واجب', 'واجبات', { text: 'تسليم', weight: 0.85 }] }], boosters: ['ابني', 'ابنتي'] },
  { name: 'groups', label: 'مجموعته', example: 'مجموعة ابني امتى؟', groups: [{ cues: ['مجموعه', { text: 'مواعيد', weight: 0.9 }, { text: 'جدول', weight: 0.9 }] }], boosters: ['ابني', 'ابنتي', 'امتي'] },
  { name: 'absence_alerts', label: 'تنبيهات الغياب', example: 'فيه تنبيهات غياب؟', groups: [{ cues: ['تنبيهات', 'تنبيه', { text: 'انذار', weight: 0.9 }] }], suppresses: ['attendance'] },
  { name: 'daily', label: 'ملخص ابني اليوم', example: 'ملخص ابني اليوم', groups: [{ cues: ['ملخص', { text: 'يومي', weight: 0.85 }] }], boosters: ['ابني', 'اليوم'] },
];

const studentClassifier = new IntentClassifier(STUDENT_INTENTS);
const guardianClassifier = new IntentClassifier(GUARDIAN_INTENTS);

export class AudienceGuide {
  private data: MisterData;
  private today: string;
  constructor(deps: AudienceDeps) {
    this.data = deps.data;
    this.today = deps.today ?? new Date().toISOString().slice(0, 10);
  }

  // ---------- shared answer builders (explicit student id, pre-validated) ----------

  private studentName(sid: string): string {
    return this.data.students().find((s) => s.id === sid)?.name ?? 'الطالب';
  }

  private groupsAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const st = this.data.students().find((s) => s.id === sid);
    const g = st ? this.data.groups().find((x) => x.id === st.groupId) : undefined;
    if (!st || !g) return { intent: 'groups', text: 'مفيش مجموعة مسجلة.' };
    const who = self ? 'مجموعتك' : `مجموعة ${st.name}`;
    return { intent: 'groups', text: `${who}: «${g.name}» — ${DAY_NAMES[g.day]} ${g.time}.` };
  }

  private attendanceAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const rows = this.data.attendance().filter((a) => a.studentId === sid).sort((a, b) => b.date.localeCompare(a.date));
    const name = this.studentName(sid);
    if (!rows.length) return { intent: 'attendance', text: self ? 'مفيش حضور مسجل ليك لسه.' : `${name}: مفيش حضور مسجل لسه.` };
    const label = { present: 'حضر', absent: 'غاب', late: 'اتأخر' } as const;
    const abs = rows.filter((x) => x.status === 'absent').length;
    const last = rows[0];
    const when = `آخر حصة يوم ${last.date.slice(8)}/${last.date.slice(5, 7)} ${label[last.status]}`;
    return {
      intent: 'attendance',
      text: self
        ? `حضورك: ${when}. غبت ${abs} من ${rows.length} حصص مسجلة.`
        : `${name}: ${when}. غاب ${abs} من ${rows.length} حصص مسجلة.`,
    };
  }

  private gradesAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const rows = this.data.grades().filter((g) => g.studentId === sid).sort((a, b) => b.date.localeCompare(a.date));
    const name = this.studentName(sid);
    if (!rows.length) return { intent: 'grades', text: self ? 'لسه مفيش درجات مسجلة ليك.' : `${name}: لسه مفيش درجات مسجلة.` };
    const lines = rows.map((g) => `• ${g.title}: ${g.score}/${g.max}`).join('\n');
    return { intent: 'grades', text: self ? `درجاتك:\n${lines}` : `درجات ${name}:\n${lines}` };
  }

  private balanceAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const rows = this.data.invoices().filter((i) => i.studentId === sid);
    const name = this.studentName(sid);
    const owed = rows.reduce((a, i) => a + Math.max(0, i.amount - i.paid), 0);
    if (owed <= 0) return { intent: 'balance', text: self ? 'إنت مسدد بالكامل ✅' : `${name}: مسدد بالكامل ✅` };
    const lines = rows.filter((i) => i.amount > i.paid)
      .map((i) => `• شهر ${i.month.slice(5)}: باقي ${i.amount - i.paid} ج (أصل ${i.amount} ج)`).join('\n');
    return { intent: 'balance', text: self ? `اللي عليك:\n${lines}\nالإجمالي الباقي: ${owed} ج.` : `${name} — اللي عليه:\n${lines}\nالإجمالي الباقي: ${owed} ج.` };
  }

  private homeworkAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const st = this.data.students().find((s) => s.id === sid);
    const name = this.studentName(sid);
    if (!st) return { intent: 'homework', text: 'مفيش واجبات مسجلة.' };
    const rows = this.data.homework().filter((h) => h.groupId === st.groupId).sort((a, b) => a.due.localeCompare(b.due));
    if (!rows.length) return { intent: 'homework', text: self ? 'مفيش واجبات على مجموعتك.' : `${name}: مفيش واجبات على مجموعته.` };
    const lines = rows.map((h) => {
      const sub = this.data.submissions().find((x) => x.homeworkId === h.id && x.studentId === sid);
      const done = sub?.status === 'submitted';
      return `• ${h.title} (التسليم ${h.due.slice(8)}/${h.due.slice(5, 7)}): ${done ? '✅ اتسلم' : '❌ لسه متسلمش'}`;
    }).join('\n');
    return { intent: 'homework', text: self ? `واجباتك:\n${lines}` : `واجبات ${name}:\n${lines}` };
  }

  private addDays(iso: string, days: number): string {
    const d = new Date(iso + 'T12:00:00Z');
    d.setUTCDate(d.getUTCDate() + days);
    return d.toISOString().slice(0, 10);
  }

  /** Next session of the student's group: today when the group meets today, else the coming occurrence. */
  private upcomingAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const st = this.data.students().find((s) => s.id === sid);
    const g = st ? this.data.groups().find((x) => x.id === st.groupId) : undefined;
    const name = this.studentName(sid);
    if (!st || !g) return { intent: 'upcoming', text: 'مفيش مجموعة مسجلة.' };
    const todayDow = new Date(this.today + 'T12:00:00Z').getUTCDay();
    const delta = (g.day - todayDow + 7) % 7;
    const extra = (this.data.extraSessions?.() ?? [])
      .filter((x) => x.groupId === g.id && x.date >= this.today)
      .sort((a, b) => a.date.localeCompare(b.date))[0];
    const regularDate = this.addDays(this.today, delta);
    if (extra && extra.date <= regularDate) {
      const when = extra.date === this.today ? 'النهارده' : `يوم ${extra.date.slice(8)}/${extra.date.slice(5, 7)}`;
      return { intent: 'upcoming', text: self ? `حصتك الجاية (إضافية): ${when} ${extra.time} في «${g.name}».` : `حصة ${name} الجاية (إضافية): ${when} ${extra.time} في «${g.name}».` };
    }
    const when = delta === 0 ? 'النهارده' : `${DAY_NAMES[g.day]} الجاي (${regularDate.slice(8)}/${regularDate.slice(5, 7)})`;
    return { intent: 'upcoming', text: self ? `حصتك الجاية: ${when} ${g.time} في «${g.name}».` : `حصة ${name} الجاية: ${when} ${g.time} في «${g.name}».` };
  }

  /** One-shot daily brief for one student (own record only). */
  private dailyAnswer(sid: string, self: boolean): { text: string; intent: string } {
    const name = this.studentName(sid);
    const st = this.data.students().find((s) => s.id === sid);
    const g = st ? this.data.groups().find((x) => x.id === st.groupId) : undefined;
    const lines: string[] = [];
    const todayDow = new Date(this.today + 'T12:00:00Z').getUTCDay();
    const extraToday = (this.data.extraSessions?.() ?? []).some((x) => x.groupId === st?.groupId && x.date === this.today);
    if (g && (g.day === todayDow || extraToday)) lines.push(`📅 ${self ? 'عندك' : 'عنده'} حصة النهارده في «${g.name}» ${g.time}${extraToday && g.day !== todayDow ? ' (إضافية)' : ''}`);
    else if (g) lines.push(`📅 مفيش حصة النهارده — ${self ? 'حصتك' : 'حصته'} الجاية ${DAY_NAMES[g.day]} ${g.time}`);
    const todayAtt = this.data.attendance().find((a) => a.studentId === sid && a.date === this.today);
    if (todayAtt) {
      const label = self
        ? { present: 'حضرت ✅', absent: 'غبت 🚫', late: 'اتأخرت ⏰' }
        : { present: 'حضر ✅', absent: 'غاب 🚫', late: 'اتأخر ⏰' };
      lines.push(`🗓️ حضور النهارده: ${label[todayAtt.status]}`);
    }
    if (st) {
      const soon = this.data.homework().filter((h) => h.groupId === st.groupId && h.due >= this.today && h.due <= this.addDays(this.today, 3));
      const missing = soon.filter((h) => {
        const sub = this.data.submissions().find((x) => x.homeworkId === h.id && x.studentId === sid);
        return sub?.status !== 'submitted';
      });
      if (missing.length) lines.push(`📝 واجبات تسليمها قريب ولسه متسلمتش: ${missing.map((h) => h.title).join('، ')}`);
    }
    const owed = this.data.invoices().filter((i) => i.studentId === sid).reduce((a, i) => a + Math.max(0, i.amount - i.paid), 0);
    lines.push(owed > 0 ? `💰 اللي ${self ? 'عليك' : 'عليه'}: ${owed} ج` : '💰 مسدد بالكامل ✅');
    return { intent: 'daily', text: (self ? 'ملخصك اليوم:\n' : `ملخص ${name} اليوم:\n`) + lines.join('\n') };
  }

  /** Absence alerts across the guardian's OWN children only. */
  private absenceAlertsAnswer(childrenIds: string[]): { text: string; intent: string } {
    const lines: string[] = [];
    for (const sid of childrenIds) {
      const rows = this.data.attendance().filter((a) => a.studentId === sid).sort((a, b) => b.date.localeCompare(a.date));
      const name = this.studentName(sid);
      const todayRow = rows.find((a) => a.date === this.today);
      if (todayRow?.status === 'absent') lines.push(`🚫 ${name}: غاب النهارده`);
      else if (todayRow?.status === 'late') lines.push(`⏰ ${name}: اتأخر النهارده`);
      const abs = rows.filter((a) => a.status === 'absent').length;
      if (!todayRow && abs > 0) lines.push(`🚫 ${name}: آخر غياب كان يوم ${rows.find((a) => a.status === 'absent')!.date.slice(8)}/${rows.find((a) => a.status === 'absent')!.date.slice(5, 7)} (إجمالي ${abs} غياب)`);
    }
    return { intent: 'absence_alerts', text: lines.length ? 'تنبيهات الغياب:\n' + lines.join('\n') : 'مفيش تنبيهات غياب — أولادك حاضرين وملتزمين ✅' };
  }

  private withHome(r: { text: string; intent: string }, homeData: string): BotReply {
    return { ...r, buttons: [[btn('🏠 القائمة', homeData)]], presentation: 'buttons' };
  }

  // ---------- student side ----------

  studentMenu(studentId: string): BotReply {
    const name = this.studentName(studentId);
    const buttons = [
      [btn('📚 مجموعتي ومواعيدي', 'stu:groups')],
      [btn('🗓️ حضوري وغيابي', 'stu:attendance'), btn('🏅 درجاتي', 'stu:grades')],
      [btn('💰 اللي عليّا دفع', 'stu:balance'), btn('📝 واجباتي', 'stu:homework')],
      [btn('⏭️ حصتي الجاية', 'stu:upcoming'), btn('📋 ملخصي اليوم', 'stu:daily')],
    ];
    return {
      intent: 'menu',
      text: `أهلاً يا ${name}! دي بياناتك — اختار من الأزرار:`,
      buttons,
      presentation: presentationForCount(buttons.flat().length),
    };
  }

  handleStudentCallback(studentId: string, data: string): BotReply {
    switch (data) {
      case 'stu:groups': return this.withHome(this.groupsAnswer(studentId, true), 'menu');
      case 'stu:attendance': return this.withHome(this.attendanceAnswer(studentId, true), 'menu');
      case 'stu:grades': return this.withHome(this.gradesAnswer(studentId, true), 'menu');
      case 'stu:balance': return this.withHome(this.balanceAnswer(studentId, true), 'menu');
      case 'stu:homework': return this.withHome(this.homeworkAnswer(studentId, true), 'menu');
      case 'stu:upcoming': return this.withHome(this.upcomingAnswer(studentId, true), 'menu');
      case 'stu:daily': return this.withHome(this.dailyAnswer(studentId, true), 'menu');
      default: return this.studentMenu(studentId);
    }
  }

  // ---------- guardian side ----------

  /** Guardian entry point: picker when >1 child, the child's menu when exactly one. */
  guardianHome(session: AudienceSession, childrenIds: string[]): BotReply {
    if (childrenIds.length === 1) return this.childMenu(session, childrenIds[0]);
    return this.childPicker(childrenIds);
  }

  private childPicker(childrenIds: string[]): BotReply {
    const view = viewStep({
      prompt: 'أهلاً بيك! اختار ابن/بنتك عشان تشوف بياناته:',
      options: childrenIds.map((sid) => ({ label: this.studentName(sid), data: `child:${sid}` })),
      columns: 1,
    });
    return { intent: 'pick_child', text: view.text, buttons: view.buttons, presentation: view.presentation };
  }

  private childMenu(session: AudienceSession, sid: string): BotReply {
    session.childId = sid;
    const name = this.studentName(sid);
    const buttons = [
      [btn('🗓️ حضوره', `grd:att:${sid}`), btn('🏅 درجاته', `grd:grades:${sid}`)],
      [btn('💰 مدفوعاته', `grd:balance:${sid}`), btn('📝 واجباته', `grd:homework:${sid}`)],
      [btn('📚 مجموعته ومواعيدها', `grd:groups:${sid}`), btn('⏭️ حصته الجاية', `grd:upcoming:${sid}`)],
      [btn('🚨 تنبيهات الغياب', 'grd:alerts'), btn('📋 ملخصه اليوم', `grd:daily:${sid}`)],
    ];
    return {
      intent: 'child_menu',
      text: `بيانات ${name} — اختار من الأزرار:`,
      buttons,
      presentation: presentationForCount(buttons.flat().length),
    };
  }

  handleGuardianCallback(session: AudienceSession, childrenIds: string[], data: string): BotReply {
    if (data === 'grd:children') return this.childPicker(childrenIds);
    if (data === 'grd:alerts') {
      // Alerts span the guardian's own children only — the bound list itself is the scope.
      const r = this.absenceAlertsAnswer(childrenIds);
      return { ...r, buttons: [[btn('🏠 القائمة', 'menu')]], presentation: 'buttons' };
    }
    if (data.startsWith('child:')) {
      const sid = data.slice('child:'.length);
      if (!childrenIds.includes(sid)) return { intent: 'forbidden', text: FORBIDDEN };
      return this.childMenu(session, sid);
    }
    const m = /^grd:(att|grades|balance|homework|groups|upcoming|daily):(.+)$/.exec(data);
    if (m) {
      const sid = m[2];
      // The isolation rule: membership is re-validated before ANY row is read.
      if (!childrenIds.includes(sid)) return { intent: 'forbidden', text: FORBIDDEN };
      session.childId = sid;
      const back: BotReply['buttons'] = [[btn('🏠 قائمة الابن', `child:${sid}`)]];
      const wrap = (r: { text: string; intent: string }): BotReply => ({ ...r, buttons: back, presentation: 'buttons' });
      switch (m[1]) {
        case 'att': return wrap(this.attendanceAnswer(sid, false));
        case 'grades': return wrap(this.gradesAnswer(sid, false));
        case 'balance': return wrap(this.balanceAnswer(sid, false));
        case 'homework': return wrap(this.homeworkAnswer(sid, false));
        case 'groups': return wrap(this.groupsAnswer(sid, false));
        case 'upcoming': return wrap(this.upcomingAnswer(sid, false));
        case 'daily': return wrap(this.dailyAnswer(sid, false));
      }
    }
    return this.guardianHome(session, childrenIds);
  }

  // ---------- text (student/guardian): routed, but only ever to own data ----------
  //
  // Free text is classified by the role's declared registry and routed to
  // the same scoped answer builders the buttons use. It NEVER searches
  // the dataset by name (that is the teacher side's privilege): a student
  // asking about «درجات مريم» gets his OWN grades, because the classifier
  // picks an intent and the builder reads the bound student id — the name
  // in the text is not a lookup key anywhere on this side.

  handleStudentText(studentId: string, rawText: string): BotReply {
    const n = normalize(rawText.trim());
    if (!rawText.trim() || MENU_WORDS.includes(n)) return this.studentMenu(studentId);
    const c = studentClassifier.classify(rawText);
    if (c.kind === 'route') {
      switch (c.name) {
        case 'attendance': return this.withHome(this.attendanceAnswer(studentId, true), 'menu');
        case 'grades': return this.withHome(this.gradesAnswer(studentId, true), 'menu');
        case 'balance': return this.withHome(this.balanceAnswer(studentId, true), 'menu');
        case 'homework': return this.withHome(this.homeworkAnswer(studentId, true), 'menu');
        case 'groups': return this.withHome(this.groupsAnswer(studentId, true), 'menu');
        case 'upcoming': return this.withHome(this.upcomingAnswer(studentId, true), 'menu');
        case 'daily': return this.withHome(this.dailyAnswer(studentId, true), 'menu');
      }
    }
    const menu = this.studentMenu(studentId);
    return { ...menu, intent: 'fallback', text: 'أنا أقدر أوريك بياناتك إنت بس، من الأزرار دي 👇' };
  }

  handleGuardianText(session: AudienceSession, childrenIds: string[], rawText: string): BotReply {
    const n = normalize(rawText.trim());
    if (!rawText.trim() || MENU_WORDS.includes(n)) return this.guardianHome(session, childrenIds);
    const c = guardianClassifier.classify(rawText);
    if (c.kind === 'route' && c.name === 'absence_alerts') {
      const r = this.absenceAlertsAnswer(childrenIds);
      return { ...r, buttons: [[btn('🏠 القائمة', 'menu')]], presentation: 'buttons' };
    }
    // Per-child questions need a child context: the selected child, or
    // the only child. With several children and no selection, ask first.
    const sid = session.childId && childrenIds.includes(session.childId)
      ? session.childId
      : childrenIds.length === 1 ? childrenIds[0] : undefined;
    if (c.kind === 'route' && sid) {
      const back: BotReply['buttons'] = [[btn('🏠 قائمة الابن', `child:${sid}`)]];
      const wrap = (r: { text: string; intent: string }): BotReply => ({ ...r, buttons: back, presentation: 'buttons' });
      switch (c.name) {
        case 'attendance': return wrap(this.attendanceAnswer(sid, false));
        case 'grades': return wrap(this.gradesAnswer(sid, false));
        case 'balance': return wrap(this.balanceAnswer(sid, false));
        case 'homework': return wrap(this.homeworkAnswer(sid, false));
        case 'groups': return wrap(this.groupsAnswer(sid, false));
        case 'daily': return wrap(this.dailyAnswer(sid, false));
      }
    }
    if (c.kind === 'route' && !sid) return this.childPicker(childrenIds);
    const home = this.guardianHome(session, childrenIds);
    return { ...home, intent: 'fallback', text: 'أنا أقدر أوريك بيانات أولادك بس، من الأزرار دي 👇' };
  }
}
