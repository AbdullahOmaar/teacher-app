import { db } from '../../lib/supabase'
import { isMissingRpcFunction } from '../auth/api'
import {
  csvFileFromParts,
  shapeAttendanceCsvRows,
  shapeExpensesCsvRows,
  shapeInvoicesCsvRows,
  shapePaymentsCsvRows,
  shapeScoresCsvRows,
  shapeStudentsCsvRows,
  type CsvKind,
  type CsvResult,
} from '../settings/apiExport'
import {
  IMPORT_BULK_CHUNK_SIZE,
  bulkRowPayload,
  parseBulkResults,
  type BulkImportRow,
  type BulkImportRowResult,
} from '../students/api'
import { t } from '../../i18n'

// ---------------------------------------------------------------------------
// Excel المركز من لوحة الأدمن (0117 — توسيع قسم Excel الجزئي):
// • التصدير: لقطة platform_centre_export الموثّقة خادمياً (حارس
//   أدمن فقط) ترجع نفس أشكال صفوف PostgREST التي يبني منها مسار
//   المدرس ملفاته — والتشكيل نفسه يُعاد استعماله من settings/
//   apiExport (دوال shape* النقية) فلا توجد صيغة تصدير ثانية.
// • الاستيراد: نفس محرك 0088/0096 عبر نقطة دخول الأدمن
//   platform_import_students_bulk (تدقيق خادمي لكل مقطع) — بناء
//   الصفوف ومحاسبة النتائج من students/import بلا نسخ.
// قبل تطبيق 0117 عند بوابة تجميد فيز 2 ترجع الدوال غائبة ⇒ القسم
// في حالة «قريباً» مصممة (null/استثناء مخصص)، لا خطأ خام أبداً.
// البيانات المالية في اللقطة للأدمن وحده عبر الدالة — سياسات
// الجداول (مالك فقط) لا تتغير.
// ---------------------------------------------------------------------------

/** لقطة مركز كاملة كما ترجع من platform_centre_export (0117) */
export interface CentreExportData {
  students: Record<string, unknown>[]
  groups: { id: string; name: string }[]
  enrollments: { student_id: string; group_id: string }[]
  invoices: Record<string, unknown>[]
  invoiceBalances: Record<string, unknown>[]
  payments: Record<string, unknown>[]
  attendance: Record<string, unknown>[]
  scores: Record<string, unknown>[]
  expenses: Record<string, unknown>[]
}

function asRecordArray(value: unknown): Record<string, unknown>[] {
  if (!Array.isArray(value)) return []
  return value.filter(
    (v): v is Record<string, unknown> =>
      typeof v === 'object' && v !== null && !Array.isArray(v),
  )
}

function asGroups(value: unknown): { id: string; name: string }[] {
  return asRecordArray(value)
    .filter((g) => typeof g.id === 'string' && typeof g.name === 'string')
    .map((g) => ({ id: g.id as string, name: g.name as string }))
}

function asEnrollments(value: unknown): { student_id: string; group_id: string }[] {
  return asRecordArray(value)
    .filter(
      (e) => typeof e.student_id === 'string' && typeof e.group_id === 'string',
    )
    .map((e) => ({
      student_id: e.student_id as string,
      group_id: e.group_id as string,
    }))
}

/**
 * تحليل حمولة اللقطة دفاعياً: أي مفتاح ناقص أو مشوّه يُقرأ كمصفوفة
 * فارغة (نمط panel.ts) — والحمولة غير الكائنية أصلاً ترجع null.
 */
export function parseCentreExport(data: unknown): CentreExportData | null {
  if (typeof data !== 'object' || data === null || Array.isArray(data)) {
    return null
  }
  const d = data as Record<string, unknown>
  return {
    students: asRecordArray(d.students),
    groups: asGroups(d.groups),
    enrollments: asEnrollments(d.enrollments),
    invoices: asRecordArray(d.invoices),
    invoiceBalances: asRecordArray(d.invoice_balances),
    payments: asRecordArray(d.payments),
    attendance: asRecordArray(d.attendance),
    scores: asRecordArray(d.scores),
    expenses: asRecordArray(d.expenses),
  }
}

/**
 * جلب لقطة المركز عبر دالة الأدمن الموثّقة. الدالة غائبة قبل
 * تطبيق 0117 ⇒ null (حالة «قريباً» في الواجهة)؛ أي خطأ آخر يصعد.
 */
