import { IntentClassifier, countThreshold, textSignature, signatureSimilarity, type IntentSpec } from '../core/intent.ts';
import { normalize, tokens, tokenMatches, richTokenSimilarity } from '../core/normalize.ts';
import { resolveDayScope } from '../core/dates.ts';
import type { MisterData, Student, Group } from './data.ts';
import {
  collectionText, homeworkRangeText, compareGroupsText,
  type CollectionRange, type HomeworkRange,
} from './reports.ts';

const DAYS = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];

/**
 * Mister (teacher) intent registry — declared data for the shared
 * probabilistic classifier (core/intent.ts), modeled on the assistant's
 * PR #309 registry. Adding a capability = a registry entry here + an
 * answer builder in the dispatch below; the scoring logic never changes.
 *
 * Reading notes:
 * - absent_today / late_today / schedule_today are AND intents: an
 *   absence/lateness/schedule concept AND a "today" concept — so «مين
 *   غاب؟» alone does not hijack them, and «مين مجاش الحصص على طول؟»
 *   (no "today") lands on repeated_absence, which suppresses the plain
 *   schedule reading (the #309 delta lesson).
 * - A bare «اتأخر» is genuinely ambiguous in a teacher's vocabulary
 *   (late payment vs late to class): late_payers scores it through
 *   «متأخر» similarity while late_today misses its "today" group, so
 *   the classifier's near-miss rule turns it into a clarification —
 *   unless conversation context (last intent absent_today) resolves it.
 * - A bare «الفلوس» scores three money intents within the tie margin
 *   and clarifies instead of guessing.
 */
