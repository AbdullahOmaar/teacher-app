import { MisterBot, MISTER_INTENT_EXAMPLES } from './bot.ts';
import type { MisterData, GroupBilling } from './data.ts';
import type { MisterWrites } from './writes.ts';
import type { LearningStore } from './learning-store.ts';
import {
  collectionText, homeworkRangeText, compareGroupsText,
  COLLECTION_RANGE_LABELS, HOMEWORK_RANGE_LABELS,
  type CollectionRange, type HomeworkRange,
} from './reports.ts';
import { btn, type BotReply } from '../core/interactive.ts';
import { viewStep, presentationForCount, type StepView } from '../core/engine.ts';
import { normalize } from '../core/normalize.ts';
import { isYes, isNo, textSignature } from '../core/intent.ts';
import {
  summarizeFunnel, funnelReportText,
  type FunnelStore, type FunnelFlow, type FunnelEventKind, type FunnelAbandonReason,
} from './funnel.ts';

/**
 * Interactive guide for the Mister bot: menus, capability buttons and
 * step-by-step flows, shared by every channel (Telegram inline keyboards,
 * WhatsApp buttons/lists).
 *
 * Every choice step is DECLARED and rendered by the neutral flow engine
 * (core/engine.ts), which classifies it as buttons (<= 3), list (4–10) or
 * paged from the official channel limits — the guide never renders per
 * channel.
 *
 * The owner's rule for every flow: free text ONLY for names (and a phone
 * number being dictated). Every enumerated value — group, day, time slot,
 * capacity, yes/no — is a button tap, never typed.
 *
 * Write flows (add student / add group) exist only when the channel session
 * is writes-enabled, which BOTH channels enable the same way: after
 * phone-identity verification (WhatsApp: sender/dictated number; Telegram:
 * a verified own-contact share — see telegram/bot.ts). A session without
 * verification is read-only and never sees write buttons.
 */

export const DAY_NAMES = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];
const TIME_SLOTS = ['3:00 م', '4:00 م', '5:00 م', '6:00 م', '6:30 م', '7:00 م', '8:00 م'];
const CAPACITIES = [10, 12, 15, 20, 25, 30];
/** Price choices per billing system — buttons only, never typed. */
const PRICES: Record<GroupBilling, number[]> = {
  monthly: [200, 250, 300, 350, 400, 500],
  per_session: [30, 40, 50, 60, 75, 100],
};
export const BILLING_LABELS: Record<GroupBilling, string> = {
  monthly: 'شهري ثابت',
  per_session: 'بالحصة',
};
const MAX_NAME = 60;

/**
 * Flow state — plain JSON data on purpose (strings/numbers only), so a
 * channel session carrying it can be snapshotted and restored verbatim
 * after a process restart (core/session-store.ts) and the flow resumes
 * exactly where it stopped.
 *
 * Step order follows the owner's spec: add-student = group → name →
 * (optional phone) → confirm; add-group = name → billing system → price
 * → day → time → capacity → confirm.
 */
export type GuideFlow =
  | { kind: 'ask_student_name' }
  | { kind: 'add_student_group' }
  | { kind: 'add_student_name'; groupId: string }
  | { kind: 'add_student_phone'; name: string; groupId: string }
  | { kind: 'add_student_confirm'; name: string; groupId: string; phone?: string }
  | { kind: 'add_group_name' }
  | { kind: 'add_group_billing'; name: string }
  | { kind: 'add_group_price'; name: string; billing: GroupBilling }
  | { kind: 'add_group_day'; name: string; billing: GroupBilling; price: number }
  | { kind: 'add_group_time'; name: string; billing: GroupBilling; price: number; day: number }
  | { kind: 'add_group_capacity'; name: string; billing: GroupBilling; price: number; day: number; time: string }
  | { kind: 'add_group_confirm'; name: string; billing: GroupBilling; price: number; day: number; time: string; capacity: number }
  | { kind: 'add_session_group' }
  | { kind: 'add_session_date'; groupId: string }
  | { kind: 'add_session_time'; groupId: string; date: string }
  | { kind: 'add_session_confirm'; groupId: string; date: string; time: string }
  | { kind: 'report_compare_a' }
  | { kind: 'report_compare_b'; a: string };

export interface GuideSession {
  /**
   * The verified teacher's id, carried by the channel session (it is
   * RoleSession.teacherId, set by the identity gate when the teacher role
   * is active). The guide only READS it — as the funnel measurement key.
   * Absent (unverified or non-teacher session) = flows run unmeasured.
   */
  teacherId?: string;
  flow?: GuideFlow;
  /** Last routed intent — conversation context for follow-up fragments. */
  lastIntent?: string;
  /** Ms epoch of the last activity inside the current flow (expiry clock). */
  flowTouchedAt?: number;
  /**
   * The verified teacher id of this session (set by the channel's
   * identity binding — same field as RoleSession.teacherId). The guide
   * itself only reads it as the durable-learning key; sessions without
   * it never hydrate or persist learning.
   */
  teacherId?: string;
  /**
   * Learned corrections (text signature → intent): when a clarification
   * is resolved by a tap, the asked text's signature is remembered and a
   * similar re-ask routes directly (bot ctx.learned). Session-scoped —
   * unless a LearningStore is configured, in which case this map is
   * hydrated from the teacher's durable row at session start and every
   * confirmed correction is written back (mister/learning-store.ts).
   */
  learned?: Record<string, string>;
  /** True once this session's learning was hydrated from the durable store. */
  learningLoaded?: boolean;
  /**
   * Intent pick counts for this identity (clarify taps + capability
   * taps). The session object lives in the channel bots' SessionStore,
   * which is keyed by the VERIFIED identity (WhatsApp sender number /
   * Telegram contact-verified id) and snapshot-restored across restarts
   * — so these signals persist between conversations for the verified
   * identity only, and never exist for an unverified session.
   */
  picks?: Record<string, number>;
  /** Signature of the text whose clarification buttons are on screen. */
  clarifySig?: string;
  /** Full text of a channel-compressed answer, behind «التفاصيل كاملة». */
  pendingFull?: string;
}

/** The channel a guide instance serves — drives answer compression. */
export type GuideChannel = 'whatsapp' | 'telegram';

