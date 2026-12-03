import { MisterGuide } from '../mister/guide.ts';
import { MisterRolesGuide, type RolesGuideSession } from '../mister/roles-guide.ts';
import { PeopleIdentity, type PeopleDirectory, type Person } from '../mister/people.ts';
import type { MisterData } from '../mister/data.ts';
import type { MisterWrites } from '../mister/writes.ts';
import type { BotReply } from '../core/interactive.ts';
import { normalize } from '../core/normalize.ts';
import {
  PhoneIdentity, type IdentitySession, type TeacherDirectory,
} from '../whatsapp/identity.ts';
import type { TgContact } from './adapter.ts';

/**
 * Mister bot on Telegram, gated by phone identity — FULL PARITY with the
 * WhatsApp channel (owner decision 2026-12-03, reversing the earlier
 * read-only Telegram scope).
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
 *   number), so dictation does not verify here — the teacher is sent back
 *   to the share button. (On WhatsApp dictation works because it is only a
 *   fallback next to the platform-verified sender number.)
 * - Three failed attempts lock verification for the session.
 *
 * After verification the same interactive guide runs with write flows
 * enabled (add student / add group), every write behind an explicit
 * confirmation tap — identical capabilities to WhatsApp.
 *
 * Demo data only: the directory and dataset are the fake demo ones.
 */

export interface TgSession extends IdentitySession, RolesGuideSession {}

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
  /**
   * Multi-role people directory (teacher/student/guardian). When provided,
   * the bot runs in all-roles mode: a verified contact card binds a PERSON,
   * who enters as teacher, student or guardian (docs/ROLES.md). Without it
   * the teacher-only parity gate runs, unchanged.
   */
  people?: PeopleDirectory;
}

const ASK_CONTACT = 'أهلاً بيك في مساعد مستر. عشان أكمل معاك، دوس زرار «📱 مشاركة رقمي» اللي تحت وشارك رقم تليفونك المسجل في مستر:';
const TYPED_NUMBER = 'الرقم المكتوب كتابةً مش إثبات إنه رقمك — أي حد يقدر يكتب أي رقم. دوس زرار «📱 مشاركة رقمي» وشارك جهة اتصالك بنفسك:';
const WRONG_CARD = 'جهة الاتصال دي مش بتاعتك أو مش متأكدة. شارك رقمك إنت من زرار «📱 مشاركة رقمي»:';
const WRONG_NUMBER = 'الرقم ده مش مسجل عندنا. اتأكد إن الرقم اللي شاركته هو المسجل في مستر وحاول تاني:';
const LOCKED = 'اتحاول التحقق 3 مرات من غير ما يظبط. لأمان حسابك وقفت التحقق في المحادثة دي — كلّم إدارة مستر لو محتاج مساعدة.';
const VERIFY_FIRST = 'لازم التحقق برقم التليفون الأول.';

export class TelegramMisterBot {
  private guide: MisterGuide;
  private identity: PhoneIdentity;
  private rolesGuide?: MisterRolesGuide;
  private peopleIdentity?: PeopleIdentity;
  private sessions = new Map<number, TgSession>();

  constructor(deps: TelegramBotDeps) {
    this.guide = new MisterGuide({ data: deps.data, today: deps.today, writes: deps.writes, writesEnabled: true });
    this.identity = new PhoneIdentity(deps.directory);
    if (deps.people) {
      this.rolesGuide = new MisterRolesGuide({ data: deps.data, today: deps.today, writes: deps.writes, people: deps.people });
      this.peopleIdentity = new PeopleIdentity(deps.people);
    }
  }

  sessionFor(chatId: number): TgSession {
    let s = this.sessions.get(chatId);
    if (!s) { s = { attempts: 0 }; this.sessions.set(chatId, s); }
    return s;
  }

  handleText(chatId: number, rawText: string): TgBotReply {
    const session = this.sessionFor(chatId);
    if (this.rolesGuide && session.personId) {
      if (!session.activeRole) return { ...this.rolesGuide.rolePicker(session) };
      return { ...this.rolesGuide.handleText(session, rawText) };
    }
    if (session.teacherId) return { ...this.guide.handleText(session, rawText) };
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };
    // A typed number is not proof on Telegram — never binds, never counts
    // as a directory guess either; the share button is the only route.
    const digits = normalize(rawText).replace(/[^0-9]/g, '');
    if (digits.length >= 7) return { intent: 'identity_typed_number', text: TYPED_NUMBER, keyboard: 'contact' };
    return { intent: 'identity_ask', text: ASK_CONTACT, keyboard: 'contact' };
  }

  handleCallback(chatId: number, data: string): TgBotReply {
    const session = this.sessionFor(chatId);
    if (this.rolesGuide && session.personId) return { ...this.rolesGuide.handleCallback(session, data) };
    if (!session.teacherId) {
      if (session.locked) return { intent: 'identity_locked', text: LOCKED };
      return { intent: 'identity_required', text: `${VERIFY_FIRST} ${ASK_CONTACT}` };
    }
    return { ...this.guide.handleCallback(session, data) };
  }

  handleContact(chatId: number, fromId: number, contact: TgContact): TgBotReply {
    const session = this.sessionFor(chatId);
    if (session.personId) return this.rolesGuide ? { ...this.rolesGuide.menu(session) } : { ...this.guide.menu() };
    if (session.teacherId) return { ...this.guide.menu() };
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };

    // The mandatory check (research 2026-12-03): the card must be the
    // sender's OWN. Missing or mismatched user_id = unverifiable card.
    if (contact.user_id === undefined || contact.user_id !== fromId) {
      const lockedNow = (this.peopleIdentity ?? this.identity).registerFailure(session);
      if (lockedNow) return { intent: 'identity_locked', text: LOCKED };
      return { intent: 'identity_failed', text: WRONG_CARD, keyboard: 'contact' };
    }

    if (this.peopleIdentity) {
      const r = this.peopleIdentity.verifyDictated(session, contact.phone_number);
      if (r.ok) return this.verifiedPeopleReply(session, r.person);
      if (session.locked) return { intent: 'identity_locked', text: LOCKED };
      return { intent: 'identity_failed', text: WRONG_NUMBER, keyboard: 'contact' };
    }

    const r = this.identity.verifyDictated(session, contact.phone_number);
    if (r.ok) return this.verifiedReply(r.teacher.name);
    if (session.locked) return { intent: 'identity_locked', text: LOCKED };
    return { intent: 'identity_failed', text: WRONG_NUMBER, keyboard: 'contact' };
  }

  private verifiedReply(teacherName: string): TgBotReply {
    const menu = this.guide.menu();
    return {
      ...menu,
      intent: 'identity_verified',
      text: `تمام يا ${teacherName}، رقمك اتحقق ✅`,
      keyboard: 'remove',
      followUpText: menu.text,
    };
  }

  private verifiedPeopleReply(session: TgSession, person: Person): TgBotReply {
    const guide = this.rolesGuide!;
    const first = !session.activeRole ? guide.rolePicker(session) : guide.menu(session);
    return {
      ...first,
      intent: 'identity_verified',
      text: `تمام يا ${person.name}، رقمك اتحقق ✅`,
      keyboard: 'remove',
      followUpText: first.text,
    };
  }
}
