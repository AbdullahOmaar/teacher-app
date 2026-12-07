import { normalizePhone, type Teacher, type TeacherDirectory } from '../whatsapp/identity.ts';

/**
 * Multi-role phone identity for the Mister bots (owner decision 2026-12-03:
 * the bot is for EVERY role, not just the teacher).
 *
 * A phone number resolves to a PERSON and their roles. One person can hold
 * more than one role — a teacher whose own child studies at the center is
 * also a guardian — and then the bot asks which role to start with (button
 * tap) before showing anything role-scoped.
 *
 * The directory is injected through the same pattern as the teacher
 * directory (whatsapp/identity.ts): an interface plus a demo implementation.
 * When no person directory is injected, resolution falls back to the
 * teacher directory and synthesizes a teacher-only profile, so the
 * pre-roles behavior is preserved exactly.
 *
 * Verification discipline mirrors PhoneIdentity: dictated numbers that fail
 * count toward the 3-attempt session lock; platform-verified sender checks
 * (WhatsApp `from`) do not count; a Telegram card that is not the sender's
 * own counts via registerFailure (the channel enforces user_id first).
 */

export type Role = 'teacher' | 'student' | 'guardian';

export const ROLE_LABELS: Record<Role, string> = {
  teacher: '👨‍🏫 مدرس',
  student: '🎓 طالب',
  guardian: '👨‍👧 ولي أمر',
};

export interface PersonProfile {
  /** Stable person id (directory-local). */
  id: string;
  name: string;
  /** Canonical digits, country code first, e.g. 201001234567. */
  phone: string;
  /** Present when the person is a teacher; the teacher's id in the dataset. */
  teacherId?: string;
  /** Present when the person is a student; the student's id in the dataset. */
  studentId?: string;
  /** Student ids of the person's children (guardian role when non-empty). */
  childrenIds: string[];
}

export interface PersonDirectory {
  findByPhone(canonicalPhone: string): PersonProfile | undefined;
}

/** Roles a profile holds, in picker display order. */
export function rolesOf(p: PersonProfile): Role[] {
  const roles: Role[] = [];
  if (p.teacherId) roles.push('teacher');
  if (p.studentId) roles.push('student');
  if (p.childrenIds.length) roles.push('guardian');
  return roles;
}

/**
 * FAKE demo persons — invented names and numbers, test data only.
 * Teacher t1 is the same demo teacher as whatsapp/identity.ts DEMO_TEACHER.
 * Student/guardian ids reference the demo dataset in mister/data.ts.
 */
export const DEMO_PERSONS: PersonProfile[] = [
  { id: 'p-t1', name: 'مستر أحمد سامي', phone: '201001234567', teacherId: 't1', childrenIds: [] },
  { id: 'p-s1', name: 'أحمد سمير', phone: '201010101010', studentId: 's1', childrenIds: [] },
  { id: 'p-s5', name: 'عمر محمود', phone: '201050505050', studentId: 's5', childrenIds: [] },
  { id: 'p-g1', name: 'الحاج محمود حسن', phone: '201060606060', childrenIds: ['s5', 's6'] },
  { id: 'p-g2', name: 'أم أحمد سمير', phone: '201070707070', childrenIds: ['s1'] },
  // Multi-role: a teacher who is also the guardian of student s2.
  { id: 'p-m1', name: 'أستاذ خالد منصور', phone: '201030303030', teacherId: 't2', childrenIds: ['s2'] },
];

export class DemoPersonDirectory implements PersonDirectory {
  private persons: PersonProfile[];
  constructor(persons: PersonProfile[] = DEMO_PERSONS) { this.persons = persons; }
  findByPhone(canonicalPhone: string): PersonProfile | undefined {
    return this.persons.find((p) => p.phone === canonicalPhone);
  }
}

/** Role/identity state carried by a channel session. */
export interface RoleSession {
  /** Set only after the number matched a directory. */
  personId?: string;
  personName?: string;
  /** Roles the verified person holds. */
  roles?: Role[];
  /** The role this conversation is currently acting as. */
  activeRole?: Role;
  /** The person's teacher id from the profile (set at bind, any role state). */
  profileTeacherId?: string;
  /** Teacher id when the teacher role is active (compat with the teacher gate). */
  teacherId?: string;
  teacherName?: string;
  /** Student id when the person holds the student role. */
  studentId?: string;
  /** Children ids when the person holds the guardian role. */
  childrenIds?: string[];
  /** Failed verification attempts in this session. */
  attempts: number;
  /** True after too many failures: verification stops being offered. */
  locked?: boolean;
}