export interface GuideDeps {
  data: MisterData;
  today: string;
  /** Write adapter; required for write flows. */
  writes?: MisterWrites;
  /** True only for identity-verified sessions (WhatsApp or Telegram). Default false. */
  writesEnabled?: boolean;
  /**
   * Booking-funnel store (mister/funnel.ts). Optional: without it the
   * flows behave exactly as before and nothing is measured. The channel
   * runners build it via buildFunnelStore (in-memory when unconfigured).
   */
  funnel?: FunnelStore;
  /** Clock for flow expiry; defaults to Date.now. Injected in tests. */
  now?: () => number;
  /** Idle time after which an unfinished flow expires. Default 15 minutes. */
  flowTtlMs?: number;
  /**
   * Channel for answer compression (round 3): WhatsApp answers are
   * compressed early (long lists cost attention on a phone chat), with
   * the full text behind a «التفاصيل كاملة» follow-up button; Telegram
   * shows the full text and compresses only very long answers the same
   * way. Unset (tests, web harness) = never compress.
   */
  channel?: GuideChannel;
  /**
   * Durable per-teacher learning store (mister/learning-store.ts).
   * When set, a verified teacher's learned corrections + pick counts
   * are hydrated into the session at its start and written back on
   * every confirmed signal, so they survive across sessions. Unset =
   * the #321 behavior, learning lives and dies with the session.
   */
  learningStore?: LearningStore;
}

export const DEFAULT_FLOW_TTL_MS = 15 * 60 * 1000;
const BACK_WORDS = ['رجوع', 'ارجع', 'back'];

const MENU_WORDS = ['القايمه', 'ابدا', 'الرئيسيه', 'menu'];
const ADD_STUDENT_WORDS = ['ضيف طالب', 'اضف طالب', 'أضف طالب', 'طالب جديد', 'اضافه طالب'];
const ADD_GROUP_WORDS = ['ضيف مجموعه', 'اضف مجموعه', 'أضف مجموعة', 'مجموعه جديده', 'اضافه مجموعه'];
const ADD_SESSION_WORDS = ['ضيف حصه', 'اضف حصه', 'أضف حصة', 'حصه اضافيه', 'حصة إضافية', 'حصه جديده', 'اعمل حصه'];

/**
 * Which funnel family a flow kind belongs to (mister/funnel.ts). Only the
 * three write flows are measured "bookings"; the ask-student and report
 * compare flows are lookups, not conversions, and stay unmeasured.
 */
function flowFamilyOf(flow: GuideFlow): FunnelFlow | undefined {
  if (flow.kind.startsWith('add_student')) return 'add_student';
  if (flow.kind.startsWith('add_group')) return 'add_group';
  if (flow.kind.startsWith('add_session')) return 'add_session';
  return undefined;
}

/** Capability-button → intent name, for pick counting. */
const CAP_PICKS: Record<string, string> = {
  'cap:late_payers': 'late_payers',
  'cap:absent_today': 'absent_today',
  'cap:schedule_today': 'schedule_today',
  'cap:capacity': 'capacity',
  'cap:daily': 'daily_summary',
  'cap:count': 'count',
  'cap:schedule': 'schedule',
};

export class MisterGuide {
  private bot: MisterBot;
  private data: MisterData;
  private today: string;
  private writes?: MisterWrites;
  private writesEnabled: boolean;
  private funnel?: FunnelStore;
  private now: () => number;
  private flowTtlMs: number;
  private channel?: GuideChannel;
  private learningStore?: LearningStore;

  constructor(deps: GuideDeps) {
    this.bot = new MisterBot({ data: deps.data, today: deps.today });
    this.data = deps.data;
    this.today = deps.today;
    this.writes = deps.writes;
    this.writesEnabled = deps.writesEnabled === true;
    this.funnel = deps.funnel;
    this.now = deps.now ?? (() => Date.now());
    this.flowTtlMs = deps.flowTtlMs ?? DEFAULT_FLOW_TTL_MS;
    this.channel = deps.channel;
    this.learningStore = deps.learningStore;
  }

  // ---------- booking-funnel measurement (mister/funnel.ts) ----------

  /**
   * Record one funnel event for the session's open flow. Measurement is
   * keyed by the VERIFIED teacher id on the session plus this guide's
   * channel; when any key is missing (no store wired, no channel, an
   * unverified session, a non-booking flow) the flow simply runs
   * unmeasured — measurement never gates behavior.
   */
  private recordFunnel(
    session: GuideSession,
    kind: FunnelEventKind,
    flow: GuideFlow,
    extra?: { reason?: FunnelAbandonReason },
  ): void {
    const store = this.funnel;
    const teacherId = session.teacherId;
    const fam = flowFamilyOf(flow);
    if (!store || !this.channel || !teacherId || !fam) return;
    try {
      store.record({
        teacherId,
        channel: this.channel,
        day: this.today,
        flow: fam,
        kind,
        step: flow.kind,
        ...(extra?.reason ? { reason: extra.reason } : {}),
      });
    } catch (e) {
      // Best-effort by design: a broken metrics store must never break
      // the teacher's conversation. The failure is logged, not swallowed
      // (AGENTS.md: every caught error gets a visible fate).
      console.error(`funnel record failed (${kind}/${fam}): ${(e as Error).message}`);
    }
  }

  /** Today's funnel for the session's teacher, as the reports menu shows it. */
  private funnelText(session: GuideSession): string {
    if (!this.funnel || !session.teacherId) return 'قياس تحويل الحجوزات مش مفعّل في الجلسة دي.';
    const events = this.funnel.list({ teacherId: session.teacherId, day: this.today });
    return funnelReportText(summarizeFunnel(events), 'النهارده');
  }

  // ---------- channel-aware answer compression ----------

  /**
   * Post-process a finished answer for the serving channel. Only plain
   * answers compress (a text plus at most the «القائمة» button): menus,
   * pickers, clarification buttons and flow steps pass through
   * untouched, and nothing compresses while a flow is open. The full
   * text is kept on the session behind a «📄 التفاصيل كاملة» button
   * (more:full) — compression never loses content, it defers it.
   */
  private present(session: GuideSession, r: BotReply): BotReply {
    if (!this.channel || session.flow || r.intent === 'detail') return r;
    const flat = (r.buttons ?? []).flat();
    const menuOnly = flat.length === 0 || (flat.length === 1 && flat[0].data === 'menu');
    if (!menuOnly) return r;
    const limit = this.channel === 'whatsapp' ? 4 : 10;
    const keep = this.channel === 'whatsapp' ? 3 : 6;
    const lines = r.text.split('\n');
    if (lines.length <= limit) return r;
    session.pendingFull = r.text;
    return {
      intent: r.intent,
      text: lines.slice(0, keep).join('\n') + `\n… ولسه في ${lines.length - keep} سطر`,
      buttons: [[btn('📄 التفاصيل كاملة', 'more:full')], [btn('🏠 القائمة', 'menu')]],
      presentation: 'buttons',
    };
  }

  /**
   * Record an intent pick for this identity (clarify/capability taps).
   * bumpPick is called from exactly the two confirmed-signal points of
   * #321 — a resolved clarification tap and a capability tap — so
   * persisting here writes back on confirmed signals only, under the
   * very same conditions; nothing new is learned by persisting.
   */
  private bumpPick(session: GuideSession, intent: string): void {
    session.picks ??= {};
    session.picks[intent] = (session.picks[intent] ?? 0) + 1;
    this.persistLearning(session);
  }

  // ---------- durable learning (mister/learning-store.ts) ----------

