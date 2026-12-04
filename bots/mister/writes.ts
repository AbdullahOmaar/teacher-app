import { DemoMisterData, type MisterData, type Student, type Group, type GroupBilling, type Invoice, type Attendance, type Grade, type Homework, type Submission, type ExtraSession } from './data.ts';

/**
 * Write capability for the Mister bot — DEMO DATA ONLY.
 *
 * The read adapter (MisterData) stays write-free by construction; writes live
 * on this separate interface so a channel must opt in explicitly. In
 * production this maps to scoped, per-teacher API writes — never direct DB
 * access from a chat channel, and never without the phone-identity gate in
 * whatsapp/identity.ts plus an explicit confirmation tap.
 */
export interface MisterWrites {
  addStudent(input: { name: string; groupId: string; phone?: string }): Student;
  addGroup(input: { name: string; day: number; time: string; capacity: number; billing: GroupBilling; price: number }): Group;
  addExtraSession(input: { groupId: string; date: string; time: string }): ExtraSession;
}

/**
 * In-memory writable copy of the fake demo dataset. Mutations never touch the
 * shared DemoMisterData arrays, and nothing survives a restart.
 */
export class WritableDemoMisterData implements MisterData, MisterWrites {
  private s: Student[];
  private g: Group[];
  private i: Invoice[];
  private a: Attendance[];
  private gr: Grade[];
  private hw: Homework[];
  private sub: Submission[];
  private xs: ExtraSession[];

  constructor(base: MisterData = new DemoMisterData()) {
    this.s = [...base.students()];
    this.g = [...base.groups()];
    this.i = [...base.invoices()];
    this.a = [...base.attendance()];
    this.gr = [...base.grades()];
    this.hw = [...base.homework()];
    this.sub = [...base.submissions()];
    this.xs = [...(base.extraSessions?.() ?? [])];
  }

  students() { return this.s; }
  groups() { return this.g; }
  invoices() { return this.i; }
  attendance() { return this.a; }
  grades() { return this.gr; }
  homework() { return this.hw; }
  submissions() { return this.sub; }
  extraSessions() { return this.xs; }

  addExtraSession(input: { groupId: string; date: string; time: string }): ExtraSession {
    if (!this.g.some((g) => g.id === input.groupId)) throw new Error(`unknown group ${input.groupId}`);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(input.date)) throw new Error('bad date');
    if (!input.time.trim()) throw new Error('session time is empty');
    const session: ExtraSession = { groupId: input.groupId, date: input.date, time: input.time.trim() };
    this.xs.push(session);
    return session;
  }

  addStudent(input: { name: string; groupId: string; phone?: string }): Student {
    const name = input.name.trim();
    if (!name) throw new Error('student name is empty');
    if (!this.g.some((g) => g.id === input.groupId)) throw new Error(`unknown group ${input.groupId}`);
    const student: Student = {
      id: `s${this.nextId(this.s.map((x) => x.id))}`,
      name,
      groupId: input.groupId,
      phone: (input.phone ?? '').trim(),
    };
    this.s.push(student);
    return student;
  }

  addGroup(input: { name: string; day: number; time: string; capacity: number; billing: GroupBilling; price: number }): Group {
    const name = input.name.trim();
    if (!name) throw new Error('group name is empty');
    if (!Number.isInteger(input.day) || input.day < 0 || input.day > 6) throw new Error('bad day');
    if (!input.time.trim()) throw new Error('group time is empty');
    if (!Number.isInteger(input.capacity) || input.capacity <= 0) throw new Error('bad capacity');
    if (input.billing !== 'monthly' && input.billing !== 'per_session') throw new Error('bad billing');
    if (!Number.isInteger(input.price) || input.price <= 0) throw new Error('bad price');
    const group: Group = {
      id: `g${this.nextId(this.g.map((x) => x.id))}`,
      name,
      day: input.day,
      time: input.time.trim(),
      capacity: input.capacity,
      billing: input.billing,
      price: input.price,
    };
    this.g.push(group);
    return group;
  }

  private nextId(ids: string[]): number {
    let max = 0;
    for (const id of ids) {
      const n = Number(id.slice(1));
      if (Number.isInteger(n) && n > max) max = n;
    }
    return max + 1;
  }
}
