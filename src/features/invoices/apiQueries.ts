// ===========================================================================
// الفواتير — القراءات: جلب الفواتير وبنودها ودفعاتها من الجداول وview
// الأرصدة. (فُصل من api.ts — برنامج الكود النظيف 2026-11-27، نمط COD-2)
// ===========================================================================

import { db } from '../../lib/supabase'
import type { InvoiceBalanceRow, InvoiceLineRow, PaymentRow } from '../../types/database'
import { PAY_COLS } from './apiShared'

// ---------------------------------------------------------------------------
// القراءات — الفواتير من جدول invoices + أرصدتها من view ‏invoice_balances
// (الإجمالي/المدفوع/المتبقي محسوب في قاعدة البيانات دائماً، لا مخزّن)
// ---------------------------------------------------------------------------

const INVOICE_COLS_BASE = 'id, teacher_id, student_id, group_id, period_month, created_at'
// 0142 — العمود due_date. القراءة متسامحة: بيئة من غير المهاجرة بترجع
// PGRST204 على عمود مش موجود، فبنرجع للأعمدة القديمة بدل ما القايمة تقع
// (نفس نمط account_activated في features/auth/api.ts).
const INVOICE_COLS = `${INVOICE_COLS_BASE}, due_date, archived_at`
const INVOICE_RELATIONS = 'students(name, public_code), groups(name)'

/** خطأ «العمود مش موجود»: PGRST204 أو رسالة بتسمّي due_date */
export function isMissingDueDateColumn(error: { code?: string; message?: string } | null): boolean {
  if (!error) return false
  return error.code === 'PGRST204' || (error.message ?? '').includes('due_date')
}

type InvoiceSelectError = { code?: string; message?: string } | null

/**
 * قراءة الفواتير بعمود due_date، والرجوع للأعمدة القديمة لو البيئة من غير
 * 0142. الرجوع لا يغيّر أي سلوك على قاعدة قديمة — التاريخ بيتحسب من
 * period_month في الواجهة.
 */
export async function selectInvoices<T>(
  build: (cols: string) => PromiseLike<{ data: unknown; error: InvoiceSelectError }>,
): Promise<{ data: T | null; error: InvoiceSelectError }> {
  // select بسياق نصّي متغيّر مش بيستنتج نوع الصف، فالنوع بييجي من نداء الدالة.
  const run = async (cols: string): Promise<{ data: T | null; error: InvoiceSelectError }> => {
    const r = await build(cols)
    return { data: (r.data as T | null) ?? null, error: r.error }
  }
  const withDue = await run(`${INVOICE_COLS}, ${INVOICE_RELATIONS}`)
  if (withDue.error && isMissingDueDateColumn(withDue.error)) {
    // 0167 — archived_at قد يكون غايباً على بيئة قديمة؛ نرجع لعمود واحد
    const dueOnly = await run(`${INVOICE_COLS_BASE}, due_date, ${INVOICE_RELATIONS}`)
    if (!dueOnly.error) return dueOnly
    return await run(`${INVOICE_COLS_BASE}, ${INVOICE_RELATIONS}`)
  }
  return withDue
}
const LINE_COLS = 'id, teacher_id, invoice_id, line_type, description, amount, reason, created_at'
const BALANCE_COLS =
  'invoice_id, teacher_id, student_id, group_id, period_month, total, paid, balance, is_paid, status, voided_at, void_reason'

export interface InvoiceListItem extends InvoiceBalanceRow {
  created_at: string
  /** 0142 — تاريخ الاستحقاق. غايب على قاعدة من غير المهاجرة. */
  due_date?: string | null
  /** 0167 — وقت الأرشفة (null = ظاهرة). غايب على قاعدة من غير المهاجرة. */
  archived_at?: string | null
  student_name: string
  student_code: string
  group_name: string
}

function toBalance(row: Record<string, unknown>): InvoiceBalanceRow {
  return {
    invoice_id: row.invoice_id as string,
    teacher_id: row.teacher_id as string,
    student_id: row.student_id as string,
    group_id: row.group_id as string,
    period_month: row.period_month as string,
    total: Number(row.total) || 0,
    paid: Number(row.paid) || 0,
    balance: Number(row.balance) || 0,
    is_paid: Boolean(row.is_paid),
    // status يأتي من الـview (0086)؛ صفوف قديمة/مخزَّنة بلا العمود
    // تُعامل كصادرة — لا فاتورة ملغاة صامتة أبداً.
    status: typeof row.status === 'string' ? row.status : 'issued',
    voided_at: typeof row.voided_at === 'string' ? row.voided_at : null,
    void_reason: typeof row.void_reason === 'string' ? row.void_reason : null,
  }
}

async function fetchBalancesByInvoice(
  teacherId: string,
  scope?: { invoiceId?: string; studentId?: string },
): Promise<Map<string, InvoiceBalanceRow>> {
  // PR-09 (P-15): النطاق — فاتورة واحدة/طالب واحد لا يحتاجان خريطة
  // أرصدة المدرس كلها. القائمة الكاملة وحدها تبقى بلا نطاق لأن صفحة
  // الفواتير ترقّم وتبحث عميلاً فوق المجموعة كلها بتصميمها الحالي.
  let query = db()
    .from('invoice_balances')
    .select(BALANCE_COLS)
    .eq('teacher_id', teacherId)
  if (scope?.invoiceId) query = query.eq('invoice_id', scope.invoiceId)
  if (scope?.studentId) query = query.eq('student_id', scope.studentId)
  const { data, error } = await query
  if (error) throw error
  const map = new Map<string, InvoiceBalanceRow>()
  for (const row of data ?? []) {
    const b = toBalance(row)
    map.set(b.invoice_id, b)
  }
  return map
}