export const MAX_ROLE_VERIFY_ATTEMPTS = 3;

export type RoleVerifyResult =
  | { ok: true; profile: PersonProfile }
  | { ok: false; reason: 'bad_format' | 'unknown_number' | 'locked' };

export class RoleIdentity {
  private persons?: PersonDirectory;
  private teachers: TeacherDirectory;

  constructor(deps: { persons?: PersonDirectory; teachers: TeacherDirectory }) {
    this.persons = deps.persons;
    this.teachers = deps.teachers;
  }

  /** Resolve any raw phone input to a profile, without touching a session. */
  resolve(rawPhone: string): PersonProfile | undefined {
    const phone = normalizePhone(rawPhone);
    if (!phone) return undefined;
    const p = this.persons?.findByPhone(phone);
    if (p) return p;
    const t: Teacher | undefined = this.teachers.findByPhone(phone);
    if (t) return { id: `teacher:${t.id}`, name: t.name, phone: t.phone, teacherId: t.id, childrenIds: [] };
    return undefined;
  }

  /**
   * Verify a dictated number (counts failures toward the lock, exactly like
   * PhoneIdentity.verifyDictated) and bind the person to the session.
   */
  verifyDictated(session: RoleSession, dictated: string): RoleVerifyResult {
    if (session.locked) return { ok: false, reason: 'locked' };
    if (!normalizePhone(dictated)) return this.fail(session, 'bad_format');
    const profile = this.resolve(dictated);
    if (!profile) return this.fail(session, 'unknown_number');
    return this.bind(session, profile);
  }

  /**
   * Verify the number the message itself came from (WhatsApp `from`).
   * Mirrors PhoneIdentity.verifySender: failures here do not count.
   */
  verifySender(session: RoleSession, senderPhone: string): RoleVerifyResult {
    if (session.locked) return { ok: false, reason: 'locked' };
    if (!normalizePhone(senderPhone)) return { ok: false, reason: 'bad_format' };
    const profile = this.resolve(senderPhone);
    if (!profile) return { ok: false, reason: 'unknown_number' };
    return this.bind(session, profile);
  }

  /** Count a failed attempt that produced no candidate number (bad Telegram card). */
  registerFailure(session: RoleSession): boolean {
    session.attempts += 1;
    if (session.attempts >= MAX_ROLE_VERIFY_ATTEMPTS) session.locked = true;
    return session.locked === true;
  }

  /**
   * Activate one of the person's roles on the session. Returns false when
   * the role is not among the person's roles (a forged tap changes nothing).
   * Also maintains the legacy teacherId/teacherName fields while the
   * teacher role is active, and clears them when another role is active.
   */
  activateRole(session: RoleSession, role: Role): boolean {
    if (!session.personId || !session.roles?.includes(role)) return false;
    session.activeRole = role;
    if (role === 'teacher') {
      session.teacherId = session.profileTeacherId;
      session.teacherName = session.personName;
    } else {
      session.teacherId = undefined;
      session.teacherName = undefined;
    }
    return true;
  }

  private fail(session: RoleSession, reason: 'bad_format' | 'unknown_number'): RoleVerifyResult {
    session.attempts += 1;
    if (session.attempts >= MAX_ROLE_VERIFY_ATTEMPTS) session.locked = true;
    return { ok: false, reason };
  }

  private bind(session: RoleSession, profile: PersonProfile): RoleVerifyResult {
    session.personId = profile.id;
    session.personName = profile.name;
    session.roles = rolesOf(profile);
    session.profileTeacherId = profile.teacherId;
    session.studentId = profile.studentId;
    session.childrenIds = [...profile.childrenIds];
    session.attempts = 0;
    session.activeRole = undefined;
    session.teacherId = undefined;
    session.teacherName = undefined;
    // Single-role persons skip the picker: their only role activates at once.
    if (session.roles.length === 1) {
      const role = session.roles[0];
      session.activeRole = role;
      if (role === 'teacher') {
        session.teacherId = profile.teacherId;
        session.teacherName = profile.name;
      }
    }
    return { ok: true, profile };
  }
}
