import { readFileSync } from 'node:fs';
import type { MisterData, Student, Group, Invoice, Attendance } from './data.ts';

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

export interface RawDataset { students: Record<string, unknown>[]; groups: Record<string, unknown>[]; invoices: Record<string, unknown>[]; attendance: Record<string, unknown>[] }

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
  constructor(raw: RawDataset) {
    this.g = raw.groups.map((r) => ({ id: str(r.id, 'group.id'), name: str(r.name, 'group.name'), capacity: num(r.capacity, 'group.capacity'), day: num(r.day, 'group.day'), time: str(r.time, 'group.time') }));
    this.s = raw.students.map((r) => ({ id: str(r.id, 'student.id'), name: str(r.name, 'student.name'), groupId: str(r.group_id, 'student.group_id'), phone: String(r.phone ?? '') }));
    this.i = raw.invoices.map((r) => ({ studentId: str(r.student_id, 'invoice.student_id'), month: str(r.month, 'invoice.month'), amount: num(r.amount, 'invoice.amount'), paid: num(r.paid, 'invoice.paid'), due: date(r.due, 'invoice.due') }));
    this.a = raw.attendance.map((r) => {
      const st = str(r.status, 'attendance.status');
      if (st !== 'present' && st !== 'absent' && st !== 'late') throw new Error('bad attendance.status');
      return { studentId: str(r.student_id, 'attendance.student_id'), date: date(r.date, 'attendance.date'), status: st };
    });
    const gids = new Set(this.g.map((x) => x.id)); const sids = new Set(this.s.map((x) => x.id));
    for (const s of this.s) if (!gids.has(s.groupId)) throw new Error(`student ${s.id} refers to unknown group`);
    for (const x of [...this.i, ...this.a]) if (!sids.has(x.studentId)) throw new Error(`row refers to unknown student ${x.studentId}`);
  }
  students() { return this.s; }
  groups() { return this.g; }
  invoices() { return this.i; }
  attendance() { return this.a; }

  /** Load students.csv, groups.csv, invoices.csv, attendance.csv from a directory. */
  static fromCsvDir(dir: string): ImportedMisterData {
    const rd = (n: string) => parseCsv(readFileSync(`${dir}/${n}.csv`, 'utf8'));
    return new ImportedMisterData({ students: rd('students'), groups: rd('groups'), invoices: rd('invoices'), attendance: rd('attendance') });
  }
  static fromJsonFile(path: string): ImportedMisterData {
    return new ImportedMisterData(JSON.parse(readFileSync(path, 'utf8')) as RawDataset);
  }
}
