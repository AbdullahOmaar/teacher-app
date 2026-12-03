import { IntentMatcher, type IntentRule } from '../core/intent.ts';
import { normalize, tokens, tokenMatches } from '../core/normalize.ts';
import type { MisterData, Student, Group } from './data.ts';

const DAYS = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];

const RULES: IntentRule[] = [
  { name: 'greet', phrases: ['سلام عليكم', 'اهلا', 'مرحبا', 'ازيك', 'صباح الخير', 'مساء الخير'] },
  { name: 'thanks', phrases: ['شكرا', 'تسلم', 'متشكر'] },
  { name: 'write_request', phrases: ['سجل', 'غير', 'عدل', 'امسح', 'احذف', 'ضيف', 'اضف', 'حول'] },
  { name: 'late_payers', phrases: ['متاخر', 'متأخرين', 'مدفعش', 'مدفعوش', 'لسه مدفع', 'مديون', 'متاخرين', 'مستحقات', 'عليه فلوس', 'عليهم فلوس'] },
  { name: 'student_balance', phrases: ['باقي', 'دفع', 'دفعت', 'دفعه', 'مصاريف', 'فلوس', 'حسابه', 'رصيد'] },
  { name: 'absent_today', phrases: ['غايب النهارده', 'غاب النهارده', 'غيابات النهارده', 'مين غاب', 'مين غايب'] },
  { name: 'student_attendance', phrases: ['حضور', 'حضر', 'غاب', 'غايب', 'غياب', 'حضوره'] },
  { name: 'schedule_today', phrases: ['حصص النهارده', 'جدول النهارده', 'عندي النهارده', 'عندي ايه النهارده', 'عندي حصص', 'النهارده حصه'] },
  { name: 'schedule', phrases: ['جدول', 'مواعيد', 'ميعاد', 'حصص', 'الحصه الجايه', 'امتي'] },
  { name: 'count', phrases: ['عدد', 'كام طالب', 'كام طلاب', 'كام طالبه', 'اجمالي'] },
  { name: 'capacity', phrases: ['اماكن', 'مكان فاضي', 'فاضل', 'سعه', 'امتلا'] },
];

export interface MisterDeps { data: MisterData; today: string }

export class MisterBot {
  private matcher = new IntentMatcher(RULES);
  private data: MisterData;
  private today: string;
  constructor(deps: MisterDeps) { this.data = deps.data; this.today = deps.today; }

  private dayOfWeek(): number { return new Date(this.today + 'T12:00:00Z').getUTCDay(); }

  private findStudent(text: string): Student | { ambiguous: Student[] } | undefined {
    const toks = tokens(text);
    const scored = this.data.students().map((s) => {
      const parts = normalize(s.name).split(' ');
      const hits = parts.filter((p) => toks.some((t) => tokenMatches(t, p))).length;
      return { s, hits };
    }).filter((x) => x.hits > 0);
    if (!scored.length) return undefined;
    const max = Math.max(...scored.map((x) => x.hits));
    const top = scored.filter((x) => x.hits === max).map((x) => x.s);
    return top.length === 1 ? top[0] : { ambiguous: top };
  }
  private findGroup(text: string): Group | undefined {
    const n = normalize(text);
    return this.data.groups().find((g) => {
      const key = normalize(g.name).split(' ')[0];
      return n.split(' ').some((t) => tokenMatches(t, key)) && /ثانوي|اولي|تانيه|تالته|اولى/.test(n);
    });
  }
  private groupOf(s: Student) { return this.data.groups().find((g) => g.id === s.groupId); }
  private owed(sid: string): number {
    return this.data.invoices().filter((i) => i.studentId === sid).reduce((a, i) => a + Math.max(0, i.amount - i.paid), 0);
  }