export async function fetchCentreExport(
  teacherId: string,
): Promise<CentreExportData | null> {
  const { data, error } = await db().rpc('platform_centre_export', {
    p_teacher_id: teacherId,
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseCentreExport(data)
}

/** عدد صفوف كل نوع تصدير في اللقطة — لعرض الأزرار مع أعدادها */
export function centreExportCounts(
  data: CentreExportData,
): Record<CsvKind, number> {
  return {
    students: data.students.length,
    invoices: data.invoices.length,
    payments: data.payments.length,
    attendance: data.attendance.length,
    scores: data.scores.length,
    expenses: data.expenses.length,
  }
}

/**
 * بناء ملف CSV لنوع واحد من اللقطة — نفس دوال التشكيل ونفس منشئ
 * الملف في مسار المدرس حرفياً (settings/apiExport).
 */
export function buildCentreCsv(data: CentreExportData, kind: CsvKind): CsvResult {
  switch (kind) {
    case 'students':
      return csvFileFromParts(
        kind,
        shapeStudentsCsvRows(data.students, data.groups, data.enrollments),
      )
    case 'invoices':
      return csvFileFromParts(
        kind,
        shapeInvoicesCsvRows(data.invoices, data.invoiceBalances),
      )
    case 'payments':
      return csvFileFromParts(kind, shapePaymentsCsvRows(data.payments))
    case 'attendance':
      return csvFileFromParts(kind, shapeAttendanceCsvRows(data.attendance))
    case 'scores':
      return csvFileFromParts(kind, shapeScoresCsvRows(data.scores))
    case 'expenses':
      return csvFileFromParts(kind, shapeExpensesCsvRows(data.expenses))
  }
}

/**
 * استيراد الأدمن غير متاح بعد (0117 غير مطبّقة) — استثناء مخصص
 * تترجمه الواجهة لحالة «قريباً» مصممة، لا لرسالة خطأ خام.
 */
export class CentreImportUnavailableError extends Error {
  constructor() {
    super('platform_import_students_bulk is not available yet')
    this.name = 'CentreImportUnavailableError'
  }
}

/**
 * منفّذ استيراد الأدمن الجماعي — مرآة importStudentsBulk في
 * التقطيع والمحاسبة الكلية (فشل مقطع = صفوفه فاشلة برسالتها)،
 * بفارقين مقصودين: النداء لنقطة دخول الأدمن الموثّقة خادمياً،
 * وغياب الدالة قبل 0117 يرمي CentreImportUnavailableError بدل
 * أي مسار رجوع — الرجوع القديم (إدراجات مباشرة) محكوم بسياسات
 * المالك ولا يجوز أن يعمل بحساب أدمن أبداً.
 */
export async function importStudentsBulkAdmin(
  teacherId: string,
  rows: BulkImportRow[],
): Promise<BulkImportRowResult[]> {
  if (rows.length === 0) return []
  const out: BulkImportRowResult[] = []
  const failedChunk = (chunk: BulkImportRow[], message: string): void => {
    for (const r of chunk) {
      out.push({
        row_number: r.rowNumber,
        ok: false,
        student_id: null,
        public_code: null,
        error: message,
      })
    }
  }
  for (let i = 0; i < rows.length; i += IMPORT_BULK_CHUNK_SIZE) {
    const chunk = rows.slice(i, i + IMPORT_BULK_CHUNK_SIZE)
    let res: { data: unknown; error: unknown }
    try {
      res = await db().rpc('platform_import_students_bulk', {
        p_teacher_id: teacherId,
        p_rows: chunk.map(bulkRowPayload),
      })
    } catch (err) {
      failedChunk(
        chunk,
        err instanceof Error ? err.message : t('students.impApiAddFailed'),
      )
      continue
    }
    if (res.error) {
      if (
        i === 0 &&
        isMissingRpcFunction(res.error as { code?: string; message?: string })
      ) {
        throw new CentreImportUnavailableError()
      }
      const message =
        res.error instanceof Error
          ? res.error.message
          : typeof (res.error as { message?: unknown } | null)?.message === 'string'
            ? (res.error as { message: string }).message
            : t('students.importErrorFallback')
      failedChunk(chunk, message)
      continue
    }
    try {
      out.push(...parseBulkResults(res.data))
    } catch {
      // ردّ مشوّه — مصير المقطع مجهول: فاشل برسالة عامة، ويكمل الباقي.
      failedChunk(chunk, t('students.importErrorFallback'))
    }
  }
  return out
}
