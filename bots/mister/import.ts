import { existsSync, readFileSync } from 'node:fs';
import type { MisterData, Student, Group, Invoice, Attendance, Grade, Homework, Submission } from './data.ts';

/** Minimal CSV parser (quotes, commas, CRLF, BOM). */
export function parseCsv(text: string): Record<string, string>[] {
  const src = text.replace(/^\uFEFF/, '');
  const rows: string[][] = [];
  let row: string[] = [], cell = '', q = false;
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (q) {
      if (c === '"' && src[i + 1] === '"') { cell += '"'; i++; }
      else if (c === '"') q = false;
      else cell += c;
    } else if (c === '"') q = true;
    else if (c === ',') { row.push(cell); cell = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && src[i + 1] === '\n') i++;
      row.push(cell); cell = '';
      if (row.some((x) => x !== '')) rows.push(row);
      row = [];
    } else cell += c;
  }
  if (cell !== '' || row.length) { row.push(cell); if (row.some((x) => x !== '')) rows.push(row); }
  const [head, ...body] = rows;
  if (!head) return [];
  const keys = head.map((h) => h.trim());
  return body.map((r) => Object.fromEntries(keys.map((k, i) => [k, (r[i] ?? '').trim()])));
}

export interface RawDataset {
  students: Record<string, unknown>[]; groups: Record<string, unknown>[]; invoices: Record<string, unknown>[]; attendance: Record<string, unknown>[];
  /** Optional student-record tables (grades/homework/submissions); absent = empty. */
  grades?: Record<string, unknown>[]; homework?: Record<string, unknown>[]; submissions?: Record<string, unknown>[];
}

const str = (v: unknown, field: string): string => {
  if (typeof v !== 'string' && typeof v !== 'number') throw new Error(`missing field: ${field}`);
  const s = String(v).trim(); if (!s) throw new Error(`empty field: ${field}`); return s;
};
const num = (v: unknown, field: string): number => {
  const n = Number(str(v, field)); if (!Number.isFinite(n) || n < 0) throw new Error(`bad number: ${field}`); return n;
};
const date = (v: unknown, field: string): string => {
  const s = str(v, field).slice(0, 10); if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) throw new Error(`bad date: ${field}`); return s;
};

/** Read-only in-memory dataset built from validated rows (CSV/JSON export). Headers: see docs/IMPORT_FORMAT.md */
export class ImportedMisterData implements MisterData {
  private s: Student[]; private g: Group[]; private i: Invoice[]; private a: Attendance[];
  private gr: Grade[]; private hw: Homework[]; private sub: Submission[];
  constructor(raw: RawDataset) {
    this.g = raw.groups.map((r) => ({ id: str(r.id, 'group.id'), name: str(r.name, 'group.name'), capacity: num(r.capacity, 'group.capacity'), day: num(r.day, 'group.day'), time: str(r.time, 'group.time') }));
    this.s = raw.students.map((r) => ({ id: str(r.id, 'student.id'), name: str(r.name, 'student.name'), groupId: str(r.group_id, 'student.group_id'), phone: String(r.phone ?? '') }));
    this.i = raw.invoices.map((r) => ({ studentId: str(r.student_id, 'invoice.student_id'), month: str(r.month, 'invoice.month'), amount: num(r.amount, 'invoice.amount'), paid: num(r.paid, 'invoice.paid'), due: date(r.due, 'invoice.due') }));
    this.a = raw.attendance.map((r) => {
      const st = str(r.status, 'attendance.status');
      if (st !== 'present' && st !== 'absent' && st !== 'late') throw new Error('bad attendance.status');
      return { studentId: str(r.student_id, 'attendance.student_id'), date: date(r.date, 'attendance.date'), status: st };
    });
    this.gr = (raw.grades ?? []).map((r) => ({ studentId: str(r.student_id, 'grade.student_id'), title: str(r.title, 'grade.title'), score: num(r.score, 'grade.score'), max: num(r.max, 'grade.max'), date: date(r.date, 'grade.date') }));
    this.hw = (raw.homework ?? []).map((r) => ({ id: str(r.id, 'homework.id'), groupId: str(r.group_id, 'homework.group_id'), title: str(r.title, 'homework.title'), due: date(r.due, 'homework.due') }));
    this.sub = (raw.submissions ?? []).map((r) => {
      const st = str(r.status, 'submission.status');
      if (st !== 'submitted' && st !== 'missing') throw new Error('bad submission.status');
      return { homeworkId: str(r.homework_id, 'submission.homework_id'), studentId: str(r.student_id, 'submission.student_id'), status: st };
    });
    const gids = new Set(this.g.map((x) => x.id)); const sids = new Set(this.s.map((x) => x.id));
    for (const s of this.s) if (!gids.has(s.groupId)) throw new Error(`student ${s.id} refers to unknown group`);
    for (const x of [...this.i, ...this.a, ...this.gr]) if (!sids.has(x.studentId)) throw new Error(`row refers to unknown student ${x.studentId}`);
    const hids = new Set(this.hw.map((x) => x.id));
    for (const h of this.hw) if (!gids.has(h.groupId)) throw new Error(`homework ${h.id} refers to unknown group`);
    for (const x of this.sub) {
      if (!sids.has(x.studentId)) throw new Error(`submission refers to unknown student ${x.studentId}`);
      if (!hids.has(x.homeworkId)) throw new Error(`submission refers to unknown homework ${x.homeworkId}`);
    }
  }
  students() { return this.s; }
  groups() { return this.g; }
  invoices() { return this.i; }
  attendance() { return this.a; }
  grades() { return this.gr; }
  homework() { return this.hw; }
  submissions() { return this.sub; }

  /** Load students.csv, groups.csv, invoices.csv, attendance.csv from a directory (grades/homework/submissions CSVs are optional). */
  static fromCsvDir(dir: string): ImportedMisterData {
    const rd = (n: string) => parseCsv(readFileSync(`${dir}/${n}.csv`, 'utf8'));
    const opt = (n: string) => (existsSync(`${dir}/${n}.csv`) ? rd(n) : undefined);
    return new ImportedMisterData({
      students: rd('students'), groups: rd('groups'), invoices: rd('invoices'), attendance: rd('attendance'),
      grades: opt('grades'), homework: opt('homework'), submissions: opt('submissions'),
    });
  }
  static fromJsonFile(path: string): ImportedMisterData {
    return new ImportedMisterData(JSON.parse(readFileSync(path, 'utf8')) as RawDataset);
  }
}
