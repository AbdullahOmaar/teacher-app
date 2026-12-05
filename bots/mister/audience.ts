import type { MisterData } from './data.ts';
import { btn, type BotReply } from '../core/interactive.ts';
import { viewStep, presentationForCount } from '../core/engine.ts';
import { normalize } from '../core/normalize.ts';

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
}

const DAY_NAMES = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];
const MENU_WORDS = ['القايمه', 'ابدا', 'الرئيسيه', 'menu'];
const FORBIDDEN = 'الطالب ده مش من أولادك المسجلين عندنا، فمقدرش أعرض بياناته.';

export class AudienceGuide {
  private data: MisterData;
  constructor(deps: AudienceDeps) { this.data = deps.data; }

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
      [btn('📚 مجموعته ومواعيدها', `grd:groups:${sid}`)],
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
    if (data.startsWith('child:')) {
      const sid = data.slice('child:'.length);
      if (!childrenIds.includes(sid)) return { intent: 'forbidden', text: FORBIDDEN };
      return this.childMenu(session, sid);
    }
    const m = /^grd:(att|grades|balance|homework|groups):(.+)$/.exec(data);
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
      }
    }
    return this.guardianHome(session, childrenIds);
  }

  // ---------- text (student/guardian): menu only, never a dataset search ----------

  handleStudentText(studentId: string, rawText: string): BotReply {
    const n = normalize(rawText.trim());
    if (!rawText.trim() || MENU_WORDS.includes(n)) return this.studentMenu(studentId);
    const menu = this.studentMenu(studentId);
    return { ...menu, intent: 'fallback', text: 'أنا أقدر أوريك بياناتك إنت بس، من الأزرار دي 👇' };
  }

  handleGuardianText(session: AudienceSession, childrenIds: string[], rawText: string): BotReply {
    const n = normalize(rawText.trim());
    if (!rawText.trim() || MENU_WORDS.includes(n)) return this.guardianHome(session, childrenIds);
    const home = this.guardianHome(session, childrenIds);
    return { ...home, intent: 'fallback', text: 'أنا أقدر أوريك بيانات أولادك بس، من الأزرار دي 👇' };
  }
}
