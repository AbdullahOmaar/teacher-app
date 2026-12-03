import { MisterGuide, DAY_NAMES, type GuideSession } from './guide.ts';
import { extrasOf, type MisterData, type Student } from './data.ts';
import type { MisterWrites } from './writes.ts';
import { ROLE_LABELS, type PeopleDirectory, type Person, type Role, type RoleSessionFields } from './people.ts';
import { btn, flatButtons, type BotReply } from '../core/interactive.ts';
import { presentationForCount } from '../core/engine.ts';
import { normalize } from '../core/normalize.ts';

/**
 * Role-aware guide: one verified person, several possible roles.
 *
 * After phone verification (whatsapp/identity.ts + mister/people.ts) the
 * session holds a PERSON, not just a teacher. This guide routes by the
 * active role:
 *
 * - teacher: delegates to the full MisterGuide (reads + writes) unchanged.
 * - student: read-only views of the student's OWN record — groups/schedule,
 *   attendance, grades, what they owe, homework. The student id comes from
 *   the verified person's directory record, never from anything typed or
 *   tapped, so there is no way to ask for someone else's data.
 * - guardian: read-only views of the guardian's OWN children. The child is
 *   picked from buttons built from the directory record's childrenIds, and
 *   every answer is computed for the session's selected child only — a
 *   forged callback naming another student is rejected and changes nothing.
 *
 * A person with several roles picks the entry role with a button and can
 * switch at any time («بدّل الدور»). Free text stays names-only territory:
 * students/guardians navigate by buttons, exactly like the teacher flows.
 */

export interface RolesGuideSession extends GuideSession, RoleSessionFields {}

export interface RolesGuideDeps {
  data: MisterData;
  today: string;
  writes?: MisterWrites;
  people: PeopleDirectory;
}

const SWITCH_WORDS = ['بدل الدور', 'غير الدور', 'تغيير الدور', 'الادوار', 'الأدوار'];
const STATUS_LABEL = { present: 'حضر', absent: 'غاب', late: 'اتأخر' } as const;

export class MisterRolesGuide {
  private teacherGuide: MisterGuide;
  private data: MisterData;
  private people: PeopleDirectory;

  constructor(deps: RolesGuideDeps) {
    this.teacherGuide = new MisterGuide({ data: deps.data, today: deps.today, writes: deps.writes, writesEnabled: true });
    this.data = deps.data;
    this.people = deps.people;
  }

  private person(session: RolesGuideSession): Person | undefined {
    return session.personId ? this.people.findById(session.personId) : undefined;
  }

  private multiRole(session: RolesGuideSession): boolean {
    return (session.roles?.length ?? 0) > 1;
  }

  private switchRow(session: RolesGuideSession) {
    return this.multiRole(session) ? [[btn('🔄 بدّل الدور', 'role:pick')]] : [];
  }

  private withHome(r: BotReply, session: RolesGuideSession): BotReply {
    return { ...r, buttons: [[btn('🏠 القائمة', 'menu')], ...this.switchRow(session)], presentation: 'buttons' };
  }

  // ---------- entry points ----------

  /** Main menu for the session's active role (or the role picker). */
  menu(session: RolesGuideSession): BotReply {
    switch (session.activeRole) {
      case 'teacher': {
        const m = this.teacherGuide.menu();
        if (!this.multiRole(session)) return m;
        const buttons = [...(m.buttons ?? []), ...this.switchRow(session)];
        return { ...m, buttons, presentation: presentationForCount(flatButtons({ ...m, buttons }).length) };
      }
      case 'student': return this.studentMenu(session);
      case 'guardian': return this.guardianEntry(session);
      default: return this.rolePicker(session);
    }
  }

  rolePicker(session: RolesGuideSession, note?: string): BotReply {
    const roles = session.roles ?? [];
    const buttons = roles.map((r) => [btn(ROLE_LABELS[r], `role:${r}`)]);
    return {
      intent: 'role_pick',
      text: `${note ? note + '\n' : ''}أهلاً ${session.personName ?? ''}! حسابك له أكتر من دور — اختار تدخل بأنهي دور:`,
      buttons,
      presentation: presentationForCount(buttons.flat().length),
    };
  }

