import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import type { LearningStore } from '../mister/learning-store.ts';
import { AudienceGuide, type AudienceSession } from '../mister/audience.ts';
import {
  RoleIdentity, ROLE_LABELS, type Role, type RoleSession, type PersonDirectory,
} from '../mister/roles.ts';
import type { MisterData } from '../mister/data.ts';
import type { MisterWrites } from '../mister/writes.ts';
import type { FunnelStore } from '../mister/funnel.ts';
import { btn, type BotReply } from '../core/interactive.ts';
import { presentationForCount } from '../core/engine.ts';
import { SessionStore } from '../core/session-store.ts';
import { normalize } from '../core/normalize.ts';
import type { TeacherDirectory } from '../whatsapp/identity.ts';
import type { TgContact } from './adapter.ts';

/**
 * Mister bot on Telegram, gated by phone identity — FULL PARITY with the
 * WhatsApp channel, for EVERY role (teacher, student, guardian).
 *
 * Telegram never hands over a phone number by itself (research 2026-12-03):
 * the only route is the user tapping a request_contact reply-keyboard
 * button and sharing their OWN contact card. The gate therefore works like
 * this:
 *
 * - Until verified, the session gets NOTHING: no data, no capabilities, no
 *   writes — exactly like WhatsApp.
 * - A shared card is accepted only when `contact.user_id === sender id`.
 *   A card without user_id, or with someone else's, is a failed attempt:
 *   forwarding any person's card must never bind their number.
 * - A number TYPED as text is never proof on Telegram (anyone can type any
 *   number), so dictation does not verify here — the user is sent back to
 *   the share button. (On WhatsApp dictation works because it is only a
 *   fallback next to the platform-verified sender number.)
 * - Three failed attempts lock verification for the session; /start
 *   begins a fresh verification round (handleStart) without evicting an
 *   already-verified session.
 *
 * After verification a single-role person lands on their role's menu; a
 * multi-role person first picks a role by tap. The teacher role runs the
 * full interactive guide with write flows; student/guardian roles run the
 * read-only audience guide scoped to their own record / children only.
 *
 * When no person directory is injected, resolution falls back to the
 * teacher directory (teacher-only profiles) — the pre-roles behavior.
 *
 * Demo data only: the directories and dataset are the fake demo ones.
 */

export interface TgSession extends RoleSession, GuideSession, AudienceSession {}

export interface TgBotReply extends BotReply {
  /** Reply-keyboard action for the Telegram adapter. */
  keyboard?: 'contact' | 'remove';
  followUpText?: string;
}

export interface TelegramBotDeps {
  data: MisterData;
  writes: MisterWrites;
  today: string;
  directory: TeacherDirectory;
  /** Multi-role person directory. Optional: without it only teachers resolve. */
  persons?: PersonDirectory;
  /** Durable per-teacher learning store. Optional: without it learning is session-scoped (#321 behavior). */
  learningStore?: LearningStore;
  /** Booking-funnel store for the teacher guide. Optional: unmeasured without it. */
  funnel?: FunnelStore;
}

const ASK_CONTACT = 'أهلاً بيك في مساعد مستر. عشان أكمل معاك، دوس زرار «📱 مشاركة رقمي» اللي تحت وشارك رقم تليفونك المسجل في مستر:';
const TYPED_NUMBER = 'الرقم المكتوب كتابةً مش إثبات إنه رقمك — أي حد يقدر يكتب أي رقم. دوس زرار «📱 مشاركة رقمي» وشارك جهة اتصالك بنفسك:';
const WRONG_CARD = 'جهة الاتصال دي مش بتاعتك أو مش متأكدة. شارك رقمك إنت من زرار «📱 مشاركة رقمي»:';
const WRONG_NUMBER = 'الرقم ده مش مسجل عندنا. اتأكد إن الرقم اللي شاركته هو المسجل في مستر وحاول تاني:';
const LOCKED = 'اتحاول التحقق 3 مرات من غير ما يظبط. لأمان حسابك وقفت التحقق في المحادثة دي — ابعت /start عشان تبدأ محاولة جديدة، وكلّم إدارة مستر لو محتاج مساعدة.';
const VERIFY_FIRST = 'لازم التحقق برقم التليفون الأول.';
const PICK_ROLE = 'إنت مسجل عندنا بأكتر من دور — هتكمل بصفة إيه؟';

export class TelegramMisterBot {
  private guide: MisterGuide;
  private audience: AudienceGuide;
  private identity: RoleIdentity;
  private sessions = new SessionStore<TgSession>();

  constructor(deps: TelegramBotDeps) {
    this.guide = new MisterGuide({ data: deps.data, today: deps.today, writes: deps.writes, writesEnabled: true, channel: 'telegram', learningStore: deps.learningStore, funnel: deps.funnel });
    this.audience = new AudienceGuide({ data: deps.data, today: deps.today });
    this.identity = new RoleIdentity({ persons: deps.persons, teachers: deps.directory });
  }

  sessionFor(chatId: number): TgSession {
    let s = this.sessions.get(String(chatId));
    if (!s) { s = { attempts: 0 }; this.sessions.set(String(chatId), s); }
    return s;
  }

  /** Snapshot every session (JSON) — persist it to resume after a restart. */
  exportSessions(): string {
    return this.sessions.snapshot();
  }

  /** Restore sessions from a snapshot taken by exportSessions. */
  importSessions(json: string): number {
    return this.sessions.restore(json);
  }