export const MISTER_INTENT_REGISTRY: IntentSpec[] = [
  { name: 'greet', label: 'التحية', example: 'سلام عليكم', groups: [{ cues: ['سلام عليكم', 'سلام', 'اهلا', 'مرحبا', 'ازيك', 'صباح الخير', 'مساء الخير', { text: 'هاي', weight: 0.8 }] }] },
  { name: 'thanks', label: 'الشكر', example: 'شكرا', groups: [{ cues: ['شكرا', 'تسلم', 'متشكر', { text: 'مشكور', weight: 0.9 }] }] },
  {
    name: 'write_request', label: 'تعديل بيانات', example: 'سجل حضور طالب',
    groups: [
      { cues: ['سجل', 'ضيف', 'اضف', 'امسح', 'احذف', 'عدل', 'غير', 'حول', 'زود'] },
      { cues: ['طالب', 'طالبه', 'مجموعه', 'حصه', 'حضور', 'غياب', 'درجه', 'واجب'] },
    ],
  },
  {
    name: 'late_payers', label: 'المتأخرين في الدفع', example: 'مين متأخر في الدفع؟',
    groups: [{ cues: ['متاخر', { text: 'متاخرين', weight: 0.95 }, 'مديون', { text: 'مديونين', weight: 0.95 }, { text: 'ديون', weight: 0.9 }, 'مستحقات', 'مدفعش', 'مدفعوش', { text: 'مادفعش', weight: 0.95 }, { text: 'دفعش', weight: 0.9 }, 'عليه فلوس', 'عليهم فلوس', { text: 'لسه مدفع', weight: 0.95 }, { text: 'مخلصش', weight: 0.9 }, { text: 'متاخرات', weight: 0.9 }, { text: 'سداد', weight: 0.75 }, { text: 'فلوس', weight: 0.75 }] }],
    boosters: ['فلوس', 'عليه', 'لسه', 'دفع', 'شهر'],
  },
  {
    name: 'student_balance', label: 'حساب طالب', example: 'باقي كام على طالب؟',
    groups: [{ cues: ['باقي', 'حساب', 'حسابه', 'رصيد', 'مصاريف', { text: 'مدفوعات', weight: 0.85 }, { text: 'دفع', weight: 0.85 }, { text: 'دفعت', weight: 0.9 }, { text: 'فلوس', weight: 0.8 }, { text: 'عليه كام', weight: 0.9 }, { text: 'مستحق', weight: 0.8 }] }],
    boosters: ['كام'],
  },
  {
    name: 'absent_today', label: 'غياب النهارده', example: 'مين غاب النهارده؟',
    groups: [
      { cues: ['غاب', 'غايب', { text: 'غياب', weight: 0.9 }, 'محضرش', 'مجاش', { text: 'ماجاش', weight: 0.95 }, { text: 'مبيجيش', weight: 0.9 }, { text: 'غايبين', weight: 0.9 }] },
      // The day group accepts any resolvable day reference (النهارده،
      // امبارح، يوم + اسم يوم) — core/dates.ts resolves which day the
      // answer is about; the intent is "absence on a named day".
      { cues: ['النهارده', 'اليوم', { text: 'امبارح', weight: 0.95 }, 'امس', { text: 'يوم', weight: 0.8 }] },
    ],
    suppresses: ['repeated_absence', 'student_attendance'],
  },
  {
    // The positive counterpart of absent_today: «مين حضر النهارده؟» and
    // every negated-absence phrasing land here. Two groups (presence
    // concept AND a day) so a bare «حضور طالب» stays student_attendance.
    name: 'present_today', label: 'حاضرين النهارده', example: 'مين حضر النهارده؟',
    groups: [
      { cues: ['حاضرين', 'الحاضرين', 'حضروا', { text: 'حضر', weight: 0.9 }, { text: 'حاضر', weight: 0.9 }] },
      { cues: ['النهارده', 'اليوم', { text: 'امبارح', weight: 0.95 }, 'امس', { text: 'يوم', weight: 0.8 }] },
    ],
    suppresses: ['student_attendance'],
  },
  {
    name: 'late_today', label: 'المتأخرين عن حصة النهارده', example: 'مين اتأخر عن حصة النهارده؟',
    groups: [
      { cues: ['متاخر', { text: 'اتاخر', weight: 0.95 }, { text: 'تاخر', weight: 0.9 }, 'وصل متاخر'] },
      { cues: ['النهارده', 'اليوم', 'حصه', { text: 'الحصه', weight: 0.9 }, { text: 'امبارح', weight: 0.95 }, 'امس', { text: 'يوم', weight: 0.8 }] },
    ],
    suppresses: ['schedule_today'],
  },
  {
    name: 'repeated_absence', label: 'الغياب المتكرر', example: 'مين بيغيب كتير؟',
    groups: [
      { cues: ['غاب', 'غايب', 'غياب', 'مجاش', 'ماجاش', 'محضرش', { text: 'بيغيب', weight: 0.95 }, { text: 'مبيجيش', weight: 0.95 }, { text: 'يتغيب', weight: 0.9 }, { text: 'متغيب', weight: 0.9 }, { text: 'انقطع', weight: 0.85 }] },
      { cues: ['كتير', { text: 'كثيرا', weight: 0.9 }, 'علي طول', { text: 'دايما', weight: 0.9 }, 'متكرر', { text: 'تكرار', weight: 0.9 }, { text: 'اكتر من مره', weight: 0.9 }, { text: 'مرتين', weight: 0.9 }, { text: 'مرات', weight: 0.85 }, { text: 'باستمرار', weight: 0.9 }] },
    ],
    suppresses: ['schedule', 'student_attendance'],
  },
  {
    name: 'student_attendance', label: 'حضور طالب', example: 'حضور طالب',
    groups: [{ cues: ['حضور', 'حضر', 'غاب', 'غايب', { text: 'غياب', weight: 0.9 }, { text: 'حضوره', weight: 0.9 }, { text: 'بيحضر', weight: 0.9 }, { text: 'بيغيب', weight: 0.9 }] }],
    boosters: ['مره', 'مرات', 'كام'],
  },
  {
    name: 'homework_summary', label: 'الواجبات والتسليمات', example: 'مين مسلمش الواجب؟',
    groups: [{ cues: ['واجب', { text: 'واجبات', weight: 0.95 }, { text: 'تسليمات', weight: 0.9 }, { text: 'تكليف', weight: 0.85 }, { text: 'مسلمش', weight: 0.9 }, { text: 'تسليم', weight: 0.85 }, { text: 'سلم', weight: 0.8 }] }],
    boosters: ['مين', 'لسه', 'ناقصه'],
  },
  {
    name: 'collection_summary', label: 'تحصيل الشهر', example: 'حصلت كام الشهر ده؟',
    groups: [{ cues: ['تحصيل', 'حصلت', { text: 'حصيله', weight: 0.95 }, 'لميت', 'جمعت', 'ايرادات', { text: 'ايراد', weight: 0.95 }, 'قبضت', { text: 'اتحصل', weight: 0.9 }, { text: 'محصل', weight: 0.9 }, { text: 'فلوس', weight: 0.7 }] }],
    boosters: ['شهر', 'كام', 'فلوس'],
    suppresses: ['count'],
  },
  {
    name: 'daily_summary', label: 'ملخص اليوم', example: 'ملخص اليوم',
    groups: [{ cues: ['ملخص', 'ملخص اليوم', { text: 'ملخصي', weight: 0.9 }, { text: 'اخبار', weight: 0.85 }, { text: 'يومي', weight: 0.85 }] }],
    boosters: ['النهارده', 'اليوم'],
    // مواضيع أجنبية عن شغل المدرس لا يخطفها «اخبار النهارده» لملخص
    // اليوم (جولة بوس الداخلية 2026-12-04 — نظير إصلاح المساعد #315).
    veto: ['طقس', 'الجو النهارده', 'درجات الحراره', 'حاله الطقس', 'ماتش', 'مباراه', 'اخبار العالم', 'سعر الدولار', 'اسعار الدهب'],
  },
  {
    name: 'alerts', label: 'التنبيهات', example: 'عندي تنبيهات؟',
    groups: [{ cues: ['تنبيهات', { text: 'تنبيه', weight: 0.95 }, { text: 'اشعارات', weight: 0.85 }, { text: 'مهم', weight: 0.7 }] }],
  },
  {
    name: 'schedule_today', label: 'حصص النهارده', example: 'حصص النهارده',
    groups: [
      { cues: ['حصص', 'جدول', { text: 'عندي ايه', weight: 0.9 }, { text: 'حصه', weight: 0.9 }] },
      // Any resolvable day (النهارده، بكره، يوم + اسم يوم) — the answer
      // builder resolves the date and lists that day's sessions.
      { cues: ['النهارده', 'اليوم', { text: 'بكره', weight: 0.95 }, 'غدا', { text: 'يوم', weight: 0.8 }] },
    ],
    suppresses: ['schedule'],
  },
  {
    name: 'schedule', label: 'الجدول', example: 'الجدول كله',
    anyOf: { cues: ['جدول', 'مواعيد', 'ميعاد', { text: 'حصص', weight: 0.85 }, { text: 'حصه', weight: 0.85 }] },
  },
  {
    name: 'count', label: 'عدد الطلاب', example: 'كام طالب عندي؟',
    groups: [{ cues: ['عدد', 'كام طالب', 'كام طلاب', { text: 'اجمالي', weight: 0.9 }, { text: 'طلاب', weight: 0.8 }] }],
  },
  {
    name: 'capacity', label: 'الأماكن الفاضية', example: 'فاضل كام مكان؟',
    groups: [{ cues: ['اماكن', 'مكان فاضي', { text: 'فاضي', weight: 0.85 }, { text: 'سعه', weight: 0.9 }, { text: 'فاضل', weight: 0.9 }, { text: 'متاح', weight: 0.8 }, { text: 'امتلا', weight: 0.85 }] }],
  },
  {
    // Comparison is a verb-first reading: when «قارن» is present it wins
    // over the topic readings it mentions (homework, attendance, count),
    // which are suppressed below — «قارنلي بين تانية وتالتة في الواجبات»
    // is a comparison ABOUT homework, not a homework summary.
    name: 'compare_groups', label: 'مقارنة مجموعتين', example: 'قارن بين تالتة ثانوي وتانية ثانوي',
    groups: [{ cues: ['قارن', { text: 'قارنلي', weight: 0.95 }, { text: 'مقارنه', weight: 0.95 }, { text: 'مقارنة', weight: 0.95 }, { text: 'الفرق بين', weight: 0.95 }, { text: 'قارن بين', weight: 1 }] }],
    suppresses: ['homework_summary', 'student_attendance', 'count', 'schedule'],
  },
];

