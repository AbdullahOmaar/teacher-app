import { MisterBot, MISTER_INTENT_EXAMPLES } from './bot.ts';
import type { MisterData } from './data.ts';
import type { MisterWrites } from './writes.ts';
import { btn, type BotReply } from '../core/interactive.ts';
import { viewStep, presentationForCount, type StepView } from '../core/engine.ts';
import { normalize } from '../core/normalize.ts';
import { isYes, isNo } from '../core/intent.ts';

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
const MAX_NAME = 60;

export type GuideFlow =
  | { kind: 'ask_student_name' }
  | { kind: 'add_student_name' }
  | { kind: 'add_student_group'; name: string }
  | { kind: 'add_student_phone'; name: string; groupId: string }
  | { kind: 'add_student_confirm'; name: string; groupId: string; phone?: string }
  | { kind: 'add_group_name' }
  | { kind: 'add_group_day'; name: string }
  | { kind: 'add_group_time'; name: string; day: number }
  | { kind: 'add_group_capacity'; name: string; day: number; time: string }
  | { kind: 'add_group_confirm'; name: string; day: number; time: string; capacity: number }
  | { kind: 'add_session_group' }
  | { kind: 'add_session_date'; groupId: string }
  | { kind: 'add_session_time'; groupId: string; date: string }
  | { kind: 'add_session_confirm'; groupId: string; date: string; time: string };

export interface GuideSession {
  flow?: GuideFlow;
  /** Last routed intent — conversation context for follow-up fragments. */
  lastIntent?: string;
}

export interface GuideDeps {
  data: MisterData;
  today: string;
  /** Write adapter; required for write flows. */
  writes?: MisterWrites;
  /** True only for identity-verified sessions (WhatsApp or Telegram). Default false. */
  writesEnabled?: boolean;
}

const MENU_WORDS = ['القايمه', 'ابدا', 'الرئيسيه', 'menu'];
const ADD_STUDENT_WORDS = ['ضيف طالب', 'اضف طالب', 'أضف طالب', 'طالب جديد', 'اضافه طالب'];
const ADD_GROUP_WORDS = ['ضيف مجموعه', 'اضف مجموعه', 'أضف مجموعة', 'مجموعه جديده', 'اضافه مجموعه'];
const ADD_SESSION_WORDS = ['ضيف حصه', 'اضف حصه', 'أضف حصة', 'حصه اضافيه', 'حصة إضافية', 'حصه جديده', 'اعمل حصه'];

export class MisterGuide {
  private bot: MisterBot;
  private data: MisterData;
  private today: string;
  private writes?: MisterWrites;
  private writesEnabled: boolean;

  constructor(deps: GuideDeps) {
    this.bot = new MisterBot({ data: deps.data, today: deps.today });
    this.data = deps.data;
    this.today = deps.today;
    this.writes = deps.writes;
    this.writesEnabled = deps.writesEnabled === true;
  }

  // ---------- shared building blocks ----------