  /**
   * /start — the recovery route out of a verification lockout. The adapter
   * routes /start here (see AdapterOptions.onStart); previously it answered
   * with a static text and never touched the session, so a lock was
   * permanent for the life of the process.
   *
   * An UNVERIFIED session gets a fresh round: attempts and lock cleared,
   * then the contact-share ask again. A VERIFIED session keeps its binding
   * (no eviction) and simply lands on its role home.
   */
  handleStart(chatId: number): TgBotReply {
    const session = this.sessionFor(chatId);
    if (session.personId) return this.roleHome(session);
    session.attempts = 0;
    session.locked = false;
    return { intent: 'identity_ask', text: ASK_CONTACT, keyboard: 'contact' };
  }

  handleText(chatId: number, rawText: string): TgBotReply {
    const session = this.sessionFor(chatId);
    if (!session.personId) return this.gateText(session, rawText);
    if (!session.activeRole) return this.rolePicker(session, PICK_ROLE);
    switch (session.activeRole) {
      case 'teacher': return { ...this.guide.handleText(session, rawText) };
      case 'student': return { ...this.audience.handleStudentText(session.studentId ?? '', rawText) };
      case 'guardian': return { ...this.audience.handleGuardianText(session, session.childrenIds ?? [], rawText) };
      default: return this.rolePicker(session, PICK_ROLE);
    }
  }

  handleCallback(chatId: number, data: string): TgBotReply {
    const session = this.sessionFor(chatId);
    if (!session.personId) {
      if (session.locked) return { intent: 'identity_locked', text: LOCKED };
      return { intent: 'identity_required', text: `${VERIFY_FIRST} ${ASK_CONTACT}` };
    }
    if (data.startsWith('role:pick:')) return this.pickRole(session, data);
    if (!session.activeRole) return this.rolePicker(session, PICK_ROLE);
    if (data === 'role:switch') return this.rolePicker(session, PICK_ROLE);
    if (data === 'menu') return this.roleHome(session);
    switch (session.activeRole) {
      case 'teacher': return { ...this.guide.handleCallback(session, data) };
      case 'student': return { ...this.audience.handleStudentCallback(session.studentId ?? '', data) };
      case 'guardian': return { ...this.audience.handleGuardianCallback(session, session.childrenIds ?? [], data) };
      default: return this.rolePicker(session, PICK_ROLE);
    }
  }

  handleContact(chatId: number, fromId: number, contact: TgContact): TgBotReply {
    const session = this.sessionFor(chatId);
    if (session.personId) return this.roleHome(session);
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };

    // The mandatory check (research 2026-12-03): the card must be the
    // sender's OWN. Missing or mismatched user_id = unverifiable card.
    if (contact.user_id === undefined || contact.user_id !== fromId) {
      const lockedNow = this.identity.registerFailure(session);
      if (lockedNow) return { intent: 'identity_locked', text: LOCKED };
      return { intent: 'identity_failed', text: WRONG_CARD, keyboard: 'contact' };
    }

    const r = this.identity.verifyDictated(session, contact.phone_number);
    if (r.ok) return this.afterVerify(session);
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };
    return { intent: 'identity_failed', text: WRONG_NUMBER, keyboard: 'contact' };
  }

  // ---------- identity gate (text path) ----------

  private gateText(session: TgSession, rawText: string): TgBotReply {
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };
    // A typed number is not proof on Telegram — never binds, never counts
    // as a directory guess either; the share button is the only route.
    const digits = normalize(rawText).replace(/[^0-9]/g, '');
    if (digits.length >= 7) return { intent: 'identity_typed_number', text: TYPED_NUMBER, keyboard: 'contact' };
    return { intent: 'identity_ask', text: ASK_CONTACT, keyboard: 'contact' };
  }

  // ---------- role picking / home ----------

  private rolePicker(session: TgSession, prompt: string): TgBotReply {
    const buttons = (session.roles ?? []).map((r) => [btn(ROLE_LABELS[r], `role:pick:${r}`)]);
    return { intent: 'role_pick', text: prompt, buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private pickRole(session: TgSession, data: string): TgBotReply {
    const role = data.slice('role:pick:'.length) as Role;
    // A forged tap for a role the person does not hold changes nothing.
    if (!this.identity.activateRole(session, role)) return this.rolePicker(session, PICK_ROLE);
    session.flow = undefined;
    session.childId = undefined;
    const home = this.roleHome(session);
    return { ...home, intent: 'role_selected' };
  }

  private roleHome(session: TgSession): TgBotReply {
    let home: BotReply;
    switch (session.activeRole) {
      case 'teacher': home = this.guide.menu(); break;
      case 'student': home = this.audience.studentMenu(session.studentId ?? ''); break;
      case 'guardian': home = this.audience.guardianHome(session, session.childrenIds ?? []); break;
      default: return this.rolePicker(session, PICK_ROLE);
    }
    return { ...this.withSwitch(session, home) };
  }

  private withSwitch(session: TgSession, reply: BotReply): BotReply {
    if ((session.roles?.length ?? 0) <= 1 || !reply.buttons) return reply;
    const buttons = [...reply.buttons, [btn('🔄 تبديل الدور', 'role:switch')]];
    return { ...reply, buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private afterVerify(session: TgSession): TgBotReply {
    const name = session.personName ?? '';
    const home: BotReply = !session.activeRole
      ? this.rolePicker(session, PICK_ROLE)
      : this.roleHome(session);
    return {
      ...home,
      intent: 'identity_verified',
      text: `تمام يا ${name}، رقمك اتحقق ✅`,
      keyboard: 'remove',
      followUpText: home.text,
    };
  }
}