/** Canonical example per intent — clarification buttons re-ask with it. */
export const MISTER_INTENT_EXAMPLES: Record<string, string> = Object.fromEntries(
  MISTER_INTENT_REGISTRY.map((s) => [s.name, s.example]),
);
export const MISTER_INTENT_LABELS: Record<string, string> = Object.fromEntries(
  MISTER_INTENT_REGISTRY.map((s) => [s.name, s.label]),
);

/**
 * Declared context links: when a clarification's candidates include an
 * intent linked to the conversation's previous intent, the context
 * resolves the tie instead of asking again. (After talking about
 * today's absence, «ومين اتأخر؟» means late-to-class, not late payers.)
 */
const CONTEXT_LINKS: Record<string, string[]> = {
  absent_today: ['late_today'],
  schedule_today: ['late_today'],
  student_attendance: ['late_today'],
};

/** Read intents that may be combined into one compound answer. */
const COMPOUNDABLE = new Set([
  'late_payers', 'student_balance', 'absent_today', 'present_today', 'late_today', 'repeated_absence',
  'student_attendance', 'homework_summary', 'collection_summary', 'daily_summary',
  'alerts', 'schedule_today', 'schedule', 'count', 'capacity',
]);

export interface MisterContext {
  /** Intent of the previous routed exchange in this session, if any. */
  lastIntent?: string;
  /**
   * Learned corrections of THIS session (text signature → intent), from
   * clarifications the user resolved once. A similar re-ask routes
   * directly — the session remembers its own corrections.
   */
  learned?: Record<string, string>;
  /**
   * Intent pick counts accumulated for the verified identity (clarify
   * taps + capability taps). When a clarification's candidates include
   * an intent the user keeps picking (≥ 2 and strictly the most), the
   * tie resolves silently instead of asking a third time.
   */
  picks?: Record<string, number>;
}

/** Absence concept words — for negation-scope detection. */
const ABSENCE_CONCEPTS = ['غاب', 'غايب', 'غياب', 'مجاش', 'محضرش'];

export interface MisterReply {
  text: string;
  intent: string;
  /** Ranked clarification candidates when intent === 'clarify'. */
  clarify?: { name: string; label: string; example: string }[];
}

export interface MisterDeps { data: MisterData; today: string }

export class MisterBot {
  private classifier = new IntentClassifier(MISTER_INTENT_REGISTRY);
  private data: MisterData;
  private today: string;
  constructor(deps: MisterDeps) { this.data = deps.data; this.today = deps.today; }

  private dayOfWeek(): number { return new Date(this.today + 'T12:00:00Z').getUTCDay(); }

