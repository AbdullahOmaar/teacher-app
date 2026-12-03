export interface Student { id: string; name: string; groupId: string; phone: string }
export interface Group { id: string; name: string; capacity: number; day: number; time: string } // day: 0=Sun..6=Sat
export interface Invoice { studentId: string; month: string; amount: number; paid: number; due: string }
export interface Attendance { studentId: string; date: string; status: 'present' | 'absent' | 'late' }

/** READ-ONLY data adapter. No write method exists on purpose (attendance writes trigger invoice settlement in the real app). */
export interface MisterData {
  students(): Student[];
  groups(): Group[];
  invoices(): Invoice[];
  attendance(): Attendance[];
}

/** FAKE demo data only. Names and numbers are invented. */
export class DemoMisterData implements MisterData {
  students() { return STUDENTS; }
  groups() { return GROUPS; }
  invoices() { return INVOICES; }
  attendance() { return ATT; }
}
export const DEMO_TODAY = '2026-12-03'; // Thursday

const STUDENTS: Student[] = [
  { id: 's1', name: 'أحمد سمير', groupId: 'g1', phone: '0100000001' },
  { id: 's2', name: 'مريم خالد', groupId: 'g1', phone: '0100000002' },
  { id: 's3', name: 'يوسف عادل', groupId: 'g2', phone: '0100000003' },
  { id: 's4', name: 'سلمى حسن', groupId: 'g2', phone: '0100000004' },
  { id: 's5', name: 'عمر محمود', groupId: 'g3', phone: '0100000005' },
  { id: 's6', name: 'ليلى إبراهيم', groupId: 'g3', phone: '0100000006' },
  { id: 's7', name: 'كريم ناصر', groupId: 'g1', phone: '0100000007' },
];
const GROUPS: Group[] = [
  { id: 'g1', name: 'تالتة ثانوي - فيزياء', capacity: 10, day: 4, time: '5:00 م' },
  { id: 'g2', name: 'تانية ثانوي - فيزياء', capacity: 12, day: 6, time: '3:00 م' },
  { id: 'g3', name: 'أولى ثانوي - فيزياء', capacity: 15, day: 0, time: '6:30 م' },
];
const INVOICES: Invoice[] = [
  { studentId: 's1', month: '2026-12', amount: 400, paid: 400, due: '2026-12-01' },
  { studentId: 's2', month: '2026-12', amount: 400, paid: 0, due: '2026-12-01' },
  { studentId: 's3', month: '2026-12', amount: 350, paid: 150, due: '2026-12-01' },
  { studentId: 's4', month: '2026-12', amount: 350, paid: 350, due: '2026-12-01' },
  { studentId: 's5', month: '2026-12', amount: 300, paid: 0, due: '2026-12-10' },
  { studentId: 's6', month: '2026-12', amount: 300, paid: 300, due: '2026-12-10' },
  { studentId: 's7', month: '2026-12', amount: 400, paid: 0, due: '2026-12-01' },
];
const ATT: Attendance[] = [
  { studentId: 's1', date: '2026-12-03', status: 'present' },
  { studentId: 's2', date: '2026-12-03', status: 'absent' },
  { studentId: 's7', date: '2026-12-03', status: 'late' },
  { studentId: 's1', date: '2026-11-26', status: 'present' },
  { studentId: 's2', date: '2026-11-26', status: 'present' },
  { studentId: 's7', date: '2026-11-26', status: 'absent' },
  { studentId: 's3', date: '2026-11-28', status: 'present' },
  { studentId: 's4', date: '2026-11-28', status: 'absent' },
];