  handleText(session: RolesGuideSession, rawText: string): BotReply {
    if (!session.activeRole) return this.rolePicker(session);
    if (SWITCH_WORDS.includes(normalize(rawText))) return this.pickRole(session);
    if (session.activeRole === 'teacher') return this.teacherGuide.handleText(session, rawText);
    // Students and guardians navigate by buttons (owner's rule).
    const m = this.menu(session);
    return { ...m, text: `اختار من الأزرار 👇\n${m.text}` };
  }

  handleCallback(session: RolesGuideSession, data: string): BotReply {
    if (data === 'role:pick') return this.pickRole(session);
    if (data.startsWith('role:')) return this.setRole(session, data.slice('role:'.length));
    if (!session.activeRole) return this.rolePicker(session, 'اختار دورك الأول:');

    switch (session.activeRole) {
      case 'teacher':
        if (data === 'menu') return this.menu(session);
        return this.teacherGuide.handleCallback(session, data);
      case 'student': return this.studentCallback(session, data);
      case 'guardian': return this.guardianCallback(session, data);
    }
  }

  private pickRole(session: RolesGuideSession): BotReply {
    session.activeRole = undefined;
    session.childId = undefined;
    session.flow = undefined;
    return this.rolePicker(session);
  }

  private setRole(session: RolesGuideSession, raw: string): BotReply {
    const role = raw as Role;
    if (!session.roles?.includes(role)) {
      return { ...this.rolePicker(session), intent: 'role_rejected', text: 'الدور ده مش متاح لحسابك.\n' + this.rolePicker(session).text };
    }
    session.activeRole = role;
    session.childId = undefined;
    session.flow = undefined;
    const m = this.menu(session);
    return { ...m, intent: 'role_set', text: `تمام، إنت داخل دلوقتي كـ${ROLE_LABELS[role]}.\n${m.text}` };
  }

  // ---------- student role (own record only) ----------

  private studentRecord(session: RolesGuideSession): Student | undefined {
    const p = this.person(session);
    return p?.studentId ? this.data.students().find((s) => s.id === p.studentId) : undefined;
  }

  private studentMenu(session: RolesGuideSession): BotReply {
    const buttons = [
      [btn('📚 مجموعتي ومواعيدي', 'stu:groups'), btn('🗓️ حضوري وغيابي', 'stu:attendance')],
      [btn('🏆 درجاتي', 'stu:grades'), btn('💰 اللي عليّا', 'stu:payments')],
      [btn('📝 واجباتي', 'stu:homework')],
      ...this.switchRow(session),
    ];
    return {
      intent: 'student_menu',
      text: `أهلاً ${session.personName ?? ''} 👋\nدي بياناتك إنت بس. اختار من الأزرار:`,
      buttons,
      presentation: presentationForCount(buttons.flat().length),
    };
  }

  private studentCallback(session: RolesGuideSession, data: string): BotReply {
    if (data === 'menu') return this.studentMenu(session);
    const me = this.studentRecord(session);
    if (!me) return { intent: 'student_unlinked', text: 'حسابك مش مربوط بسجل طالب في مستر. كلّم إدارة مستر لو ده غلط.' };
    switch (data) {
      case 'stu:groups': return this.withHome({ intent: 'student_groups', text: this.myGroupText(me) }, session);
      case 'stu:attendance': return this.withHome({ intent: 'student_attendance', text: this.attendanceText(me, 'حضورك وغيابك') }, session);
      case 'stu:grades': return this.withHome({ intent: 'student_grades', text: this.gradesText(me, 'درجاتك') }, session);
      case 'stu:payments': return this.withHome({ intent: 'student_payments', text: this.paymentsText(me, 'اللي عليك') }, session);
      case 'stu:homework': return this.withHome({ intent: 'student_homework', text: this.homeworkText(me, 'واجباتك') }, session);
      default: return this.studentMenu(session);
    }
  }