interface InvoiceJoinRow {
  id: string
  teacher_id: string
  student_id: string
  group_id: string
  period_month: string
  created_at: string
  due_date?: string | null
  archived_at?: string | null
  students: { name?: string; public_code?: string } | null
  groups: { name?: string } | null
}

function toListItem(row: InvoiceJoinRow, balances: Map<string, InvoiceBalanceRow>): InvoiceListItem {
  const b = balances.get(row.id) ?? {
    invoice_id: row.id,
    teacher_id: row.teacher_id,
    student_id: row.student_id,
    group_id: row.group_id,
    period_month: row.period_month,
    total: 0,
    paid: 0,
    balance: 0,
    is_paid: true,
    status: 'issued',
    voided_at: null,
    void_reason: null,
  }
  return {
    ...b,
    created_at: row.created_at,
    due_date: typeof row.due_date === 'string' ? row.due_date : null,
    archived_at: typeof row.archived_at === 'string' ? row.archived_at : null,
    student_name: row.students?.name ?? '—',
    student_code: row.students?.public_code ?? '',
    group_name: row.groups?.name ?? '—',
  }
}

/** كل فواتير المدرس — الأحدث أولاً (الفترة ثم تاريخ الإنشاء) */
export async function fetchInvoices(teacherId: string): Promise<InvoiceListItem[]> {
  const { data, error } = await selectInvoices<InvoiceJoinRow[]>((cols) =>
    db()
      .from('invoices')
      .select(cols)
      .eq('teacher_id', teacherId)
      .order('period_month', { ascending: false })
      .order('created_at', { ascending: false }),
  )
  if (error) throw error
  const balances = await fetchBalancesByInvoice(teacherId)
  return (data ?? []).map((r) => toListItem(r, balances))
}

/** فاتورة واحدة مع رصيدها وأسماء الطالب والمجموعة */
export async function fetchInvoice(
  teacherId: string,
  invoiceId: string,
): Promise<InvoiceListItem | null> {
  const { data, error } = await selectInvoices<InvoiceJoinRow>((cols) =>
    db()
      .from('invoices')
      .select(cols)
      .eq('teacher_id', teacherId)
      .eq('id', invoiceId)
      .maybeSingle(),
  )
  if (error) throw error
  if (!data) return null
  const balances = await fetchBalancesByInvoice(teacherId, { invoiceId })
  return toListItem(data, balances)
}

/** فواتير طالب واحد — لتبويب المدفوعات في ملفه */
export async function fetchStudentInvoices(
  teacherId: string,
  studentId: string,
): Promise<InvoiceListItem[]> {
  const { data, error } = await selectInvoices<InvoiceJoinRow[]>((cols) =>
    db()
      .from('invoices')
      .select(cols)
      .eq('teacher_id', teacherId)
      .eq('student_id', studentId)
      .order('period_month', { ascending: false })
      .order('created_at', { ascending: false }),
  )
  if (error) throw error
  const balances = await fetchBalancesByInvoice(teacherId, { studentId })
  return (data ?? []).map((r) => toListItem(r, balances))
}

export async function fetchInvoiceLines(
  teacherId: string,
  invoiceId: string,
): Promise<InvoiceLineRow[]> {
  const { data, error } = await db()
    .from('invoice_lines')
    .select(LINE_COLS)
    .eq('teacher_id', teacherId)
    .eq('invoice_id', invoiceId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data ?? []).map((r) => ({
    ...r,
    amount: Number(r.amount) || 0,
  }))
}

export async function fetchInvoicePayments(
  teacherId: string,
  invoiceId: string,
): Promise<PaymentRow[]> {
  const { data, error } = await db()
    .from('payments')
    .select(PAY_COLS)
    .eq('teacher_id', teacherId)
    .eq('invoice_id', invoiceId)
    .order('paid_on', { ascending: false })
    .order('created_at', { ascending: false })
  if (error) throw error
  return (data ?? []).map((r) => ({
    ...r,
    amount: Number(r.amount) || 0,
  }))
}

export interface StudentPaymentItem extends PaymentRow {
  period_month: string
  group_name: string
}

/** كل دفعات طالب عبر فواتيره — لتبويب المدفوعات في ملفه */
export async function fetchStudentPayments(
  teacherId: string,
  studentId: string,
): Promise<StudentPaymentItem[]> {
  const { data, error } = await db()
    .from('payments')
    .select(`${PAY_COLS}, invoices!inner(student_id, period_month, groups(name))`)
    .eq('teacher_id', teacherId)
    .eq('invoices.student_id', studentId)
    .order('paid_on', { ascending: false })
    .order('created_at', { ascending: false })
  if (error) throw error
  return (data ?? []).map((row) => {
    const { invoices: inv, ...pay } = row
    return {
      ...pay,
      amount: Number(row.amount) || 0,
      period_month: inv.period_month ?? '',
      group_name: inv.groups?.name ?? '—',
    }
  })
}

// ---------------------------------------------------------------------------
// الأرشفة (0167 — طلب المالك 2026-12-18): إخفاء فاتورة من القائمة الافتراضية
// مع الاحتفاظ الكامل بالسجل المالي. لا حذف ولا تعديل مبالغ — archived_at فقط.
// الحارس خادمي (is_teacher_owner داخل الدالة) فلا تعتمد على الواجهة.
// ---------------------------------------------------------------------------
export async function setInvoiceArchived(invoiceId: string, archived: boolean): Promise<void> {
  const { error } = await db().rpc('set_invoice_archived', {
    p_invoice_id: invoiceId,
    p_archived: archived,
  })
  if (error) throw error
}