  /**
   * Hydrate the session's learned corrections + pick counts from the
   * teacher's durable row — once per session, at its first guided
   * interaction. Only the session's OWN verified teacher id is ever
   * looked up, so one teacher's learning can never leak into another's
   * session. Entries the session already holds win (they are newer);
   * pick counts merge by max, so a snapshot-restored session never
   * double-counts what the store already has.
   */
  private hydrateLearning(session: GuideSession): void {
    if (!this.learningStore || !session.teacherId || session.learningLoaded) return;
    session.learningLoaded = true;
    const stored = this.learningStore.get(session.teacherId);
    if (!stored) return;
    session.learned = { ...stored.learned, ...(session.learned ?? {}) };
    const picks: Record<string, number> = { ...stored.picks };
    for (const [k, v] of Object.entries(session.picks ?? {})) picks[k] = Math.max(picks[k] ?? 0, v);
    session.picks = picks;
  }

  /** Write the session's full learning state back to the durable store. */
  private persistLearning(session: GuideSession): void {
    if (!this.learningStore || !session.teacherId) return;
    this.learningStore.record(session.teacherId, {
      learned: { ...(session.learned ?? {}) },
      picks: { ...(session.picks ?? {}) },
    });
  }

  // ---------- flow lifecycle: start / touch / expiry ----------

  /** Put the session into a flow and stamp the expiry clock. */
  private setFlow(session: GuideSession, flow: GuideFlow): void {
    const prev = session.flow;
    session.flow = flow;
    session.flowTouchedAt = this.now();
    // A transition inside an already-open flow (forward OR back) is a
    // funnel step. Flow STARTS pass through here with no previous flow
    // and are recorded by the start methods themselves.
    if (prev && prev.kind !== flow.kind) this.recordFunnel(session, 'booking_step', flow);
  }

  private clearFlow(session: GuideSession): void {
    session.flow = undefined;
    session.flowTouchedAt = undefined;
  }

  /**
   * Expiry gate, checked at the top of every entry point: a flow left
   * idle past the TTL is dropped and the user is told plainly — no stale
   * half-finished state may ever be confirmed by accident later.
   * Activity inside a flow slides the window (each handled step touches).
   */
  private expiredReply(session: GuideSession): BotReply | undefined {
    if (!session.flow) return undefined;
    const touched = session.flowTouchedAt;
    if (touched !== undefined && this.now() - touched > this.flowTtlMs) {
      // The flow died unfinished by idle expiry — a funnel abandonment.
      this.recordFunnel(session, 'booking_abandoned', session.flow, { reason: 'expired' });
      this.clearFlow(session);
      const buttons = this.menuButtons();
      return {
        intent: 'session_expired',
        text: 'انتهت الجلسة — العملية اللي كنت بدأتها اتقفلت عشان عدّى وقت من غير نشاط. ابدأ من جديد من القائمة:',
        buttons,
        presentation: presentationForCount(buttons.flat().length),
      };
    }
    session.flowTouchedAt = this.now();
    return undefined;
  }

  // ---------- shared building blocks ----------

  private menuButtons() {
    const rows = [
      [btn('💰 المتأخرين في الدفع', 'cap:late_payers'), btn('📋 ملخص اليوم', 'cap:daily')],
      [btn('🚫 غياب النهارده', 'cap:absent_today'), btn('📅 جدول النهارده', 'cap:schedule_today')],
      [btn('👥 عدد الطلاب', 'cap:count'), btn('📋 الجدول كله', 'cap:schedule')],
      [btn('🪑 الأماكن الفاضية', 'cap:capacity'), btn('🔎 اسأل عن طالب', 'cap:ask_student')],
      [btn('📊 التقارير', 'cap:reports')],
    ];
    if (this.writesEnabled) rows.push([btn('➕ أضف طالب', 'flow:add_student'), btn('➕ أضف مجموعة', 'flow:add_group')]);
    return rows;
  }

