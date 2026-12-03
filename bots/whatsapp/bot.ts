import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import type { MisterData } from '../mister/data.ts';
import type { MisterWrites } from '../mister/writes.ts';
import type { BotReply } from '../core/interactive.ts';
import {
  PhoneIdentity, type IdentitySession, type TeacherDirectory,
} from './identity.ts';
import type { WaIncoming } from './adapter.ts';

/**
 * Mister bot on WhatsApp, gated by phone identity.
 *
 * Flow: a message arrives from a number -> the number is matched against the
 * teacher directory (silently, from the sender id; if that fails the teacher
 * is asked to dictate the registered number). Until a match, the session gets
 * NOTHING: no student data, no capabilities, no writes — and a wrong number
 * changes nothing. After a match, the full interactive guide runs with write
 * flows enabled (add student / add group), every write behind an explicit
 * confirmation tap.
 *
 * Demo data only: the directory and dataset are the fake demo ones.
 */

export interface WaSession extends IdentitySession, GuideSession {
  awaitingPhone?: boolean;
}

export interface WhatsAppBotDeps {
  data: MisterData;
  writes: MisterWrites;
  today: string;
  directory: TeacherDirectory;
}

const ASK_PHONE = 'أهلاً بيك في مساعد مستر. عشان أكمل معاك، اكتب رقم تليفونك المسجل في مستر:';
const WRONG_NUMBER = 'الرقم ده مش مسجل عندنا. اتأكد إنك كاتب رقم التليفون المسجل في مستر وحاول تاني:';
const LOCKED = 'اتحاول التحقق 3 مرات من غير ما يظبط. لأمان حسابك وقفت التحقق في المحادثة دي — كلّم إدارة مستر لو محتاج مساعدة.';
const VERIFY_FIRST = 'لازم التحقق برقم التليفون الأول.';

export class WhatsAppMisterBot {
  private guide: MisterGuide;
  private identity: PhoneIdentity;
  private sessions = new Map<string, WaSession>();

  constructor(deps: WhatsAppBotDeps) {
    this.guide = new MisterGuide({ data: deps.data, today: deps.today, writes: deps.writes, writesEnabled: true });
    this.identity = new PhoneIdentity(deps.directory);
  }

  sessionFor(phone: string): WaSession {
    let s = this.sessions.get(phone);
    if (!s) { s = { attempts: 0 }; this.sessions.set(phone, s); }
    return s;
  }

  async handle(msg: WaIncoming): Promise<BotReply> {
    const session = this.sessionFor(msg.from);

    if (!session.teacherId) return this.gate(session, msg);

    if (msg.callbackData) return this.guide.handleCallback(session, msg.callbackData);
    if (msg.text) return this.guide.handleText(session, msg.text);
    return this.guide.menu();
  }

  /** Identity gate: everything before verification ends here. */
  private gate(session: WaSession, msg: WaIncoming): BotReply {
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };

    if (!session.awaitingPhone) {
      // First contact: try the sender's own number silently.
      const r = this.identity.verifySender(session, msg.from);
      if (r.ok) return this.verifiedReply(r.teacher.name);
      session.awaitingPhone = true;
      return { intent: 'identity_ask', text: ASK_PHONE };
    }

    if (msg.callbackData || !msg.text) return { intent: 'identity_required', text: VERIFY_FIRST + ' ' + ASK_PHONE };

    const r = this.identity.verifyDictated(session, msg.text);
    if (r.ok) {
      session.awaitingPhone = false;
      return this.verifiedReply(r.teacher.name);
    }
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };
    return { intent: 'identity_failed', text: WRONG_NUMBER };
  }

  private verifiedReply(teacherName: string): BotReply {
    const menu = this.guide.menu();
    return { ...menu, intent: 'identity_verified', text: `تمام يا ${teacherName}، رقمك اتحقق ✅\n${menu.text}` };
  }
}