  reply(text: string): { text: string; intent: string } {
    const WRITE_VERBS = ['سجل', 'غير', 'عدل', 'امسح', 'احذف', 'ضيف', 'اضف', 'حول', 'الغي'];
    const first = tokens(text)[0];
    const intent = first && WRITE_VERBS.some((v) => tokenMatches(first, v)) ? 'write_request' : this.matcher.match(text)?.name;
    const found = this.findStudent(text);
    const r = (i: string, t: string) => ({ intent: i, text: t });

    if (intent === 'write_request')
      return r('write_request', 'أنا بقرا بس: مقدرش أسجل أو أعدل بيانات من هنا. استخدم شاشات التطبيق نفسها للتعديل.');
    if (intent === 'greet') return r('greet', 'أهلاً يا مستر! اسألني عن المتأخرين في الدفع، حضور طالب، الجدول، أو عدد الطلاب.');
    if (intent === 'thanks') return r('thanks', 'العفو!');

    if (intent === 'late_payers') {
      const due = this.data.invoices().filter((i) => i.due <= this.today && i.amount > i.paid);
      if (!due.length) return r('late_payers', 'مفيش حد متأخر في الدفع دلوقتي.');
      const names = new Map(this.data.students().map((s) => [s.id, s.name]));
      const lines = due.map((i) => `• ${names.get(i.studentId)}: باقي ${i.amount - i.paid} ج`).join('\n');
      const total = due.reduce((a, i) => a + i.amount - i.paid, 0);
      return r('late_payers', `المتأخرين في الدفع (${due.length}):\n${lines}\nالإجمالي: ${total} ج.`);
    }
    if (intent === 'absent_today') {
      const abs = this.data.attendance().filter((a) => a.date === this.today && a.status === 'absent');
      if (!abs.length) return r(intent, 'مفيش غياب مسجل النهارده.');
      const names = new Map(this.data.students().map((s) => [s.id, s.name]));
      return r(intent, 'غايبين النهارده: ' + abs.map((a) => names.get(a.studentId)).join('، ') + '.');
    }
    if (found && 'ambiguous' in found)
      return r('ambiguous', 'في أكتر من طالب بالاسم ده: ' + found.ambiguous.map((s) => s.name).join('، ') + '. اكتب الاسم كامل.');

    if (found && (intent === 'student_balance' || intent === 'late_payers')) {
      const o = this.owed(found.id);
      return r('student_balance', o > 0 ? `${found.name}: باقي عليه ${o} ج.` : `${found.name}: مسدد بالكامل.`);
    }
    if (found && (intent === 'student_attendance' || !intent)) {
      const rows = this.data.attendance().filter((a) => a.studentId === found.id).sort((a, b) => b.date.localeCompare(a.date));
      if (!rows.length) return r('student_attendance', `${found.name}: مفيش حضور مسجل.`);
      const label = { present: 'حضر', absent: 'غاب', late: 'اتأخر' } as const;
      const abs = rows.filter((x) => x.status === 'absent').length;
      return r('student_attendance', `${found.name}: آخر حصة يوم ${rows[0].date.slice(8)}/${rows[0].date.slice(5,7)} ${label[rows[0].status]}. غاب ${abs} من ${rows.length} حصص مسجلة.`);
    }
    if (found && intent === 'schedule') {
      const g = this.groupOf(found)!; return r('schedule', `${found.name} في «${g.name}»: ${DAYS[g.day]} ${g.time}.`);
    }
    if (intent === 'schedule_today') {
      const gs = this.data.groups().filter((g) => g.day === this.dayOfWeek());
      return r(intent, gs.length ? 'حصص النهارده: ' + gs.map((g) => `${g.name} ${g.time}`).join('، ') + '.' : 'مفيش حصص النهارده.');
    }
    if (intent === 'schedule') {
      const g = this.findGroup(text);
      const gs = g ? [g] : this.data.groups();
      return r(intent, 'الجدول:\n' + gs.map((x) => `• ${x.name}: ${DAYS[x.day]} ${x.time}`).join('\n'));
    }
    if (intent === 'count') {
      const g = this.findGroup(text);
      if (g) { const n = this.data.students().filter((s) => s.groupId === g.id).length; return r(intent, `«${g.name}»: ${n} طالب من ${g.capacity}.`); }
      return r(intent, `إجمالي الطلاب: ${this.data.students().length}.\n` + this.data.groups().map((x) => `• ${x.name}: ${this.data.students().filter((s) => s.groupId === x.id).length}`).join('\n'));
    }
    if (intent === 'capacity') {
      return r(intent, this.data.groups().map((x) => `• ${x.name}: فاضل ${x.capacity - this.data.students().filter((s) => s.groupId === x.id).length} مكان`).join('\n'));
    }
    return r('fallback', 'مفهمتش. جرّب: «مين متأخر في الدفع؟»، «حضور أحمد سمير»، «جدول النهارده»، «عدد الطلاب».');
  }
}
