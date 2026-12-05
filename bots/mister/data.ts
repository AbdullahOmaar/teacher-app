export interface Student { id: string; name: string; groupId: string; phone: string }
/** How a group is billed: a fixed monthly fee, or a fee per session. */
export type GroupBilling = 'monthly' | 'per_session';
export interface Group { id: string; name: string; capacity: number; day: number; time: string; billing?: GroupBilling; price?: number } // day: 0=Sun..6=Sat
export interface Invoice { studentId: string; month: string; amount: number; paid: number; due: string }
export interface Attendance { studentId: string; date: string; status: 'present' | 'absent' | 'late' }
export interface Grade { studentId: string; title: string; score: number; max: number; date: string }
export interface Homework { id: string; groupId: string; title: string; due: string }
export interface Submission { homeworkId: string; studentId: string; status: 'submitted' | 'missing' }
/** A one-off extra session for a group, on a specific date (created via the guided bot flow). */
export interface ExtraSession { groupId: string; date: string; time: string }

/** READ-ONLY data adapter. No write method exists on purpose (attendance writes trigger invoice settlement in the real app). */
export interface MisterData {
  students(): Student[];
  groups(): Group[];
  invoices(): Invoice[];
  attendance(): Attendance[];
  grades(): Grade[];
  homework(): Homework[];
  submissions(): Submission[];
  /** Extra one-off sessions, when the adapter's dataset carries them. */
  extraSessions?(): ExtraSession[];
}

/** FAKE demo data only. Names and numbers are invented. */
export class DemoMisterData implements MisterData {
  students() { return STUDENTS; }
  groups() { return GROUPS; }
  invoices() { return INVOICES; }
  attendance() { return ATT; }
  grades() { return GRADES; }
  homework() { return HOMEWORK; }
  submissions() { return SUBMISSIONS; }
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
  { id: 'g1', name: 'تالتة ثانوي - فيزياء', capacity: 10, day: 4, time: '5:00 م', billing: 'monthly', price: 400 },
  { id: 'g2', name: 'تانية ثانوي - فيزياء', capacity: 12, day: 6, time: '3:00 م', billing: 'monthly', price: 350 },
  { id: 'g3', name: 'أولى ثانوي - فيزياء', capacity: 15, day: 0, time: '6:30 م', billing: 'monthly', price: 300 },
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
const GRADES: Grade[] = [
  { studentId: 's1', title: 'اختبار قوانين نيوتن', score: 38, max: 40, date: '2026-11-26' },
  { studentId: 's1', title: 'اختبار القصور الذاتي', score: 27, max: 30, date: '2026-11-19' },
  { studentId: 's2', title: 'اختبار قوانين نيوتن', score: 34, max: 40, date: '2026-11-26' },
  { studentId: 's3', title: 'اختبار الحركة', score: 30, max: 40, date: '2026-11-28' },
  { studentId: 's5', title: 'اختبار المتجهات', score: 25, max: 30, date: '2026-11-22' },
  { studentId: 's7', title: 'اختبار المراجعة النهائية', score: 40, max: 40, date: '2026-11-26' },
];
const HOMEWORK: Homework[] = [
  { id: 'h1', groupId: 'g1', title: 'حل مسائل القوى المتوازنة', due: '2026-12-06' },
  { id: 'h2', groupId: 'g1', title: 'مراجعة قوانين نيوتن', due: '2026-11-29' },
  { id: 'h3', groupId: 'g2', title: 'حل مسائل الحركة', due: '2026-12-05' },
  { id: 'h4', groupId: 'g3', title: 'واجب المتجهات', due: '2026-12-07' },
];
const SUBMISSIONS: Submission[] = [
  { homeworkId: 'h1', studentId: 's1', status: 'submitted' },
  { homeworkId: 'h1', studentId: 's2', status: 'missing' },
  { homeworkId: 'h1', studentId: 's7', status: 'submitted' },
  { homeworkId: 'h2', studentId: 's1', status: 'submitted' },
  { homeworkId: 'h2', studentId: 's2', status: 'submitted' },
  { homeworkId: 'h2', studentId: 's7', status: 'missing' },
  { homeworkId: 'h3', studentId: 's3', status: 'submitted' },
  { homeworkId: 'h3', studentId: 's4', status: 'missing' },
  { homeworkId: 'h4', studentId: 's5', status: 'missing' },
  { homeworkId: 'h4', studentId: 's6', status: 'submitted' },
];
