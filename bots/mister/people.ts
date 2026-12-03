import { normalizePhone, MAX_VERIFY_ATTEMPTS, type IdentitySession } from '../whatsapp/identity.ts';

/**
 * Multi-role phone identity for the Mister bots.
 *
 * The bots are NOT teacher-only (owner decision 2026-12-03: «البوت مش
 * للمدرس بس المفروض لكله»): one phone number resolves to ONE person, and a
 * person can hold several roles — teacher, student, guardian. The verified
 * person picks which role to enter with (a button, never typed), and every
 * role sees only its own data:
 *
 * - teacher  -> the full guide (reads + writes after verification),
 * - student  -> reads about THEMSELVES only,
 * - guardian -> reads about THEIR OWN CHILDREN only.
 *
 * The verification mechanics are the same as the teacher-only gate
 * (whatsapp/identity.ts): same attempt counting, same 3-strike session lock,
 * an unknown number gets nothing and learns nothing. This module only widens
 * WHAT a matched number binds: a person plus their roles, instead of just a
 * teacher.
 *
 * Demo directory below is invented test data. In production the directory is
 * the app's people data (teachers / students / guardians phone columns) read
 * through the same interface — see docs/ROLES.md.
 */

export type Role = 'teacher' | 'student' | 'guardian';

export const ROLE_LABELS: Record<Role, string> = {
  teacher: '🧑‍🏫 مدرس',
  student: '🎓 طالب',
  guardian: '👨‍👧 ولي أمر',
};

export interface Person {
  id: string;
  name: string;
  /** Canonical digits, country code first, e.g. 201001234567. */
  phone: string;
  roles: Role[];
  /** When the person is a student: their own student record id. */
  studentId?: string;
  /** When the person is a guardian: the student ids of THEIR children. */
  childrenIds?: string[];
}

export interface PeopleDirectory {
  findByPhone(canonicalPhone: string): Person | undefined;
  findById(id: string): Person | undefined;
}

/** Session fields the multi-role gate and guide share (per channel session). */
export interface RoleSessionFields {
  /** Set only after the number matched the people directory. */
  personId?: string;
  personName?: string;
  /** Roles the verified person holds (copied from the directory record). */
  roles?: Role[];
  /** The role the person chose to enter with. Undefined until picked. */
  activeRole?: Role;
  /** Guardian only: the child currently being viewed. */
  childId?: string;
}

export type PersonVerifyResult =
  | { ok: true; person: Person }
  | { ok: false; reason: 'bad_format' | 'unknown_number' | 'locked' };

/**
 * Verify a number against the people directory and bind the session to the
 * person. Mirrors PhoneIdentity's rules exactly (attempt counting, lock,
 * sender vs dictated), binding person + roles instead of a teacher.
 * A single-role person is activated into that role immediately; a
 * multi-role person picks the entry role with a button afterwards.
 */
export class PeopleIdentity {
  private directory: PeopleDirectory;
  constructor(directory: PeopleDirectory) { this.directory = directory; }

  verifyDictated(session: IdentitySession & RoleSessionFields, dictated: string): PersonVerifyResult {
    if (session.locked) return { ok: false, reason: 'locked' };
    const phone = normalizePhone(dictated);
    if (!phone) return this.fail(session, 'bad_format');
    const person = this.directory.findByPhone(phone);
    if (!person) return this.fail(session, 'unknown_number');
    return this.bind(session, person);
  }

  /** Verify the number the message itself came from (WhatsApp `from`). */
  verifySender(session: IdentitySession & RoleSessionFields, senderPhone: string): PersonVerifyResult {
    if (session.locked) return { ok: false, reason: 'locked' };
    const phone = normalizePhone(senderPhone);
    if (!phone) return { ok: false, reason: 'bad_format' };
    const person = this.directory.findByPhone(phone);
    if (!person) return { ok: false, reason: 'unknown_number' };
    return this.bind(session, person);
  }

  /** Same failed-attempt accounting as the teacher gate (e.g. bad Telegram cards). */
  registerFailure(session: IdentitySession & RoleSessionFields): boolean {
    session.attempts += 1;
    if (session.attempts >= MAX_VERIFY_ATTEMPTS) session.locked = true;
    return session.locked === true;
  }

  private fail(session: IdentitySession & RoleSessionFields, reason: 'bad_format' | 'unknown_number'): PersonVerifyResult {
    session.attempts += 1;
    if (session.attempts >= MAX_VERIFY_ATTEMPTS) session.locked = true;
    return { ok: false, reason };
  }

  private bind(session: IdentitySession & RoleSessionFields, person: Person): PersonVerifyResult {
    session.personId = person.id;
    session.personName = person.name;
    session.roles = [...person.roles];
    session.activeRole = person.roles.length === 1 ? person.roles[0] : undefined;
    session.childId = undefined;
    session.attempts = 0;
    return { ok: true, person };
  }
}

/**
 * FAKE demo people — invented names and numbers, test data only.
 * The demo teacher also appears as a guardian (of يوسف عادل) so the demo
 * itself exercises the multi-role picker.
 */
export const DEMO_PEOPLE: Person[] = [
  { id: 't1', name: 'مستر أحمد سامي', phone: '201001234567', roles: ['teacher', 'guardian'], childrenIds: ['s3'] },
  { id: 'p-s1', name: 'أحمد سمير', phone: '201011110001', roles: ['student'], studentId: 's1' },
  { id: 'p-s3', name: 'يوسف عادل', phone: '201011110003', roles: ['student'], studentId: 's3' },
  { id: 'p-g1', name: 'سامح سمير', phone: '201011110101', roles: ['guardian'], childrenIds: ['s1'] },
  { id: 'p-g2', name: 'محمود حسن', phone: '201011110102', roles: ['guardian'], childrenIds: ['s4', 's5'] },
];

export class DemoPeopleDirectory implements PeopleDirectory {
  private people: Person[];
  constructor(people: Person[] = DEMO_PEOPLE) { this.people = people; }
  findByPhone(canonicalPhone: string): Person | undefined {
    return this.people.find((p) => p.phone === canonicalPhone);
  }
  findById(id: string): Person | undefined {
    return this.people.find((p) => p.id === id);
  }
}