  private menuButtons() {
    const rows = [
      [btn('💰 المتأخرين في الدفع', 'cap:late_payers'), btn('📋 ملخص اليوم', 'cap:daily')],
      [btn('🚫 غياب النهارده', 'cap:absent_today'), btn('📅 جدول النهارده', 'cap:schedule_today')],
      [btn('👥 عدد الطلاب', 'cap:count'), btn('📋 الجدول كله', 'cap:schedule')],
      [btn('🪑 الأماكن الفاضية', 'cap:capacity'), btn('🔎 اسأل عن طالب', 'cap:ask_student')],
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

  private groupPicker(prefix: string, includeAll: boolean, prompt: string, page = 0): BotReply {
    const options = this.data.groups().map((g) => ({ label: g.name, data: `${prefix}:${g.id}` }));
    if (includeAll) options.push({ label: 'الكل', data: `${prefix}:all` });
    const view = viewStep({
      prompt, options, columns: 1, page,
      footer: [[btn('❌ إلغاء', 'nav:cancel')]],
      pageData: (p) => `${prefix}:pg:${p}`,
    });
    return this.step('pick_group', view);
  }

  /** Re-render a picker page for a stateless read picker (cnt/sch) after a page tap. */
  private groupPickerPage(prefix: string, page: number): BotReply {
    if (prefix === 'cnt') return this.groupPicker('cnt', true, 'عدد طلاب أنهي مجموعة؟', page);
    return this.groupPicker('sch', true, 'جدول أنهي مجموعة؟', page);
  }

  private groupName(id: string): string {
    return this.data.groups().find((g) => g.id === id)?.name ?? '؟';
  }

  // ---------- text input ----------

  handleText(session: GuideSession, rawText: string): BotReply {
    const text = rawText.trim();
    const flow = session.flow;
    if (flow) return this.flowText(session, flow, text);

    const n = normalize(text);
    if (!text || MENU_WORDS.includes(n)) return this.menu();
    if (this.writesEnabled && ADD_STUDENT_WORDS.some((w) => n.includes(normalize(w)))) return this.startAddStudent(session);
    if (this.writesEnabled && ADD_GROUP_WORDS.some((w) => n.includes(normalize(w)))) return this.startAddGroup(session);
    if (this.writesEnabled && ADD_SESSION_WORDS.some((w) => n.includes(normalize(w)))) return this.startAddSession(session);

    const r = this.bot.reply(text, { lastIntent: session.lastIntent });
    if (r.intent === 'greet') return this.menu(r.text);
    if (r.intent === 'clarify' && r.clarify?.length) {
      // Ranked clarification: one button per candidate intent (≤ 3 by
      // classifier construction — fits the WhatsApp button limit), each
      // tap re-asks with that intent's canonical example.
      const buttons = r.clarify.map((cand) => [btn(cand.label, `clar:${cand.name}`)]);
      buttons.push([btn('🏠 القائمة', 'menu')]);
      return { intent: 'clarify', text: r.text, buttons, presentation: presentationForCount(buttons.flat().length) };
    }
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

    switch (flow.kind) {
      case 'ask_student_name': {
        session.flow = undefined;
        if (!text) return this.reprompt(session, flow, 'اكتب اسم الطالب:');
        return this.withMenu(this.bot.reply(`حضور ${text}`));
      }
      case 'add_student_name': {
        const name = this.cleanName(text);
        if (!name) return this.reprompt(session, flow, 'اكتب اسم الطالب الجديد:');
        session.flow = { kind: 'add_student_group', name };
        return this.groupPicker('pick:group', false, `تمام، الطالب «${name}». اختار مجموعته:`);
      }
      case 'add_group_name': {
        const name = this.cleanName(text);
        if (!name) return this.reprompt(session, flow, 'اكتب اسم المجموعة الجديدة:');
        session.flow = { kind: 'add_group_day', name };
        return this.step('flow_step', this.dayButtons(`تمام، المجموعة «${name}». اختار اليوم:`));
      }
      case 'add_student_phone': {
        const digits = normalize(text).replace(/[^0-9]/g, '');
        if (digits.length < 7 || digits.length > 15) return this.reprompt(session, flow, 'الرقم شكله مش مظبوط. اكتب رقم تليفون الطالب، أو دوس «تخطي»:');
        session.flow = { kind: 'add_student_confirm', name: flow.name, groupId: flow.groupId, phone: digits };
        return this.studentConfirm(session.flow);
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
    if (data === 'menu') { session.flow = undefined; return this.menu(); }
    if (data === 'nav:cancel') return this.cancel(session);

    const flow = session.flow;
    if (flow) {
      const r = this.flowCallback(session, flow, data);
      if (r) return r;
      return this.reprompt(session, flow, 'عندك خطوة شغالة — كمّلها أو دوس إلغاء:');
    }

    if (data === 'cap:late_payers') return this.withMenu(this.bot.reply('مين متأخر في الدفع؟'));
    if (data === 'cap:absent_today') return this.withMenu(this.bot.reply('مين غايب النهارده؟'));
    if (data === 'cap:schedule_today') return this.withMenu(this.bot.reply('جدول النهارده'));
    if (data === 'cap:capacity') return this.withMenu(this.bot.reply('فاضل كام مكان؟'));
    if (data === 'cap:daily') return this.withMenu(this.bot.reply('ملخص اليوم'));
    if (data.startsWith('clar:')) {
      const example = MISTER_INTENT_EXAMPLES[data.slice('clar:'.length)];
      if (example) return this.withMenu(this.bot.reply(example));
      return this.menu('اختيار مش معروف. دي القائمة:');
    }
    if (data === 'cap:count') return this.groupPicker('cnt', true, 'عدد طلاب أنهي مجموعة؟');
    if (data === 'cap:schedule') return this.groupPicker('sch', true, 'جدول أنهي مجموعة؟');
    if (data === 'cap:ask_student') {
      session.flow = { kind: 'ask_student_name' };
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
          return this.groupPicker('pick:group', false, `تمام، الطالب «${flow.name}». اختار مجموعته:`, Number(data.slice('pick:group:pg:'.length)));
        }
        if (!data.startsWith('pick:group:')) return undefined;
        const groupId = data.slice('pick:group:'.length);
        if (!this.data.groups().some((g) => g.id === groupId)) return undefined;
        session.flow = { kind: 'add_student_phone', name: flow.name, groupId };
        return {
          intent: 'flow_step',
          text: `المجموعة: «${this.groupName(groupId)}». اكتب رقم تليفون الطالب (اختياري):`,
          buttons: [[btn('⏭️ تخطي', 'pick:skip_phone')], [btn('❌ إلغاء', 'nav:cancel')]],
        };
      }
      case 'add_student_phone': {
        if (data !== 'pick:skip_phone') return undefined;
        session.flow = { kind: 'add_student_confirm', name: flow.name, groupId: flow.groupId };
        return this.studentConfirm(session.flow);
      }
      case 'add_group_day': {
        if (!data.startsWith('pick:day:')) return undefined;
        const day = Number(data.slice('pick:day:'.length));
        if (!Number.isInteger(day) || day < 0 || day > 6) return undefined;
        session.flow = { kind: 'add_group_time', name: flow.name, day };
        return this.step('flow_step', this.timeButtons(`اليوم: ${DAY_NAMES[day]}. اختار الميعاد:`));
      }
      case 'add_group_time': {
        if (!data.startsWith('pick:time:')) return undefined;
        const idx = Number(data.slice('pick:time:'.length));
        if (!Number.isInteger(idx) || idx < 0 || idx >= TIME_SLOTS.length) return undefined;
        session.flow = { kind: 'add_group_capacity', name: flow.name, day: flow.day, time: TIME_SLOTS[idx] };
        return this.step('flow_step', this.capacityButtons(`الميعاد: ${TIME_SLOTS[idx]}. اختار سعة المجموعة (عدد الأماكن):`));
      }
      case 'add_group_capacity': {
        if (!data.startsWith('pick:cap:')) return undefined;
        const capacity = Number(data.slice('pick:cap:'.length));
        if (!CAPACITIES.includes(capacity)) return undefined;
        session.flow = { kind: 'add_group_confirm', name: flow.name, day: flow.day, time: flow.time, capacity };
        return this.groupConfirm(session.flow);
      }
      case 'add_session_group': {
        if (data.startsWith('pick:sess:pg:')) {
          return this.groupPicker('pick:sess', false, 'الحصة الإضافية لمجموعة إيه؟', Number(data.slice('pick:sess:pg:'.length)));
        }
        if (!data.startsWith('pick:sess:')) return undefined;
        const groupId = data.slice('pick:sess:'.length);
        if (!this.data.groups().some((g) => g.id === groupId)) return undefined;
        session.flow = { kind: 'add_session_date', groupId };
        return this.step('flow_step', this.sessionDateButtons(`المجموعة: «${this.groupName(groupId)}». الحصة يوم إيه؟`));
      }
      case 'add_session_date': {
        if (!data.startsWith('pick:sessdate:')) return undefined;
        const offset = Number(data.slice('pick:sessdate:'.length));
        if (!Number.isInteger(offset) || offset < 0 || offset > 2) return undefined;
        const date = this.addDays(this.today, offset);
        session.flow = { kind: 'add_session_time', groupId: flow.groupId, date };
        return this.step('flow_step', this.sessionTimeButtons(`اليوم: ${date.slice(8)}/${date.slice(5, 7)}. اختار الميعاد:`));
      }
      case 'add_session_time': {
        if (!data.startsWith('pick:sesstime:')) return undefined;
        const idx = Number(data.slice('pick:sesstime:'.length));
        if (!Number.isInteger(idx) || idx < 0 || idx >= TIME_SLOTS.length) return undefined;
        session.flow = { kind: 'add_session_confirm', groupId: flow.groupId, date: flow.date, time: TIME_SLOTS[idx] };
        return this.sessionConfirm(session.flow);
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

  // ---------- flow steps ----------

  private startAddStudent(session: GuideSession): BotReply {
    session.flow = { kind: 'add_student_name' };
    return { intent: 'flow_start', text: 'تمام، هنضيف طالب جديد. اكتب اسمه:', buttons: [[btn('❌ إلغاء', 'nav:cancel')]] };
  }

  private startAddGroup(session: GuideSession): BotReply {
    session.flow = { kind: 'add_group_name' };
    return { intent: 'flow_start', text: 'تمام، هنعمل مجموعة جديدة. اكتب اسمها:', buttons: [[btn('❌ إلغاء', 'nav:cancel')]] };
  }

  private startAddSession(session: GuideSession): BotReply {
    session.flow = { kind: 'add_session_group' };
    return this.groupPicker('pick:sess', false, 'تمام، هنعمل حصة إضافية. لمجموعة إيه؟');
  }

  private studentConfirm(flow: Extract<GuideFlow, { kind: 'add_student_confirm' }>): BotReply {
    return this.step('flow_step', viewStep({
      prompt: `تأكيد الإضافة:\n• الطالب: ${flow.name}\n• المجموعة: ${this.groupName(flow.groupId)}\n• التليفون: ${flow.phone ?? '—'}\nأضيفه؟`,
      options: [{ label: '✅ أيوه، أضف', data: 'cfm:yes' }, { label: '❌ لا', data: 'cfm:no' }],
    }));
  }

  private groupConfirm(flow: Extract<GuideFlow, { kind: 'add_group_confirm' }>): BotReply {
    return this.step('flow_step', viewStep({
      prompt: `تأكيد الإضافة:\n• المجموعة: ${flow.name}\n• اليوم: ${DAY_NAMES[flow.day]}\n• الميعاد: ${flow.time}\n• السعة: ${flow.capacity} طالب\nأضيفها؟`,
      options: [{ label: '✅ أيوه، أضف', data: 'cfm:yes' }, { label: '❌ لا', data: 'cfm:no' }],
    }));
  }

  private sessionConfirm(flow: Extract<GuideFlow, { kind: 'add_session_confirm' }>): BotReply {
    return this.step('flow_step', viewStep({
      prompt: `تأكيد الحصة الإضافية:\n• المجموعة: ${this.groupName(flow.groupId)}\n• اليوم: ${flow.date.slice(8)}/${flow.date.slice(5, 7)}\n• الميعاد: ${flow.time}\nأضيفها؟`,
      options: [{ label: '✅ أيوه، أضف', data: 'cfm:yes' }, { label: '❌ لا', data: 'cfm:no' }],
    }));
  }

  private confirm(session: GuideSession, flow: Extract<GuideFlow, { kind: 'add_student_confirm' | 'add_group_confirm' | 'add_session_confirm' }>): BotReply {
    session.flow = undefined;
    if (!this.writes) return this.menu('الإضافة مش مفعّلة في القناة دي.');
    try {
      if (flow.kind === 'add_student_confirm') {
        const s = this.writes.addStudent({ name: flow.name, groupId: flow.groupId, phone: flow.phone });
        const buttons = this.menuButtons();
        return { intent: 'flow_done', text: `تمت إضافة الطالب «${s.name}» في «${this.groupName(s.groupId)}» ✅`, buttons, presentation: presentationForCount(buttons.flat().length) };
      }
      if (flow.kind === 'add_session_confirm') {
        const x = this.writes.addExtraSession({ groupId: flow.groupId, date: flow.date, time: flow.time });
        const buttons = this.menuButtons();
        return { intent: 'flow_done', text: `تمت إضافة حصة إضافية لـ«${this.groupName(x.groupId)}» يوم ${x.date.slice(8)}/${x.date.slice(5, 7)} ${x.time} ✅`, buttons, presentation: presentationForCount(buttons.flat().length) };
      }
      const g = this.writes.addGroup({ name: flow.name, day: flow.day, time: flow.time, capacity: flow.capacity });
      const buttons = this.menuButtons();
      return { intent: 'flow_done', text: `تمت إضافة المجموعة «${g.name}» — ${DAY_NAMES[g.day]} ${g.time} ✅`, buttons, presentation: presentationForCount(buttons.flat().length) };
    } catch (e) {
      // Surfaced to the teacher, never swallowed: the write did not happen.
      const buttons = this.menuButtons();
      return { intent: 'flow_failed', text: `معرفتش أكمل الإضافة (${(e as Error).message}). البيانات زي ما هي، جرّب تاني من القائمة.`, buttons, presentation: presentationForCount(buttons.flat().length) };
    }
  }

  private cancel(session: GuideSession): BotReply {
    const had = session.flow !== undefined;
    session.flow = undefined;
    const buttons = this.menuButtons();
    return { intent: 'flow_cancelled', text: had ? 'تمام، لغيت العملية. متعملش حاجة.' : 'تمام.', buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private reprompt(session: GuideSession, flow: GuideFlow, text: string): BotReply {
    // Re-send the current step with its own buttons.
    switch (flow.kind) {
      case 'add_student_group': return { ...this.groupPicker('pick:group', false, text), intent: 'flow_reprompt' };
      case 'add_group_day': return { ...this.step('flow_reprompt', this.dayButtons(text)) };
      case 'add_group_time': return { ...this.step('flow_reprompt', this.timeButtons(text)) };
      case 'add_group_capacity': return { ...this.step('flow_reprompt', this.capacityButtons(text)) };
      case 'add_student_phone': return { intent: 'flow_reprompt', text, buttons: [[btn('⏭️ تخطي', 'pick:skip_phone')], [btn('❌ إلغاء', 'nav:cancel')]], presentation: 'buttons' };
      case 'add_student_confirm': return { ...this.studentConfirm(flow), intent: 'flow_reprompt', text: `${text}\n${this.studentConfirm(flow).text}` };
      case 'add_group_confirm': return { ...this.groupConfirm(flow), intent: 'flow_reprompt', text: `${text}\n${this.groupConfirm(flow).text}` };
      case 'add_session_group': return { ...this.groupPicker('pick:sess', false, text), intent: 'flow_reprompt' };
      case 'add_session_date': return { ...this.step('flow_reprompt', this.sessionDateButtons(text)) };
      case 'add_session_time': return { ...this.step('flow_reprompt', this.sessionTimeButtons(text)) };
      case 'add_session_confirm': return { ...this.sessionConfirm(flow), intent: 'flow_reprompt', text: `${text}\n${this.sessionConfirm(flow).text}` };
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

  private dayButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: DAY_NAMES.map((d, i) => ({ label: d, data: `pick:day:${i}` })),
      columns: 3,
      footer: [[btn('❌ إلغاء', 'nav:cancel')]],
    });
  }

  private timeButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: TIME_SLOTS.map((t, i) => ({ label: t, data: `pick:time:${i}` })),
      columns: 1,
      footer: [[btn('❌ إلغاء', 'nav:cancel')]],
    });
  }

  private capacityButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: CAPACITIES.map((c) => ({ label: `${c}`, data: `pick:cap:${c}` })),
      columns: 3,
      footer: [[btn('❌ إلغاء', 'nav:cancel')]],
    });
  }

  private sessionDateButtons(prompt: string): StepView {
    const labels = ['النهارده', 'بكرة', 'بعد بكرة'];
    return viewStep({
      prompt,
      options: labels.map((label, i) => ({ label, data: `pick:sessdate:${i}` })),
      columns: 3,
      footer: [[btn('❌ إلغاء', 'nav:cancel')]],
    });
  }

  private sessionTimeButtons(prompt: string): StepView {
    return viewStep({
      prompt,
      options: TIME_SLOTS.map((t, i) => ({ label: t, data: `pick:sesstime:${i}` })),
      columns: 1,
      footer: [[btn('❌ إلغاء', 'nav:cancel')]],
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