  private myGroupText(me: Student): string {
    const g = this.data.groups().find((x) => x.id === me.groupId);
    if (!g) return 'إنت مش مسجل في مجموعة دلوقتي.';
    const mates = this.data.students().filter((s) => s.groupId === g.id).length;
    return `مجموعتك: «${g.name}»\nالميعاد: ${DAY_NAMES[g.day]} ${g.time}\nعدد طلاب المجموعة: ${mates} طالب.`;
  }

  // ---------- guardian role (own children only) ----------

  private childrenOf(session: RolesGuideSession): Student[] {
    const p = this.person(session);
    const ids = p?.childrenIds ?? [];
    return ids
      .map((id) => this.data.students().find((s) => s.id === id))
      .filter((s): s is Student => s !== undefined);
  }

  private guardianEntry(session: RolesGuideSession): BotReply {
    const children = this.childrenOf(session);
    if (!children.length) return { intent: 'guardian_unlinked', text: 'حسابك مش مربوط بأي طالب في مستر. كلّم إدارة مستر لو ده غلط.' };
    const current = children.find((c) => c.id === session.childId);
    if (current) return this.childMenu(session, current);
    if (children.length === 1) {
      session.childId = children[0].id;
      return this.childMenu(session, children[0]);
    }
    return this.childPicker(session, children);
  }

  private childPicker(session: RolesGuideSession, children: Student[], note?: string): BotReply {
    const buttons = [
      ...children.map((c) => [btn(`👦 ${c.name}`, `grd:child:${c.id}`)]),
      ...this.switchRow(session),
    ];
    return {
      intent: 'guardian_pick_child',
      text: `${note ? note + '\n' : ''}اختار الابن اللي عايز تتابع بياناته:`,
      buttons,
      presentation: presentationForCount(buttons.flat().length),
    };
  }

  private childMenu(session: RolesGuideSession, child: Student): BotReply {
    const buttons = [
      [btn('🗓️ حضوره وغيابه', 'grd:attendance'), btn('🏆 درجاته', 'grd:grades')],
      [btn('💰 مدفوعاته', 'grd:payments'), btn('📝 واجباته', 'grd:homework')],
    ];
    if (this.childrenOf(session).length > 1) buttons.push([btn('👨‍👧 بدّل الابن', 'grd:children')]);
    buttons.push(...this.switchRow(session));
    const g = this.data.groups().find((x) => x.id === child.groupId);
    return {
      intent: 'guardian_menu',
      text: `بيانات ${child.name}${g ? ` — «${g.name}»` : ''}:\nاختار من الأزرار:`,
      buttons,
      presentation: presentationForCount(buttons.flat().length),
    };
  }

  private guardianCallback(session: RolesGuideSession, data: string): BotReply {
    const children = this.childrenOf(session);
    if (data === 'grd:children') {
      session.childId = undefined;
      return children.length ? this.childPicker(session, children) : this.guardianEntry(session);
    }
    if (data.startsWith('grd:child:')) {
      const id = data.slice('grd:child:'.length);
      const child = children.find((c) => c.id === id);
      if (!child) {
        // Forged or stale tap: never binds, never leaks, selection unchanged.
        const note = 'الطالب ده مش من أولادك المسجلين عندنا.';
        const current = children.find((c) => c.id === session.childId);
        return current
          ? { ...this.childMenu(session, current), intent: 'guardian_child_rejected', text: `${note}\n${this.childMenu(session, current).text}` }
          : { ...this.childPicker(session, children, note), intent: 'guardian_child_rejected' };
      }
      session.childId = child.id;
      const m = this.childMenu(session, child);
      return { ...m, intent: 'guardian_child_set' };
    }
    if (data === 'menu') return this.guardianEntry(session);
    const child = children.find((c) => c.id === session.childId);
    if (!child) return this.guardianEntry(session);
    switch (data) {
      case 'grd:attendance': return this.withHome({ intent: 'guardian_attendance', text: this.attendanceText(child, `حضور ${child.name} وغيابه`) }, session);
      case 'grd:grades': return this.withHome({ intent: 'guardian_grades', text: this.gradesText(child, `درجات ${child.name}`) }, session);
      case 'grd:payments': return this.withHome({ intent: 'guardian_payments', text: this.paymentsText(child, `مدفوعات ${child.name}`) }, session);
      case 'grd:homework': return this.withHome({ intent: 'guardian_homework', text: this.homeworkText(child, `واجبات ${child.name}`) }, session);
      default: return this.childMenu(session, child);
    }
  }

