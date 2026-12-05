import { normalize } from '../core/normalize.ts';

/**
 * Phone-number identity for the WhatsApp channel.
 *
 * The teacher's WhatsApp number IS the identity: the number a message arrives
 * from (or the number the teacher dictates when asked) is matched against the
 * teacher directory. Only a matched number unlocks data and write flows.
 * An unmatched number gets nothing — no data, no writes, no hints about what
 * exists. Verification state lives in the channel session only.
 *
 * Demo directory below holds ONE invented teacher. In production the
 * directory is the app's teacher table (phone column), read through the same
 * interface — see docs/WHATSAPP.md.
 */

export interface Teacher {
  id: string;
  name: string;
  /** Canonical digits, country code first, e.g. 201001234567. */
  phone: string;
}

export interface TeacherDirectory {
  findByPhone(canonicalPhone: string): Teacher | undefined;
}

/**
 * Normalize a typed or incoming phone number to canonical digits.
 * Accepts Egyptian formats: 01xxxxxxxxx, 201xxxxxxxxx, +20 1xxxxxxxxx,
 * 0020..., Arabic-Indic digits, spaces and dashes. Returns undefined when the
 * input cannot be an Egyptian mobile number.
 */
export function normalizePhone(input: string): string | undefined {
  let d = normalize(input).replace(/[^0-9]/g, '');
  if (d.startsWith('0020')) d = d.slice(2);
  if (d.startsWith('20') && d.length === 12) return d;
  if (d.startsWith('01') && d.length === 11) return `20${d.slice(1)}`;
  if (d.startsWith('1') && d.length === 10) return `20${d}`;
  return undefined;
}

/** FAKE demo teacher — invented name and number, test data only. */
export const DEMO_TEACHER: Teacher = { id: 't1', name: 'مستر أحمد سامي', phone: '201001234567' };

export class DemoTeacherDirectory implements TeacherDirectory {
  private teachers: Teacher[];
  constructor(teachers: Teacher[] = [DEMO_TEACHER]) { this.teachers = teachers; }
  findByPhone(canonicalPhone: string): Teacher | undefined {
    return this.teachers.find((t) => t.phone === canonicalPhone);
  }
}

export interface IdentitySession {
  /** Set only after the number matched the directory. */
  teacherId?: string;
  teacherName?: string;
  /** Failed verification attempts in this session. */
  attempts: number;
  /** True after too many failures: verification stops being offered. */
  locked?: boolean;
}

export const MAX_VERIFY_ATTEMPTS = 3;

export type VerifyResult =
  | { ok: true; teacher: Teacher }
  | { ok: false; reason: 'bad_format' | 'unknown_number' | 'locked' };

/**
 * Verify a dictated number against the directory and bind the session.
 * The sender's own WhatsApp number can also be verified directly
 * (verifySender) — same rule, no difference in what it unlocks.
 */
export class PhoneIdentity {
  private directory: TeacherDirectory;
  constructor(directory: TeacherDirectory) { this.directory = directory; }

  verifyDictated(session: IdentitySession, dictated: string): VerifyResult {
    if (session.locked) return { ok: false, reason: 'locked' };
    const phone = normalizePhone(dictated);
    if (!phone) return this.fail(session, 'bad_format');
    const teacher = this.directory.findByPhone(phone);
    if (!teacher) return this.fail(session, 'unknown_number');
    return this.bind(session, teacher);
  }

  /** Verify the number the message itself came from (WhatsApp `from`). */
  verifySender(session: IdentitySession, senderPhone: string): VerifyResult {
    if (session.locked) return { ok: false, reason: 'locked' };
    const phone = normalizePhone(senderPhone);
    if (!phone) return { ok: false, reason: 'bad_format' };
    const teacher = this.directory.findByPhone(phone);
    if (!teacher) return { ok: false, reason: 'unknown_number' };
    return this.bind(session, teacher);
  }

  /**
   * Count a failed verification attempt that produced no candidate number —
   * e.g. a Telegram contact card that is missing its user_id or whose
   * user_id is not the sender's (a forwarded card proves nothing). Returns
   * true when this failure locked the session.
   */
  registerFailure(session: IdentitySession): boolean {
    session.attempts += 1;
    if (session.attempts >= MAX_VERIFY_ATTEMPTS) session.locked = true;
    return session.locked === true;
  }

  private fail(session: IdentitySession, reason: 'bad_format' | 'unknown_number'): VerifyResult {
    session.attempts += 1;
    if (session.attempts >= MAX_VERIFY_ATTEMPTS) session.locked = true;
    return { ok: false, reason };
  }

  private bind(session: IdentitySession, teacher: Teacher): VerifyResult {
    session.teacherId = teacher.id;
    session.teacherName = teacher.name;
    session.attempts = 0;
    return { ok: true, teacher };
  }
}