  menu(text = 'أهلاً يا مستر! اختار من الأزرار، أو اكتب سؤالك:'): BotReply {
    const buttons = this.menuButtons();
    return { intent: 'menu', text, buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private withMenu(r: { text: string; intent: string }): BotReply {
    return { ...r, buttons: [[btn('🏠 القائمة', 'menu')]], presentation: 'buttons' };
  }

  /** Wrap an engine step view as a guide reply. */
  private step(intent: string, view: StepView): BotReply {
    return { intent, text: view.text, buttons: view.buttons, presentation: view.presentation };
  }

  /** Footer row for flow steps: back (when a previous step exists) + cancel. */
  private navFooter(back: boolean): { label: string; data: string }[][] {
    const row = [];
    if (back) row.push(btn('⬅️ رجوع', 'nav:back'));
    row.push(btn('❌ إلغاء', 'nav:cancel'));
    return [row];
  }

  private groupPicker(prefix: string, includeAll: boolean, prompt: string, page = 0, back = false): BotReply {
    const options = this.data.groups().map((g) => ({ label: g.name, data: `${prefix}:${g.id}` }));
    if (includeAll) options.push({ label: 'الكل', data: `${prefix}:all` });
    const view = viewStep({
      prompt, options, columns: 1, page,
      footer: this.navFooter(back),
      pageData: (p) => `${prefix}:pg:${p}`,
    });
    return this.step('pick_group', view);
  }

  /** Reports submenu: comparison + ranged collection + ranged homework + booking funnel. */
  private reportsMenu(): BotReply {
    const buttons = [
      [btn('⚖️ قارن بين مجموعتين', 'rep:start_compare')],
      [btn('💰 تحصيل بنطاق زمني', 'rep:start_collection')],
      [btn('📝 واجبات بنطاق أسبوعي', 'rep:start_homework')],
    ];
    // The funnel report exists only when a funnel store is wired (the
    // channel runners always wire one; a bare guide keeps the old menu).
    if (this.funnel) buttons.push([btn('📈 تحويل الحجوزات', 'rep:start_funnel')]);
    buttons.push([btn('🏠 القائمة', 'menu')]);
    return { intent: 'reports_menu', text: 'التقارير — اختار التقرير:', buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private collectionRangeStep(): BotReply {
    return this.step('report_range', viewStep({
      prompt: 'تحصيل أنهي فترة؟',
      options: (Object.keys(COLLECTION_RANGE_LABELS) as CollectionRange[]).map((r) => ({ label: COLLECTION_RANGE_LABELS[r], data: `rep:col:${r}` })),
      columns: 2,
      footer: [[btn('⬅️ رجوع', 'cap:reports')]],
    }));
  }

  private homeworkRangeStep(): BotReply {
    return this.step('report_range', viewStep({
      prompt: 'واجبات أنهي فترة؟',
      options: (Object.keys(HOMEWORK_RANGE_LABELS) as HomeworkRange[]).map((r) => ({ label: HOMEWORK_RANGE_LABELS[r], data: `rep:hw:${r}` })),
      columns: 3,
      footer: [[btn('⬅️ رجوع', 'cap:reports')]],
    }));
  }

  /** Re-render a picker page for a stateless read picker (cnt/sch) after a page tap. */
  private groupPickerPage(prefix: string, page: number): BotReply {
    if (prefix === 'cnt') return this.groupPicker('cnt', true, 'عدد طلاب أنهي مجموعة؟', page);
    return this.groupPicker('sch', true, 'جدول أنهي مجموعة؟', page);
  }

  private groupName(id: string): string {
    return this.data.groups().find((g) => g.id === id)?.name ?? '؟';
  }

  private nameOf(sid: string): string {
    return this.data.students().find((s) => s.id === sid)?.name ?? '؟';
  }

  // ---------- text input ----------

  handleText(session: GuideSession, rawText: string): BotReply {
    return this.present(session, this.handleTextInner(session, rawText));
  }

  private handleTextInner(session: GuideSession, rawText: string): BotReply {
    const expired = this.expiredReply(session);
    if (expired) return expired;
    this.hydrateLearning(session);
    const text = rawText.trim();
    const flow = session.flow;
    if (flow) return this.flowText(session, flow, text);

    const n = normalize(text);
    if (!text || MENU_WORDS.includes(n)) return this.menu();
    if (this.writesEnabled && ADD_STUDENT_WORDS.some((w) => n.includes(normalize(w)))) return this.startAddStudent(session);
    if (this.writesEnabled && ADD_GROUP_WORDS.some((w) => n.includes(normalize(w)))) return this.startAddGroup(session);
    if (this.writesEnabled && ADD_SESSION_WORDS.some((w) => n.includes(normalize(w)))) return this.startAddSession(session);

    const r = this.bot.reply(text, { lastIntent: session.lastIntent, learned: session.learned, picks: session.picks });
    if (r.intent === 'greet') return this.menu(r.text);
    if (r.intent === 'clarify' && r.clarify?.length) {
      // Ranked clarification: one button per candidate intent (≤ 3 by
      // classifier construction — fits the WhatsApp button limit), each
      // tap re-asks with that intent's canonical example. The asked
      // text's signature is remembered: if the user picks one, the
      // session LEARNS the correction and a similar re-ask routes
      // directly next time.
      session.clarifySig = textSignature(text);
      const buttons = r.clarify.map((cand) => [btn(cand.label, `clar:${cand.name}`)]);
      buttons.push([btn('🏠 القائمة', 'menu')]);
      return { intent: 'clarify', text: r.text, buttons, presentation: presentationForCount(buttons.flat().length) };
    }
    session.clarifySig = undefined;
    if (r.intent === 'fallback') {
      const buttons = this.menuButtons();
      return { intent: 'fallback', text: 'مفهمتش. اختار من الأزرار دي، أو اسألني بصياغة تانية:', buttons, presentation: presentationForCount(buttons.flat().length) };
    }
    session.lastIntent = r.intent.startsWith('compound:') ? r.intent.slice('compound:'.length).split('+')[0] : r.intent;
    return this.withMenu(r);
  }

  private flowText(session: GuideSession, flow: GuideFlow, text: string): BotReply {
    // Cancel words work at every step.
    if (isNo(text) && flow.kind !== 'add_student_confirm' && flow.kind !== 'add_group_confirm' && flow.kind !== 'add_session_confirm') return this.cancel(session);
    // A typed «رجوع» goes one step back, exactly like the back button.
    if (BACK_WORDS.includes(normalize(text))) {
      const r = this.back(session, flow);
      if (r) return r;
    }

    switch (flow.kind) {
      case 'ask_student_name': {
        this.clearFlow(session);
        if (!text) return this.reprompt(session, flow, 'اكتب اسم الطالب:');
        return this.withMenu(this.bot.reply(`حضور ${text}`));
      }
      case 'add_student_name': {
        const name = this.cleanName(text);
        if (!name) return this.reprompt(session, flow, 'اكتب اسم الطالب الجديد:');
        this.setFlow(session, { kind: 'add_student_phone', name, groupId: flow.groupId });
        return {
          intent: 'flow_step',
          text: `تمام، الطالب «${name}» في «${this.groupName(flow.groupId)}». اكتب رقم تليفونه (اختياري):`,
          buttons: [[btn('⏭️ تخطي', 'pick:skip_phone')], [btn('⬅️ رجوع', 'nav:back'), btn('❌ إلغاء', 'nav:cancel')]],
        };
      }
      case 'add_group_name': {
        const name = this.cleanName(text);
        if (!name) return this.reprompt(session, flow, 'اكتب اسم المجموعة الجديدة:');
        this.setFlow(session, { kind: 'add_group_billing', name });
        return this.step('flow_step', this.billingButtons(`تمام، المجموعة «${name}». نظام الدفع إيه؟`));
      }
      case 'add_student_phone': {
        const digits = normalize(text).replace(/[^0-9]/g, '');
        if (digits.length < 7 || digits.length > 15) return this.reprompt(session, flow, 'الرقم شكله مش مظبوط. اكتب رقم تليفون الطالب، أو دوس «تخطي»:');
        this.setFlow(session, { kind: 'add_student_confirm', name: flow.name, groupId: flow.groupId, phone: digits });
        return this.studentConfirm(session.flow as Extract<GuideFlow, { kind: 'add_student_confirm' }>);
      }
      case 'add_student_confirm':
      case 'add_group_confirm':
      case 'add_session_confirm': {
        if (isYes(text)) return this.confirm(session, flow);
        if (isNo(text)) return this.cancel(session);
        return this.reprompt(session, flow, 'دوس «أيوه» للتأكيد أو «لا» للإلغاء:');
      }
      default:
        // Picker steps accept buttons only — typed text re-sends the choices.
        return this.reprompt(session, flow, 'اختار من الأزرار 👇');
    }
  }

  // ---------- button input ----------

  handleCallback(session: GuideSession, data: string): BotReply {
    return this.present(session, this.handleCallbackInner(session, data));
  }

  private handleCallbackInner(session: GuideSession, data: string): BotReply {
    const expired = this.expiredReply(session);
    if (expired) return expired;
    this.hydrateLearning(session);
    if (data === 'menu') {
      // Leaving to the menu with a flow still open ends that flow
      // unfinished — a funnel abandonment (explicit exit).
      if (session.flow) this.recordFunnel(session, 'booking_abandoned', session.flow, { reason: 'cancel' });
      this.clearFlow(session);
      return this.menu();
    }
    if (data === 'more:full') {
      // The full text behind a channel-compressed answer.
      const full = session.pendingFull;
      session.pendingFull = undefined;
      if (!full) return this.menu();
      return { intent: 'detail', text: full, buttons: [[btn('🏠 القائمة', 'menu')]], presentation: 'buttons' };
    }
    if (data === 'nav:cancel') return this.cancel(session);
    if (data === 'nav:back' && session.flow) {
      const r = this.back(session, session.flow);
      if (r) return r;
    }

    const flow = session.flow;
    if (flow) {
      const r = this.flowCallback(session, flow, data);
      if (r) return r;
      return this.reprompt(session, flow, 'عندك خطوة شغالة — كمّلها أو دوس رجوع أو إلغاء:');
    }

    if (data === 'cap:reports') return this.reportsMenu();
    if (data === 'rep:start_compare') {
      this.setFlow(session, { kind: 'report_compare_a' });
      return this.groupPicker('rep:cmpa', false, 'قارن بين مجموعتين — اختار الأولى:');
    }
    if (data === 'rep:start_collection') return this.collectionRangeStep();
    if (data === 'rep:start_homework') return this.homeworkRangeStep();
    if (data === 'rep:start_funnel') return this.withMenu({ intent: 'funnel_summary', text: this.funnelText(session) });
    if (data.startsWith('rep:col:')) {
      const range = data.slice('rep:col:'.length) as CollectionRange;
      if (range in COLLECTION_RANGE_LABELS) return this.withMenu({ intent: 'collection_summary', text: collectionText(this.data, this.today, range) });
      return this.reportsMenu();
    }
    if (data.startsWith('rep:hw:')) {
      const range = data.slice('rep:hw:'.length) as HomeworkRange;
      if (range in HOMEWORK_RANGE_LABELS) return this.withMenu({ intent: 'homework_summary', text: homeworkRangeText(this.data, this.today, range, (sid) => this.nameOf(sid)) });
      return this.reportsMenu();
    }
    const capPick = CAP_PICKS[data];
    if (capPick) this.bumpPick(session, capPick);
    if (data === 'cap:late_payers') return this.withMenu(this.bot.reply('مين متأخر في الدفع؟'));
    if (data === 'cap:absent_today') return this.withMenu(this.bot.reply('مين غايب النهارده؟'));
    if (data === 'cap:schedule_today') return this.withMenu(this.bot.reply('جدول النهارده'));
    if (data === 'cap:capacity') return this.withMenu(this.bot.reply('فاضل كام مكان؟'));
    if (data === 'cap:daily') return this.withMenu(this.bot.reply('ملخص اليوم'));
    if (data.startsWith('clar:')) {
      const name = data.slice('clar:'.length);
      const example = MISTER_INTENT_EXAMPLES[name];
      if (example) {
        // Learn the correction: the asked text's signature → this
        // intent, and count the pick for the identity. A similar
        // re-ask routes here directly next time.
        if (session.clarifySig) {
          session.learned ??= {};
          session.learned[session.clarifySig] = name;
          session.clarifySig = undefined;
        }
        this.bumpPick(session, name);
        return this.withMenu(this.bot.reply(example));
      }
      return this.menu('اختيار مش معروف. دي القائمة:');
    }
    if (data === 'cap:count') return this.groupPicker('cnt', true, 'عدد طلاب أنهي مجموعة؟');
    if (data === 'cap:schedule') return this.groupPicker('sch', true, 'جدول أنهي مجموعة؟');
    if (data === 'cap:ask_student') {
      this.setFlow(session, { kind: 'ask_student_name' });
      return { intent: 'flow_step', text: 'اكتب اسم الطالب:', buttons: [[btn('❌ إلغاء', 'nav:cancel')]] };
    }
    if (data.startsWith('cnt:pg:')) return this.groupPickerPage('cnt', Number(data.slice(7)));
    if (data.startsWith('sch:pg:')) return this.groupPickerPage('sch', Number(data.slice(7)));
    if (data.startsWith('cnt:')) return this.withMenu(this.countAnswer(data.slice(4)));
    if (data.startsWith('sch:')) return this.withMenu(this.scheduleAnswer(data.slice(4)));
    if (data === 'flow:add_student') {
      if (!this.writesEnabled) return this.withMenu({ intent: 'write_request', text: 'الإضافة متاحة من واتساب بعد التحقق برقم تليفونك. من هنا أنا للقراءة والاستعلام بس.' });
      return this.startAddStudent(session);
    }
    if (data === 'flow:add_group') {
      if (!this.writesEnabled) return this.withMenu({ intent: 'write_request', text: 'الإضافة متاحة من واتساب بعد التحقق برقم تليفونك. من هنا أنا للقراءة والاستعلام بس.' });
      return this.startAddGroup(session);
    }
    if (data === 'flow:add_session') {
      if (!this.writesEnabled) return this.withMenu({ intent: 'write_request', text: 'الإضافة متاحة من واتساب بعد التحقق برقم تليفونك. من هنا أنا للقراءة والاستعلام بس.' });
      return this.startAddSession(session);
    }
    return this.menu('اختيار مش معروف. دي القائمة:');
  }

  private flowCallback(session: GuideSession, flow: GuideFlow, data: string): BotReply | undefined {
    switch (flow.kind) {
      case 'add_student_group': {
        if (data.startsWith('pick:group:pg:')) {
          return this.groupPicker('pick:group', false, 'هنضيف طالب جديد. اختار مجموعته:', Number(data.slice('pick:group:pg:'.length)));
        }
        if (!data.startsWith('pick:group:')) return undefined;
        const groupId = data.slice('pick:group:'.length);
        if (!this.data.groups().some((g) => g.id === groupId)) return undefined;
        this.setFlow(session, { kind: 'add_student_name', groupId });
        return {
          intent: 'flow_step',
          text: `المجموعة: «${this.groupName(groupId)}». اكتب اسم الطالب:`,
          buttons: this.navFooter(true),
        };
      }
      case 'add_student_phone': {
        if (data !== 'pick:skip_phone') return undefined;
        this.setFlow(session, { kind: 'add_student_confirm', name: flow.name, groupId: flow.groupId });
        return this.studentConfirm(session.flow as Extract<GuideFlow, { kind: 'add_student_confirm' }>);
      }
      case 'add_group_billing': {
        if (!data.startsWith('pick:billing:')) return undefined;
        const billing = data.slice('pick:billing:'.length) as GroupBilling;
        if (billing !== 'monthly' && billing !== 'per_session') return undefined;
        this.setFlow(session, { kind: 'add_group_price', name: flow.name, billing });
        return this.step('flow_step', this.priceButtons(`نظام الدفع: ${BILLING_LABELS[billing]}. اختار السعر:`, billing));
      }
      case 'add_group_price': {
        if (!data.startsWith('pick:price:')) return undefined;
        const price = Number(data.slice('pick:price:'.length));
        if (!PRICES[flow.billing].includes(price)) return undefined;
        this.setFlow(session, { kind: 'add_group_day', name: flow.name, billing: flow.billing, price });
        return this.step('flow_step', this.dayButtons(`السعر: ${price} ج. اختار اليوم:`));
      }
      case 'add_group_day': {
        if (!data.startsWith('pick:day:')) return undefined;
        const day = Number(data.slice('pick:day:'.length));
        if (!Number.isInteger(day) || day < 0 || day > 6) return undefined;
        this.setFlow(session, { kind: 'add_group_time', name: flow.name, billing: flow.billing, price: flow.price, day });
        return this.step('flow_step', this.timeButtons(`اليوم: ${DAY_NAMES[day]}. اختار الميعاد:`));
      }
      case 'add_group_time': {
        if (!data.startsWith('pick:time:')) return undefined;
        const idx = Number(data.slice('pick:time:'.length));
        if (!Number.isInteger(idx) || idx < 0 || idx >= TIME_SLOTS.length) return undefined;
        this.setFlow(session, { kind: 'add_group_capacity', name: flow.name, billing: flow.billing, price: flow.price, day: flow.day, time: TIME_SLOTS[idx] });
        return this.step('flow_step', this.capacityButtons(`الميعاد: ${TIME_SLOTS[idx]}. اختار سعة المجموعة (عدد الأماكن):`));
      }
      case 'add_group_capacity': {
        if (!data.startsWith('pick:cap:')) return undefined;
        const capacity = Number(data.slice('pick:cap:'.length));
        if (!CAPACITIES.includes(capacity)) return undefined;
        this.setFlow(session, { kind: 'add_group_confirm', name: flow.name, billing: flow.billing, price: flow.price, day: flow.day, time: flow.time, capacity });
        return this.groupConfirm(session.flow as Extract<GuideFlow, { kind: 'add_group_confirm' }>);
      }
      case 'add_session_group': {
        if (data.startsWith('pick:sess:pg:')) {
          return this.groupPicker('pick:sess', false, 'الحصة الإضافية لمجموعة إيه؟', Number(data.slice('pick:sess:pg:'.length)));
        }
        if (!data.startsWith('pick:sess:')) return undefined;
        const groupId = data.slice('pick:sess:'.length);
        if (!this.data.groups().some((g) => g.id === groupId)) return undefined;
        this.setFlow(session, { kind: 'add_session_date', groupId });
        return this.step('flow_step', this.sessionDateButtons(`المجموعة: «${this.groupName(groupId)}». الحصة يوم إيه؟`));
      }
      case 'add_session_date': {
        if (!data.startsWith('pick:sessdate:')) return undefined;
        const offset = Number(data.slice('pick:sessdate:'.length));
        if (!Number.isInteger(offset) || offset < 0 || offset > 2) return undefined;
        const date = this.addDays(this.today, offset);
        this.setFlow(session, { kind: 'add_session_time', groupId: flow.groupId, date });
        return this.step('flow_step', this.sessionTimeButtons(`اليوم: ${date.slice(8)}/${date.slice(5, 7)}. اختار الميعاد:`));
      }
      case 'add_session_time': {
        if (!data.startsWith('pick:sesstime:')) return undefined;
        const idx = Number(data.slice('pick:sesstime:'.length));
        if (!Number.isInteger(idx) || idx < 0 || idx >= TIME_SLOTS.length) return undefined;
        this.setFlow(session, { kind: 'add_session_confirm', groupId: flow.groupId, date: flow.date, time: TIME_SLOTS[idx] });
        return this.sessionConfirm(session.flow as Extract<GuideFlow, { kind: 'add_session_confirm' }>);
      }
      case 'report_compare_a': {
        if (data.startsWith('rep:cmpa:pg:')) {
          return this.groupPicker('rep:cmpa', false, 'قارن بين مجموعتين — اختار الأولى:', Number(data.slice('rep:cmpa:pg:'.length)));
        }
        if (!data.startsWith('rep:cmpa:')) return undefined;
        const a = data.slice('rep:cmpa:'.length);
        if (!this.data.groups().some((g) => g.id === a)) return undefined;
        this.setFlow(session, { kind: 'report_compare_b', a });
        return this.groupPicker('rep:cmpb', false, `الأولى: «${this.groupName(a)}». اختار التانية:`, 0, true);
      }
      case 'report_compare_b': {
        if (data.startsWith('rep:cmpb:pg:')) {
          return this.groupPicker('rep:cmpb', false, `الأولى: «${this.groupName(flow.a)}». اختار التانية:`, Number(data.slice('rep:cmpb:pg:'.length)), true);
        }
        if (!data.startsWith('rep:cmpb:')) return undefined;
        const b = data.slice('rep:cmpb:'.length);
        if (!this.data.groups().some((g) => g.id === b)) return undefined;
        if (b === flow.a) return this.reprompt(session, flow, 'دي نفس المجموعة الأولى — اختار مجموعة تانية للمقارنة:');
        const a = this.data.groups().find((g) => g.id === flow.a)!;
        const bb = this.data.groups().find((g) => g.id === b)!;
        this.clearFlow(session);
        return this.withMenu({ intent: 'compare_groups', text: compareGroupsText(this.data, a, bb) });
      }
      case 'add_student_confirm':
      case 'add_group_confirm':
      case 'add_session_confirm': {
        if (data === 'cfm:yes') return this.confirm(session, flow);
        if (data === 'cfm:no') return this.cancel(session);
        return undefined;
      }
      default:
        return undefined;
    }
  }

  /**
   * One step back inside a flow: re-render the previous step from the
   * data the flow already carries (nothing is re-asked that a button can
   * re-offer; a name step re-asks the name). First steps have no back —
   * undefined tells the caller to fall through to the reprompt.
   */
  private back(session: GuideSession, flow: GuideFlow): BotReply | undefined {
    switch (flow.kind) {
      case 'add_student_name': {
        this.setFlow(session, { kind: 'add_student_group' });
        return this.groupPicker('pick:group', false, 'هنضيف طالب جديد. اختار مجموعته:');
      }
      case 'add_student_phone': {
        this.setFlow(session, { kind: 'add_student_name', groupId: flow.groupId });
        return { intent: 'flow_step', text: `المجموعة: «${this.groupName(flow.groupId)}». اكتب اسم الطالب:`, buttons: this.navFooter(true) };
      }
      case 'add_student_confirm': {
        this.setFlow(session, { kind: 'add_student_phone', name: flow.name, groupId: flow.groupId });
        return {
          intent: 'flow_step',
          text: `تمام، الطالب «${flow.name}» في «${this.groupName(flow.groupId)}». اكتب رقم تليفونه (اختياري):`,
          buttons: [[btn('⏭️ تخطي', 'pick:skip_phone')], [btn('⬅️ رجوع', 'nav:back'), btn('❌ إلغاء', 'nav:cancel')]],
        };
      }
      case 'add_group_billing': {
        this.setFlow(session, { kind: 'add_group_name' });
        return { intent: 'flow_step', text: 'تمام، هنعمل مجموعة جديدة. اكتب اسمها:', buttons: [[btn('❌ إلغاء', 'nav:cancel')]] };
      }
      case 'add_group_price': {
        this.setFlow(session, { kind: 'add_group_billing', name: flow.name });
        return this.step('flow_step', this.billingButtons(`المجموعة «${flow.name}». نظام الدفع إيه؟`));
      }
      case 'add_group_day': {
        this.setFlow(session, { kind: 'add_group_price', name: flow.name, billing: flow.billing });
        return this.step('flow_step', this.priceButtons(`نظام الدفع: ${BILLING_LABELS[flow.billing]}. اختار السعر:`, flow.billing));
      }
      case 'add_group_time': {
        this.setFlow(session, { kind: 'add_group_day', name: flow.name, billing: flow.billing, price: flow.price });
        return this.step('flow_step', this.dayButtons('اختار اليوم:'));
      }
      case 'add_group_capacity': {
        this.setFlow(session, { kind: 'add_group_time', name: flow.name, billing: flow.billing, price: flow.price, day: flow.day });
        return this.step('flow_step', this.timeButtons('اختار الميعاد:'));
      }
      case 'add_group_confirm': {
        this.setFlow(session, { kind: 'add_group_capacity', name: flow.name, billing: flow.billing, price: flow.price, day: flow.day, time: flow.time });
        return this.step('flow_step', this.capacityButtons('اختار سعة المجموعة (عدد الأماكن):'));
      }
      case 'add_session_date': {
        this.setFlow(session, { kind: 'add_session_group' });
        return this.groupPicker('pick:sess', false, 'الحصة الإضافية لمجموعة إيه؟');
      }
      case 'add_session_time': {
        this.setFlow(session, { kind: 'add_session_date', groupId: flow.groupId });
        return this.step('flow_step', this.sessionDateButtons(`المجموعة: «${this.groupName(flow.groupId)}». الحصة يوم إيه؟`));
      }
      case 'add_session_confirm': {
        this.setFlow(session, { kind: 'add_session_time', groupId: flow.groupId, date: flow.date });
        return this.step('flow_step', this.sessionTimeButtons('اختار الميعاد:'));
      }
      case 'report_compare_b': {
        this.setFlow(session, { kind: 'report_compare_a' });
        return this.groupPicker('rep:cmpa', false, 'قارن بين مجموعتين — اختار الأولى:');
      }
      default:
        return undefined;
    }
  }

  // ---------- flow steps ----------

  private startAddStudent(session: GuideSession): BotReply {
    const flow: GuideFlow = { kind: 'add_student_group' };
    this.setFlow(session, flow);
    this.recordFunnel(session, 'booking_started', flow);
    return this.groupPicker('pick:group', false, 'تمام، هنضيف طالب جديد. اختار مجموعته:');
  }

  private startAddGroup(session: GuideSession): BotReply {
    const flow: GuideFlow = { kind: 'add_group_name' };
    this.setFlow(session, flow);
    this.recordFunnel(session, 'booking_started', flow);
    return { intent: 'flow_start', text: 'تمام، هنعمل مجموعة جديدة. اكتب اسمها:', buttons: [[btn('❌ إلغاء', 'nav:cancel')]] };
  }

  private startAddSession(session: GuideSession): BotReply {
    const flow: GuideFlow = { kind: 'add_session_group' };
    this.setFlow(session, flow);
    this.recordFunnel(session, 'booking_started', flow);
    return this.groupPicker('pick:sess', false, 'تمام، هنعمل حصة إضافية. لمجموعة إيه؟');
  }

  private studentConfirm(flow: Extract<GuideFlow, { kind: 'add_student_confirm' }>): BotReply {
    return this.step('flow_step', viewStep({
      prompt: `تأكيد الإضافة:\n• الطالب: ${flow.name}\n• المجموعة: ${this.groupName(flow.groupId)}\n• التليفون: ${flow.phone ?? '—'}\nأضيفه؟`,
      options: [{ label: '✅ أيوه، أضف', data: 'cfm:yes' }, { label: '❌ لا', data: 'cfm:no' }],
      footer: this.navFooter(true),
    }));
  }

  private groupConfirm(flow: Extract<GuideFlow, { kind: 'add_group_confirm' }>): BotReply {
    return this.step('flow_step', viewStep({
      prompt: `تأكيد الإضافة:\n• المجموعة: ${flow.name}\n• نظام الدفع: ${BILLING_LABELS[flow.billing]}\n• السعر: ${flow.price} ج${flow.billing === 'monthly' ? ' شهريًا' : ' للحصة'}\n• اليوم: ${DAY_NAMES[flow.day]}\n• الميعاد: ${flow.time}\n• السعة: ${flow.capacity} طالب\nأضيفها؟`,
      options: [{ label: '✅ أيوه، أضف', data: 'cfm:yes' }, { label: '❌ لا', data: 'cfm:no' }],
      footer: this.navFooter(true),
    }));
  }

  private sessionConfirm(flow: Extract<GuideFlow, { kind: 'add_session_confirm' }>): BotReply {
    return this.step('flow_step', viewStep({
      prompt: `تأكيد الحصة الإضافية:\n• المجموعة: ${this.groupName(flow.groupId)}\n• اليوم: ${flow.date.slice(8)}/${flow.date.slice(5, 7)}\n• الميعاد: ${flow.time}\nأضيفها؟`,
      options: [{ label: '✅ أيوه، أضف', data: 'cfm:yes' }, { label: '❌ لا', data: 'cfm:no' }],
      footer: this.navFooter(true),
    }));
  }

  private confirm(session: GuideSession, flow: Extract<GuideFlow, { kind: 'add_student_confirm' | 'add_group_confirm' | 'add_session_confirm' }>): BotReply {
    this.clearFlow(session);
    if (!this.writes) return this.menu('الإضافة مش مفعّلة في القناة دي.');
    try {
      if (flow.kind === 'add_student_confirm') {
        const s = this.writes.addStudent({ name: flow.name, groupId: flow.groupId, phone: flow.phone });
        // The write landed — the funnel's completion point.
        this.recordFunnel(session, 'booking_completed', flow);
        const buttons = this.menuButtons();
        return { intent: 'flow_done', text: `تمت إضافة الطالب «${s.name}» في «${this.groupName(s.groupId)}» ✅`, buttons, presentation: presentationForCount(buttons.flat().length) };
      }
      if (flow.kind === 'add_session_confirm') {
        const x = this.writes.addExtraSession({ groupId: flow.groupId, date: flow.date, time: flow.time });
        this.recordFunnel(session, 'booking_completed', flow);
        const buttons = this.menuButtons();
        return { intent: 'flow_done', text: `تمت إضافة حصة إضافية لـ«${this.groupName(x.groupId)}» يوم ${x.date.slice(8)}/${x.date.slice(5, 7)} ${x.time} ✅`, buttons, presentation: presentationForCount(buttons.flat().length) };
      }
      const g = this.writes.addGroup({ name: flow.name, day: flow.day, time: flow.time, capacity: flow.capacity, billing: flow.billing, price: flow.price });
      this.recordFunnel(session, 'booking_completed', flow);
      const buttons = this.menuButtons();
      return { intent: 'flow_done', text: `تمت إضافة المجموعة «${g.name}» — ${BILLING_LABELS[g.billing ?? 'monthly']} ${g.price} ج، ${DAY_NAMES[g.day]} ${g.time} ✅`, buttons, presentation: presentationForCount(buttons.flat().length) };
    } catch (e) {
      // Surfaced to the teacher, never swallowed: the write did not happen.
      const buttons = this.menuButtons();
      return { intent: 'flow_failed', text: `معرفتش أكمل الإضافة (${(e as Error).message}). البيانات زي ما هي، جرّب تاني من القائمة.`, buttons, presentation: presentationForCount(buttons.flat().length) };
    }
  }

  private cancel(session: GuideSession): BotReply {
    const flow = session.flow;
    const had = flow !== undefined;
    // An explicit cancel of an open flow is a funnel abandonment.
    if (flow) this.recordFunnel(session, 'booking_abandoned', flow, { reason: 'cancel' });
    this.clearFlow(session);
    const buttons = this.menuButtons();
    return { intent: 'flow_cancelled', text: had ? 'تمام، لغيت العملية. متعملش حاجة.' : 'تمام.', buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private reprompt(session: GuideSession, flow: GuideFlow, text: string): BotReply {
    // Re-send the current step with its own buttons.
    switch (flow.kind) {
      case 'add_student_group': return { ...this.groupPicker('pick:group', false, text), intent: 'flow_reprompt' };
      case 'add_student_name': return { intent: 'flow_reprompt', text, buttons: this.navFooter(true), presentation: 'buttons' };
      case 'add_student_phone': return { intent: 'flow_reprompt', text, buttons: [[btn('⏭️ تخطي', 'pick:skip_phone')], [btn('⬅️ رجوع', 'nav:back'), btn('❌ إلغاء', 'nav:cancel')]], presentation: 'buttons' };
      case 'add_group_billing': return { ...this.step('flow_reprompt', this.billingButtons(text)) };
      case 'add_group_price': return { ...this.step('flow_reprompt', this.priceButtons(text, flow.billing)) };
      case 'add_group_day': return { ...this.step('flow_reprompt', this.dayButtons(text)) };
      case 'add_group_time': return { ...this.step('flow_reprompt', this.timeButtons(text)) };
      case 'add_group_capacity': return { ...this.step('flow_reprompt', this.capacityButtons(text)) };
      case 'add_student_confirm': return { ...this.studentConfirm(flow), intent: 'flow_reprompt', text: `${text}\n${this.studentConfirm(flow).text}` };
      case 'add_group_confirm': return { ...this.groupConfirm(flow), intent: 'flow_reprompt', text: `${text}\n${this.groupConfirm(flow).text}` };
      case 'add_session_group': return { ...this.groupPicker('pick:sess', false, text), intent: 'flow_reprompt' };
      case 'add_session_date': return { ...this.step('flow_reprompt', this.sessionDateButtons(text)) };
      case 'add_session_time': return { ...this.step('flow_reprompt', this.sessionTimeButtons(text)) };
      case 'add_session_confirm': return { ...this.sessionConfirm(flow), intent: 'flow_reprompt', text: `${text}\n${this.sessionConfirm(flow).text}` };
      case 'report_compare_a': return { ...this.groupPicker('rep:cmpa', false, text), intent: 'flow_reprompt' };
      case 'report_compare_b': return { ...this.groupPicker('rep:cmpb', false, text, 0, true), intent: 'flow_reprompt' };
      default: return { intent: 'flow_reprompt', text, buttons: [[btn('❌ إلغاء', 'nav:cancel')]], presentation: 'buttons' };
    }
  }

  // ---------- answers computed from data (group-scoped) ----------

  private countAnswer(sel: string): { text: string; intent: string } {
    if (sel === 'all') return this.bot.reply('عدد الطلاب');
    const g = this.data.groups().find((x) => x.id === sel);
    if (!g) return { intent: 'count', text: 'المجموعة دي مش موجودة.' };
    const n = this.data.students().filter((s) => s.groupId === g.id).length;
    return { intent: 'count', text: `«${g.name}»: ${n} طالب من ${g.capacity}.` };
  }

  private scheduleAnswer(sel: string): { text: string; intent: string } {
    if (sel === 'all') return this.bot.reply('جدول الحصص');
    const g = this.data.groups().find((x) => x.id === sel);
    if (!g) return { intent: 'schedule', text: 'المجموعة دي مش موجودة.' };
    return { intent: 'schedule', text: `الجدول:\n• ${g.name}: ${DAY_NAMES[g.day]} ${g.time}` };
  }

  // ---------- choice steps (declared, rendered by the engine) ----------

  private billingButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: [
        { label: '🗓️ شهري ثابت', data: 'pick:billing:monthly' },
        { label: '🎫 بالحصة', data: 'pick:billing:per_session' },
      ],
      columns: 2,
      footer: this.navFooter(true),
    });
  }

  private priceButtons(prompt: string, billing: GroupBilling): StepView {
    const suffix = billing === 'monthly' ? ' ج/شهر' : ' ج/حصة';
    return viewStep({
      prompt,
      options: PRICES[billing].map((p) => ({ label: `${p}${suffix}`, data: `pick:price:${p}` })),
      columns: 3,
      footer: this.navFooter(true),
    });
  }

  private dayButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: DAY_NAMES.map((d, i) => ({ label: d, data: `pick:day:${i}` })),
      columns: 3,
      footer: this.navFooter(true),
    });
  }

  private timeButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: TIME_SLOTS.map((t, i) => ({ label: t, data: `pick:time:${i}` })),
      columns: 1,
      footer: this.navFooter(true),
    });
  }

  private capacityButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: CAPACITIES.map((c) => ({ label: `${c}`, data: `pick:cap:${c}` })),
      columns: 3,
      footer: this.navFooter(true),
    });
  }

  private sessionDateButtons(prompt: string): StepView {
    const labels = ['النهارده', 'بكرة', 'بعد بكرة'];
    return viewStep({
      prompt,
      options: labels.map((label, i) => ({ label, data: `pick:sessdate:${i}` })),
      columns: 3,
      footer: this.navFooter(true),
    });
  }

  private sessionTimeButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: TIME_SLOTS.map((t, i) => ({ label: t, data: `pick:sesstime:${i}` })),
      columns: 1,
      footer: this.navFooter(true),
    });
  }

  private addDays(iso: string, days: number): string {
    const d = new Date(iso + 'T12:00:00Z');
    d.setUTCDate(d.getUTCDate() + days);
    return d.toISOString().slice(0, 10);
  }

  private cleanName(text: string): string | undefined {
    const name = text.trim();
    return name && name.length <= MAX_NAME ? name : undefined;
  }
}