  /**
   * Fuzzy student resolution: each name part scores its best rich
   * similarity against the text's tokens; a part counts when ≥ 0.8.
   * One clear winner → the student; a tie at the top → ambiguous.
   */
  private findStudent(text: string): Student | { ambiguous: Student[] } | undefined {
    const toks = tokens(text);
    const scored = this.data.students().map((s) => {
      const parts = normalize(s.name).split(' ');
      let hits = 0;
      for (const p of parts) {
        let best = 0;
        for (const t of toks) best = Math.max(best, richTokenSimilarity(t, p));
        if (best >= 0.8) hits++;
      }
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
  /**
   * Up to two groups named in one text, in order of appearance — the
   * comparison reading («قارن بين تالتة ثانوي وتانية ثانوي»). Matching is
   * by each group's leading name token, so «أولى» finds أولى ثانوي even
   * though findGroup's grade-word gate is about the whole text.
   */
  private findGroups(text: string): Group[] {
    const toks = tokens(text);
    const hits: { g: Group; at: number }[] = [];
    for (const g of this.data.groups()) {
      const key = normalize(g.name).split(' ')[0];
      const at = toks.findIndex((t) => tokenMatches(t, key));
      if (at >= 0) hits.push({ g, at });
    }
    return hits.sort((a, b) => a.at - b.at).map((h) => h.g).slice(0, 2);
  }
  /** Comparison text for two group ids — shared with the guide's button flow. */
  compareText(aId: string, bId: string): string {
    const a = this.data.groups().find((g) => g.id === aId);
    const b = this.data.groups().find((g) => g.id === bId);
    if (!a || !b) return 'المجموعة دي مش موجودة.';
    return compareGroupsText(this.data, a, b);
  }
  /** A comparison verb («قارن»/«مقارنة»/«الفرق بين») present in the text. */
  private hasCompareCue(text: string): boolean {
    const toks = tokens(text);
    if (toks.some((t) => tokenMatches(t, 'قارن') || tokenMatches(t, 'مقارنه') || tokenMatches(t, 'قارنلي'))) return true;
    return normalize(text).split(' ').some((w, i, arr) => w === 'الفرق' && arr[i + 1] === 'بين');
  }
  /** Collection range named in the text, when one is named at all. */
  private collectionRange(text: string): CollectionRange | undefined {
    const n = normalize(text);
    if (/الشهر اللي فات|الشهر الماضي/.test(n)) return 'last_month';
    if (/الاسبوع اللي فات/.test(n)) return 'last_week';
    if (/امبارح|امس/.test(n)) return 'yesterday';
    if (/الاسبوع/.test(n)) return 'week';
    if (/النهارده|اليوم/.test(n)) return 'today';
    return undefined;
  }
  /** Homework weekly range named in the text, when one is named at all. */
  private homeworkRange(text: string): HomeworkRange | undefined {
    const n = normalize(text);
    if (/الاسبوع الجاي|الاسبوع القادم/.test(n)) return 'next_week';
    if (/الاسبوع/.test(n)) return 'week';
    return undefined;
  }
  private groupOf(s: Student) { return this.data.groups().find((g) => g.id === s.groupId); }
  private owed(sid: string): number {
    return this.data.invoices().filter((i) => i.studentId === sid).reduce((a, i) => a + Math.max(0, i.amount - i.paid), 0);
  }
  private lateInvoices() {
    return this.data.invoices().filter((i) => i.due <= this.today && i.amount > i.paid);
  }
  private nameOf(sid: string): string {
    return this.data.students().find((s) => s.id === sid)?.name ?? '؟';
  }
  private extraToday() {
    return this.extraOn(this.today);
  }
  private extraOn(date: string) {
    return (this.data.extraSessions?.() ?? []).filter((x) => x.date === date);
  }

  reply(text: string, ctx: MisterContext = {}): MisterReply {
    // ---- scope pre-processing: correction, exception, negation ----
    // Work on the normalized text; every downstream consumer normalizes
    // again, so this is lossless for them and makes scope markers exact.
    let work = normalize(text);

    // Correction: «لا قصدي …» / «قصدي …» — only the correction counts.
    {
      const toks = work.split(' ').filter(Boolean);
      const qi = toks.indexOf('قصدي');
      if (qi >= 0 && qi + 1 < toks.length) work = toks.slice(qi + 1).join(' ');
    }

    // Exception: «… إلا/غير/ماعدا <طالب>» — the named student is
    // EXCLUDED from list answers, and must not become the question's
    // subject (without this strip, «مين متأخر إلا أحمد؟» answered with
    // أحمد's own balance). Applies only when the tail resolves to one
    // real student of this session's data.
    let excludedId: string | undefined;
    {
      const m = /(?:^|\s)(الا|غير|ماعدا|عدا)\s+(.+)$/.exec(work);
      if (m) {
        const tail = this.findStudent(m[2]);
        if (tail && !('ambiguous' in tail)) {
          excludedId = tail.id;
          work = work.slice(0, m.index).trim();
        }
      }
    }

    // Negation contrast: «مش الغايبين — الحاضرين» — the negated segment
    // is dropped and the remainder is the question. When the negated
    // segment was the absence concept and the remainder does not route
    // anywhere itself, the reading is present_today by construction.
    let negatedAbsence = false;
    {
      const toks = work.split(' ').filter(Boolean);
      const ni = toks.indexOf('مش');
      if (ni >= 0) {
        const sep = toks.findIndex((t, i) => i > ni && (t === '—' || t === '–' || t === '-' || t === 'بس' || t === 'لكن'));
        if (sep > ni && sep + 1 < toks.length) {
          negatedAbsence = toks.slice(ni + 1, sep).some((t) => ABSENCE_CONCEPTS.some((c) => richTokenSimilarity(t, c) >= 0.8));
          work = toks.slice(sep + 1).join(' ');
        }
      }
    }

    // Bare negation flip: «مين مش غايب النهارده؟» asks who was PRESENT.
    {
      const toks = tokens(work);
      if (
        toks.includes('مش') &&
        toks.some((t) => ABSENCE_CONCEPTS.some((c) => richTokenSimilarity(t, c) >= 0.8)) &&
        resolveDayScope(work, this.today, 'past')
      ) {
        return this.answer('present_today', work, undefined, excludedId);
      }
    }

    const WRITE_VERBS = ['سجل', 'غير', 'عدل', 'امسح', 'احذف', 'ضيف', 'اضف', 'حول', 'الغي'];
    const first = tokens(work)[0];
    if (first && WRITE_VERBS.some((v) => tokenMatches(first, v))) return this.answer('write_request', work, undefined, excludedId);

    // ---- entity-aware scoring: entities that EXIST in this data ----
    const found = this.findStudent(work);
    const namedGroups = this.findGroups(work);
    const boosts: Record<string, number> = {};
    if (found && !('ambiguous' in found)) {
      boosts.student_balance = 0.18;
      boosts.student_attendance = 0.12;
      boosts.homework_summary = 0.06;
      boosts.repeated_absence = 0.06;
    }
    if (!found) {
      // The mirror image: student_balance and student_attendance are
      // dead readings without a named student (their handlers can only
      // answer about one), so the generic words that feed them («دفع»،
      // «حضور») must not tie against the list readings they collide
      // with — «مين متأخر في الدفع؟» is a list question, not a balance.
      boosts.student_balance = -0.2;
      boosts.student_attendance = -0.15;
    }
    if (namedGroups.length >= 2) boosts.compare_groups = 0.15;
    if (namedGroups.length >= 1 || this.findGroup(work)) {
      boosts.schedule = 0.1;
      boosts.count = 0.1;
      boosts.homework_summary = (boosts.homework_summary ?? 0) + 0.08;
    }

    const c = this.classifier.classify(work, { boosts });

    // Comparison disambiguation: a compare verb + two named groups IS a
    // comparison, even when the topic it mentions (homework…) ties or
    // out-scores it — per-clause score merging can resurrect the topic
    // reading that compare_groups declares suppressed.
    if (this.hasCompareCue(work) && namedGroups.length >= 2 && !(c.kind === 'route' && c.name === 'compare_groups'))
      return this.answer('compare_groups', work, undefined, excludedId);

    if (found && 'ambiguous' in found)
      return { intent: 'ambiguous', text: 'في أكتر من طالب بالاسم ده: ' + found.ambiguous.map((s) => s.name).join('، ') + '. اكتب الاسم كامل.' };

    // A named student disambiguates the money readings by itself.
    if (found && c.kind !== 'route') {
      if (c.kind === 'clarify' && c.candidates.every((x) => x.name === 'student_balance' || x.name === 'late_payers'))
        return this.answer('student_balance', work, found, excludedId);
    }

    // Compound beats clarify: two confident clause winners are two clear
    // questions, even when their whole-text scores tie.
    const parts = c.kind === 'none' ? [] : c.parts.filter((p) => COMPOUNDABLE.has(p.name));
    if (parts.length >= 2 && !found) {
      const texts = parts.map((p) => this.answer(p.name, work, undefined, excludedId).text);
      return { intent: `compound:${parts.map((p) => p.name).join('+')}`, text: texts.join('\n\n') };
    }

    // Learned correction: this session already clarified a similar text
    // once and the user picked an intent — route straight to it, unless
    // the classifier is now near-certain about a DIFFERENT reading.
    if (ctx.learned) {
      const sig = textSignature(work);
      let hit: string | undefined;
      let hitSim = 0;
      for (const [s, intent] of Object.entries(ctx.learned)) {
        const sim = signatureSimilarity(sig, s);
        if (sim >= 0.8 && sim > hitSim) { hit = intent; hitSim = sim; }
      }
      if (hit && !(c.kind === 'route' && c.score >= 0.9 && c.name !== hit))
        return this.answer(hit, work, found && !('ambiguous' in found) ? found : undefined, excludedId);
    }

    if (c.kind === 'clarify') {
      // Identity picks: an intent this user keeps choosing (≥ 2 picks,
      // strictly the most among the candidates) resolves the tie.
      if (ctx.picks) {
        const scored = c.candidates
          .map((x) => ({ name: x.name, picks: ctx.picks?.[x.name] ?? 0 }))
          .filter((x) => x.picks >= 2)
          .sort((a, b) => b.picks - a.picks);
        if (scored.length && (scored.length === 1 || scored[0].picks > scored[1].picks))
          return this.answer(scored[0].name, work, found, excludedId);
      }
      // Context resolution: a candidate linked to the previous intent wins.
      const linked = ctx.lastIntent ? (CONTEXT_LINKS[ctx.lastIntent] ?? []) : [];
      const resolved = c.candidates.find((x) => linked.includes(x.name));
      if (resolved) return this.answer(resolved.name, work, found, excludedId);
      // A named student + an attendance candidate is an attendance question.
      if (found && c.candidates.some((x) => x.name === 'student_attendance'))
        return this.answer('student_attendance', work, found, excludedId);
      return {
        intent: 'clarify',
        text: 'قصدك إيه بالظبط؟ اختار من الأزرار:',
        clarify: c.candidates.map((x) => ({ name: x.name, label: MISTER_INTENT_LABELS[x.name] ?? x.name, example: MISTER_INTENT_EXAMPLES[x.name] ?? x.name })),
      };
    }

    if (c.kind === 'route') {
      // (A contrast-negated absence whose remainder routed somewhere is
      // respected as-is; one that routed nowhere lands on present_today
      // below, after the route branch.)
      // Contextual count: «وكام عددهم؟» right after the late payers list
      // counts the late payers, not the whole roster.
      if (c.name === 'count' && ctx.lastIntent === 'late_payers' && !this.findGroup(work)) {
        const ids = new Set(this.lateInvoices().map((i) => i.studentId));
        return { intent: 'count', text: `عدد المتأخرين في الدفع: ${ids.size} طالب.` };
      }
      // A named student turns a late-payers reading into his own balance.
      if (found && c.name === 'late_payers') return this.answer('student_balance', work, found, excludedId);
      return this.answer(c.name, work, found, excludedId);
    }

    if (negatedAbsence) return this.answer('present_today', work, undefined, excludedId);

    // No route: a named student with no other reading is an attendance ask.
    if (found) return this.answer('student_attendance', work, found, excludedId);
    return this.answer('fallback', work, undefined, excludedId);
  }

  /** Single-intent answer dispatch — the handler half of the registry. */
  private answer(intent: string, text: string, found: Student | undefined, excludedId?: string): MisterReply {
    const r = (i: string, t: string): MisterReply => ({ intent: i, text: t });

    if (intent === 'write_request')
      return r('write_request', 'أنا بقرا بس: مقدرش أسجل أو أعدل بيانات من هنا. استخدم شاشات التطبيق نفسها للتعديل.');
    if (intent === 'greet') return r('greet', 'أهلاً يا مستر! اسألني عن المتأخرين في الدفع، حضور طالب، الجدول، أو عدد الطلاب.');
    if (intent === 'thanks') return r('thanks', 'العفو!');

    if (intent === 'late_payers') {
      const due = this.lateInvoices().filter((i) => i.studentId !== excludedId);
      if (!due.length) return r('late_payers', excludedId ? 'مفيش حد متأخر في الدفع غيره.' : 'مفيش حد متأخر في الدفع دلوقتي.');
      const lines = due.map((i) => `• ${this.nameOf(i.studentId)}: باقي ${i.amount - i.paid} ج`).join('\n');
      const total = due.reduce((a, i) => a + i.amount - i.paid, 0);
      return r('late_payers', `المتأخرين في الدفع (${due.length}):\n${lines}\nالإجمالي: ${total} ج.`);
    }
    if (intent === 'absent_today' || intent === 'late_today' || intent === 'present_today') {
      // Day-scoped attendance: the named day (امبارح، يوم السبت…) is
      // resolved and the answer is about THAT day, never silently today.
      const scope = resolveDayScope(text, this.today, 'past');
      const date = scope?.date ?? this.today;
      const label = scope && scope.date !== this.today ? scope.label : 'النهارده';
      const rows = this.data.attendance().filter((a) => a.date === date && a.studentId !== excludedId);
      if (intent === 'absent_today') {
        const abs = rows.filter((a) => a.status === 'absent');
        if (!abs.length) return r(intent, `مفيش غياب مسجل ${label}.`);
        return r(intent, `غايبين ${label}: ` + abs.map((a) => this.nameOf(a.studentId)).join('، ') + '.');
      }
      if (intent === 'late_today') {
        const late = rows.filter((a) => a.status === 'late');
        if (!late.length) return r(intent, date === this.today ? 'مفيش حد اتأخر عن حصة النهارده.' : `مفيش حد اتأخر ${label}.`);
        return r(intent, `المتأخرين عن حصة ${label}: ` + late.map((a) => this.nameOf(a.studentId)).join('، ') + '.');
      }
      const present = rows.filter((a) => a.status !== 'absent');
      if (!present.length) return r(intent, `مفيش حضور مسجل ${label}.`);
      return r(intent, `حاضرين ${label}: ` + present.map((a) => this.nameOf(a.studentId)).join('، ') + '.');
    }
    if (intent === 'repeated_absence') {
      if (found) {
        const abs = this.data.attendance().filter((a) => a.studentId === found.id && a.status === 'absent').length;
        const total = this.data.attendance().filter((a) => a.studentId === found.id).length;
        return r(intent, `${found.name}: غاب ${abs} مرة من ${total} حصص مسجلة.`);
      }
      const threshold = countThreshold(text) ?? 2;
      const counts = new Map<string, number>();
      for (const a of this.data.attendance()) if (a.status === 'absent' && a.studentId !== excludedId) counts.set(a.studentId, (counts.get(a.studentId) ?? 0) + 1);
      const rows = [...counts.entries()].filter(([, n]) => n >= threshold).sort((a, b) => b[1] - a[1]);
      if (!rows.length) return r(intent, `مفيش طالب غاب ${threshold} مرات أو أكتر في السجل.`);
      return r(intent, `الغياب المتكرر (غاب ${threshold} مرات أو أكتر):\n` + rows.map(([sid, n]) => `• ${this.nameOf(sid)}: غاب ${n} مرات`).join('\n'));
    }
    if (intent === 'compare_groups') {
      const gs = this.findGroups(text);
      if (gs.length >= 2) return r(intent, compareGroupsText(this.data, gs[0], gs[1]));
      if (gs.length === 1) return r(intent, `هقارن «${gs[0].name}» بإيه؟ سمّي المجموعة التانية، أو دوس «التقارير» من القائمة واختار المجموعتين بالأزرار.`);
      return r(intent, 'قارن بين أنهي مجموعتين؟ سمّيهم، أو دوس «التقارير» من القائمة واختارهم بالأزرار.');
    }
    if (intent === 'homework_summary') {
      if (found) {
        const missing = this.data.homework()
          .filter((h) => h.groupId === found.groupId)
          .filter((h) => this.data.submissions().some((s) => s.homeworkId === h.id && s.studentId === found.id && s.status === 'missing'));
        if (!missing.length) return r(intent, `${found.name}: سلّم كل واجباته ✅`);
        return r(intent, `${found.name} لسه مسلمش:\n` + missing.map((h) => `• ${h.title} (التسليم ${h.due.slice(8)}/${h.due.slice(5, 7)})`).join('\n'));
      }
      const hwRange = this.homeworkRange(text);
      if (hwRange && !this.findGroup(text)) return r(intent, homeworkRangeText(this.data, this.today, hwRange, (sid) => this.nameOf(sid)));
      // A named day («واجبات يوم السبت»، «واجبات بكره»): homework due
      // exactly on the resolved date.
      const dayScope = resolveDayScope(text, this.today, 'future');
      if (dayScope && dayScope.date !== this.today && !this.findGroup(text)) {
        const rows = this.data.homework().filter((h) => h.due === dayScope.date);
        if (!rows.length) return r(intent, `مفيش واجبات تسليمها ${dayScope.label}.`);
        const lines = rows.map((h) => {
          const missing = this.data.submissions().filter((s) => s.homeworkId === h.id && s.status === 'missing').map((s) => this.nameOf(s.studentId));
          const gname = this.data.groups().find((x) => x.id === h.groupId)?.name ?? '';
          return `• ${h.title} (${gname}): ${missing.length ? 'لسه مسلمش: ' + missing.join('، ') : 'الكل سلّم ✅'}`;
        });
        return r(intent, `واجبات تسليمها ${dayScope.label}:\n` + lines.join('\n'));
      }
      const g = this.findGroup(text);
      const hws = this.data.homework().filter((h) => !g || h.groupId === g.id);
      if (!hws.length) return r(intent, 'مفيش واجبات مسجلة.');
      const lines = hws.map((h) => {
        const missing = this.data.submissions().filter((s) => s.homeworkId === h.id && s.status === 'missing').map((s) => this.nameOf(s.studentId));
        const gname = this.data.groups().find((x) => x.id === h.groupId)?.name ?? '';
        return `• ${h.title} (${gname}، التسليم ${h.due.slice(8)}/${h.due.slice(5, 7)}): ${missing.length ? 'لسه مسلمش: ' + missing.join('، ') : 'الكل سلّم ✅'}`;
      });
      return r(intent, 'الواجبات والتسليمات:\n' + lines.join('\n'));
    }
    if (intent === 'collection_summary') {
      const range = this.collectionRange(text);
      if (range && range !== 'month') return r(intent, collectionText(this.data, this.today, range));
      const month = this.today.slice(0, 7);
      const rows = this.data.invoices().filter((i) => i.month === month);
      const collected = rows.reduce((a, i) => a + i.paid, 0);
      const expected = rows.reduce((a, i) => a + i.amount, 0);
      const still = expected - collected;
      return r(intent, `تحصيل شهر ${month.slice(5)}: حصّلت ${collected} ج من أصل ${expected} ج، ولسه باقي ${still} ج عند الطلاب.`);
    }
    if (intent === 'daily_summary' || intent === 'alerts') {
      return r(intent, this.dailyText(intent === 'alerts'));
    }

    if (found && intent === 'student_balance') {
      const o = this.owed(found.id);
      return r('student_balance', o > 0 ? `${found.name}: باقي عليه ${o} ج.` : `${found.name}: مسدد بالكامل.`);
    }
    if (found && intent === 'student_attendance') {
      const rows = this.data.attendance().filter((a) => a.studentId === found.id).sort((a, b) => b.date.localeCompare(a.date));
      if (!rows.length) return r('student_attendance', `${found.name}: مفيش حضور مسجل.`);
      const label = { present: 'حضر', absent: 'غاب', late: 'اتأخر' } as const;
      const abs = rows.filter((x) => x.status === 'absent').length;
      return r('student_attendance', `${found.name}: آخر حصة يوم ${rows[0].date.slice(8)}/${rows[0].date.slice(5, 7)} ${label[rows[0].status]}. غاب ${abs} من ${rows.length} حصص مسجلة.`);
    }
    if (found && intent === 'schedule') {
      const g = this.groupOf(found)!;
      return r('schedule', `${found.name} في «${g.name}»: ${DAYS[g.day]} ${g.time}.`);
    }

    if (intent === 'schedule_today') {
      // Day-scoped schedule: «حصص بكره» / «حصص يوم السبت» list the
      // resolved day's groups (weekly recurrence) + its extra sessions.
      const scope = resolveDayScope(text, this.today, 'future');
      const date = scope?.date ?? this.today;
      const dow = new Date(date + 'T12:00:00Z').getUTCDay();
      const label = scope && scope.date !== this.today ? scope.label : 'النهارده';
      const gs = this.data.groups().filter((g) => g.day === dow);
      const extra = this.extraOn(date).map((x) => `${this.data.groups().find((g) => g.id === x.groupId)?.name ?? 'حصة إضافية'} ${x.time} (إضافية)`);
      const all = [...gs.map((g) => `${g.name} ${g.time}`), ...extra];
      return r(intent, all.length ? `حصص ${label}: ` + all.join('، ') + '.' : `مفيش حصص ${label}.`);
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
    // A named student with no stronger reading is an attendance question.
    if (found) return this.answer('student_attendance', text, found, excludedId);
    return r('fallback', 'مفهمتش. جرّب: «مين متأخر في الدفع؟»، «مين بيغيب كتير؟»، «ملخص اليوم»، «حضور أحمد سمير»، «جدول النهارده».');
  }

  /** One-shot daily brief / alerts roll-up, computed from the same data. */
  private dailyText(alertsOnly: boolean): string {
    const gs = this.data.groups().filter((g) => g.day === this.dayOfWeek());
    const extra = this.extraToday();
    const abs = this.data.attendance().filter((a) => a.date === this.today && a.status === 'absent');
    const late = this.data.attendance().filter((a) => a.date === this.today && a.status === 'late');
    const due = this.lateInvoices();
    const dueTotal = due.reduce((a, i) => a + i.amount - i.paid, 0);
    const soon = this.data.homework().filter((h) => h.due >= this.today && h.due <= this.addDays(this.today, 3));
    if (alertsOnly) {
      const lines: string[] = [];
      if (abs.length) lines.push(`🚫 غياب النهارده: ${abs.map((a) => this.nameOf(a.studentId)).join('، ')}`);
      if (late.length) lines.push(`⏰ اتأخر النهارده: ${late.map((a) => this.nameOf(a.studentId)).join('، ')}`);
      if (due.length) lines.push(`💰 متأخرات دفع: ${due.length} فاتورة بإجمالي ${dueTotal} ج`);
      if (soon.length) lines.push(`📝 واجبات تسليمها قريب: ${soon.map((h) => h.title).join('، ')}`);
      return lines.length ? 'التنبيهات:\n' + lines.join('\n') : 'مفيش تنبيهات مهمة النهارده ✅';
    }
    const sessions = [
      ...gs.map((g) => `${g.name} ${g.time}`),
      ...extra.map((x) => `${this.data.groups().find((g) => g.id === x.groupId)?.name ?? 'حصة إضافية'} ${x.time} (إضافية)`),
    ];
    const lines = [
      `📅 حصص النهارده: ${sessions.length ? sessions.join('، ') : 'مفيش'}`,
      `🚫 غياب النهارده: ${abs.length ? abs.map((a) => this.nameOf(a.studentId)).join('، ') : 'مفيش'}`,
      `💰 متأخرات: ${due.length} فاتورة بإجمالي ${dueTotal} ج`,
      `👥 الطلاب: ${this.data.students().length} في ${this.data.groups().length} مجموعات`,
    ];
    if (soon.length) lines.push(`📝 واجبات تسليمها خلال ٣ أيام: ${soon.map((h) => h.title).join('، ')}`);
    return 'ملخص اليوم:\n' + lines.join('\n');
  }

  private addDays(iso: string, days: number): string {
    const d = new Date(iso + 'T12:00:00Z');
    d.setUTCDate(d.getUTCDate() + days);
    return d.toISOString().slice(0, 10);
  }
}