  // ---------- shared per-student answers ----------

  private fmtDate(iso: string): string {
    return `${iso.slice(8)}/${iso.slice(5, 7)}`;
  }

  private attendanceText(s: Student, title: string): string {
    const rows = this.data.attendance().filter((a) => a.studentId === s.id).sort((a, b) => b.date.localeCompare(a.date));
    if (!rows.length) return `${title}: لسه مفيش حضور مسجل.`;
    const count = (st: string) => rows.filter((x) => x.status === st).length;
    const lines = rows.slice(0, 6).map((a) => `• ${this.fmtDate(a.date)}: ${STATUS_LABEL[a.status]}`).join('\n');
    return `${title} (آخر ${Math.min(6, rows.length)} حصص):\n${lines}\nالإجمالي: حضر ${count('present')} · غاب ${count('absent')} · اتأخر ${count('late')} من ${rows.length} حصص مسجلة.`;
  }

  private gradesText(s: Student, title: string): string {
    const ex = extrasOf(this.data);
    if (!ex) return `${title}: الدرجات هتظهر هنا أول ما تتسجل في مستر.`;
    const rows = ex.grades().filter((g) => g.studentId === s.id).sort((a, b) => b.date.localeCompare(a.date));
    if (!rows.length) return `${title}: لسه مفيش درجات مسجلة.`;
    return `${title}:\n` + rows.map((g) => `• ${g.title}: ${g.score}/${g.max} (${this.fmtDate(g.date)})`).join('\n');
  }

  private paymentsText(s: Student, title: string): string {
    const rows = this.data.invoices().filter((i) => i.studentId === s.id).sort((a, b) => a.month.localeCompare(b.month));
    if (!rows.length) return `${title}: مفيش فواتير مسجلة.`;
    const owed = rows.reduce((a, i) => a + Math.max(0, i.amount - i.paid), 0);
    const lines = rows.map((i) => `• شهر ${i.month}: المطلوب ${i.amount} ج — اتدفع ${i.paid} ج — الباقي ${Math.max(0, i.amount - i.paid)} ج`).join('\n');
    return `${title}:\n${lines}\n${owed > 0 ? `إجمالي اللي لسه ما اتدفعش: ${owed} ج.` : 'مسدد بالكامل ✅'}`;
  }

  private homeworkText(s: Student, title: string): string {
    const ex = extrasOf(this.data);
    if (!ex) return `${title}: الواجبات هتظهر هنا أول ما تتسجل في مستر.`;
    const rows = ex.homework().filter((h) => h.groupId === s.groupId).sort((a, b) => b.due.localeCompare(a.due));
    if (!rows.length) return `${title}: مفيش واجبات مسجلة للمجموعة دلوقتي.`;
    const subs = ex.homeworkSubmissions();
    return `${title}:\n` + rows.map((h) => {
      const sub = subs.find((x) => x.homeworkId === h.id && x.studentId === s.id);
      return `• ${h.title} — آخر ميعاد ${this.fmtDate(h.due)}: ${sub?.submitted ? '✅ اتسلّم' : '⏳ لسه ما اتسلّمش'}`;
    }).join('\n');
  }
}
