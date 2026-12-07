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
import type { TeacherDirectory } from './identity.ts';
import type { WaIncoming } from './adapter.ts';

/**
 * Mister bot on WhatsApp, gated by phone identity — for EVERY role
 * (owner decision 2026-12-03): teacher, student and guardian.
 *
 * Flow: a message arrives from a number -> the number is matched against
 * the person directory (silently, from the sender id; if that fails the
 * person is asked to dictate the registered number). Until a match, the
 * session gets NOTHING: no data, no capabilities, no writes — and a wrong
 * number changes nothing. After a match:
 * - a single-role person lands directly on their role's menu;
 * - a multi-role person first picks which role to act as (button tap);
 * - the teacher role runs the full interactive guide with write flows;
 * - student/guardian roles run the read-only audience guide, scoped to
 *   their own record / their own children only (mister/audience.ts).
 *
 * When no person directory is injected, resolution falls back to the
 * teacher directory (teacher-only profiles) — the pre-roles behavior.
 *
 * Demo dataset only: the dataset is the fake demo one; the directories are
 * injected (the runner wires the layered real-capable sources — see
 * whatsapp/run.ts and docs/WHATSAPP.md step 5).
 */

export interface WaSession extends RoleSession, GuideSession, AudienceSession {
  awaitingPhone?: boolean;
}

export interface WhatsAppBotDeps {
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

const ASK_PHONE = 'أهلاً بيك في مساعد مستر. عشان أكمل معاك، اكتب رقم تليفونك المسجل في مستر:';
const WRONG_NUMBER = 'الرقم ده مش مسجل عندنا. اتأكد إنك كاتب رقم التليفون المسجل في مستر وحاول تاني:';
const LOCKED = 'اتحاول التحقق 3 مرات من غير ما يظبط. لأمان حسابك وقفت التحقق في المحادثة دي — كلّم إدارة مستر لو محتاج مساعدة.';
const VERIFY_FIRST = 'لازم التحقق برقم التليفون الأول.';
const PICK_ROLE = 'إنت مسجل عندنا بأكتر من دور — هتكمل بصفة إيه؟';

export class WhatsAppMisterBot {
  private guide: MisterGuide;
  private audience: AudienceGuide;
  private identity: RoleIdentity;
  private sessions = new SessionStore<WaSession>();

  constructor(deps: WhatsAppBotDeps) {
    this.guide = new MisterGuide({ data: deps.data, today: deps.today, writes: deps.writes, writesEnabled: true, channel: 'whatsapp', learningStore: deps.learningStore, funnel: deps.funnel });
    this.audience = new AudienceGuide({ data: deps.data, today: deps.today });
    this.identity = new RoleIdentity({ persons: deps.persons, teachers: deps.directory });
  }

  sessionFor(phone: string): WaSession {
    let s = this.sessions.get(phone);
    if (!s) { s = { attempts: 0 }; this.sessions.set(phone, s); }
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

  async handle(msg: WaIncoming): Promise<BotReply> {
    const session = this.sessionFor(msg.from);

    if (!session.personId) return this.gate(session, msg);

    // Multi-role person who has not picked a role yet: only role taps count.
    if (!session.activeRole) {
      if (msg.callbackData?.startsWith('role:pick:')) return this.pickRole(session, msg.callbackData);
      return this.rolePicker(session, PICK_ROLE);
    }

    if (msg.callbackData) return this.routeCallback(session, msg.callbackData);
    if (msg.text) return this.routeText(session, msg.text);
    return this.roleHome(session);
  }

  // ---------- routing by active role ----------

  private routeCallback(session: WaSession, data: string): BotReply {
    if (data.startsWith('role:pick:')) return this.pickRole(session, data);
    if (data === 'role:switch') return this.rolePicker(session, PICK_ROLE);
    if (data === 'menu') return this.roleHome(session);
    switch (session.activeRole) {
      case 'teacher': return this.guide.handleCallback(session, data);
      case 'student': return this.audience.handleStudentCallback(session.studentId ?? '', data);
      case 'guardian': return this.audience.handleGuardianCallback(session, session.childrenIds ?? [], data);
      default: return this.rolePicker(session, PICK_ROLE);
    }
  }

  private routeText(session: WaSession, text: string): BotReply {
    switch (session.activeRole) {
      case 'teacher': return this.guide.handleText(session, text);
      case 'student': return this.audience.handleStudentText(session.studentId ?? '', text);
      case 'guardian': return this.audience.handleGuardianText(session, session.childrenIds ?? [], text);
      default: return this.rolePicker(session, PICK_ROLE);
    }
  }

  /** The active role's home menu, with a role-switch button for multi-role persons. */
  private roleHome(session: WaSession): BotReply {
    let home: BotReply;
    switch (session.activeRole) {
      case 'teacher': home = this.guide.menu(); break;
      case 'student': home = this.audience.studentMenu(session.studentId ?? ''); break;
      case 'guardian': home = this.audience.guardianHome(session, session.childrenIds ?? []); break;
      default: return this.rolePicker(session, PICK_ROLE);
    }
    return this.withSwitch(session, home);
  }

  private withSwitch(session: WaSession, reply: BotReply): BotReply {
    if ((session.roles?.length ?? 0) <= 1 || !reply.buttons) return reply;
    const buttons = [...reply.buttons, [btn('🔄 تبديل الدور', 'role:switch')]];
    return { ...reply, buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  // ---------- role picking ----------

  private rolePicker(session: WaSession, prompt: string): BotReply {
    const buttons = (session.roles ?? []).map((r) => [btn(ROLE_LABELS[r], `role:pick:${r}`)]);
    return { intent: 'role_pick', text: prompt, buttons, presentation: presentationForCount(buttons.flat().length) };
  }

  private pickRole(session: WaSession, data: string): BotReply {
    const role = data.slice('role:pick:'.length) as Role;
    // A forged tap for a role the person does not hold changes nothing.
    if (!this.identity.activateRole(session, role)) return this.rolePicker(session, PICK_ROLE);
    session.flow = undefined;
    session.childId = undefined;
    const home = this.roleHome(session);
    return { ...home, intent: 'role_selected' };
  }

  // ---------- identity gate: everything before verification ends here ----------

  private gate(session: WaSession, msg: WaIncoming): BotReply {
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };

    if (!session.awaitingPhone) {
      // First contact: try the sender's own number silently.
      const r = this.identity.verifySender(session, msg.from);
      if (r.ok) return this.afterVerify(session);
      session.awaitingPhone = true;
      return { intent: 'identity_ask', text: ASK_PHONE };
    }

    if (msg.callbackData || !msg.text) return { intent: 'identity_required', text: VERIFY_FIRST + ' ' + ASK_PHONE };

    const r = this.identity.verifyDictated(session, msg.text);
    if (r.ok) {
      session.awaitingPhone = false;
      return this.afterVerify(session);
    }
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };
    return { intent: 'identity_failed', text: WRONG_NUMBER };
  }

  private afterVerify(session: WaSession): BotReply {
    const name = session.personName ?? '';
    if (!session.activeRole) {
      const picker = this.rolePicker(session, PICK_ROLE);
      return { ...picker, intent: 'identity_verified', text: `تمام يا ${name}، رقمك اتحقق ✅\n${PICK_ROLE}` };
    }
    const home = this.roleHome(session);
    return { ...home, intent: 'identity_verified', text: `تمام يا ${name}، رقمك اتحقق ✅\n${home.text}` };
  }
}
