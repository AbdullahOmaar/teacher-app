import type { StudentInput } from '../../../types/database'
import {
  importStudentsBulk,
  mapBulkImportRowError,
  type BulkImportRow,
  type BulkImportRowResult,
} from '../api'
import type { ClassifiedRow } from './logic'
import { t } from '../../../i18n'

/**
 * حفظ الاستيراد من الملف — دفعة جماعية عبر دالة 0088 (MR-D38):
 * 200 طالب = 4 طلبات (مقاطع 50 صفاً) بدل ≈1800 في المسار القديم
 * (9–10 طلبات للطالب: فحص حد + RPC ‏0082 + — عند غيابها — مسار
 * رجوع بخطوات). قبل تطبيق 0088 يرجع المسار القديم صفاً صفاً وحده
 * (داخل importStudentsBulk). دلالات الصفوف بلا أي تغيير: فشل أي صف
 * (إنشاء أو تسجيل) يفشل الصف وحده برسالة عربية ولا يوقف بقية الصفوف
 * أبداً — وذريته (0082/MR-D16) محفوظة داخل الدالة الخادمية نفسها.
 * الاستثناء الوحيد الموثّق: إن حمل الصف كوداً غير مكرر، يُمرَّر الكود
 * للدالة صراحة (التريجر يحترم الكود المُمرَّر ولا يولّد غيره إلا عند
 * الفراغ) — حتى يتوافق التصدير ثم الاستيراد ذهاباً وإياباً بلا فقدان
 * أكواد.
 */

export interface FileImportItem {
  classified: ClassifiedRow
  /** تضمين صف مكرر قسراً باختيار المدرس في المعاينة */
  includeDuplicate: boolean
  /** (QA-2) مجموعة الصف من عمود «المجموعات» — null/غائب = مجموعة الشيت العامة */
  group_id?: string | null
}

export interface FileImportResult {
  created: number
  enrolled: number
  skipped: number
  failed: number
  errors: string[]
}

/**
 * منفّذ الاستيراد الجماعي — قابل للحقن حتى يعيد استيراد اللوحة
 * (0117) استعمال نفس بناء الصفوف ومحاسبة النتائج عبر نقطة دخول
 * الأدمن الموثّقة، بدل نسخة موازية. الافتراضي هو مسار المدرس نفسه.
 */
export type BulkImportRunner = (
  teacherId: string,
  rows: BulkImportRow[],
) => Promise<BulkImportRowResult[]>

export async function importStudentsFromFile(
  teacherId: string,
  items: FileImportItem[],
  groupId: string | null,
  bulkRunner: BulkImportRunner = importStudentsBulk,
): Promise<FileImportResult> {
  const result: FileImportResult = { created: 0, enrolled: 0, skipped: 0, failed: 0, errors: [] }
  const rows: BulkImportRow[] = []
  const byRowNumber = new Map<number, ClassifiedRow>()
  const groupByRowNumber = new Map<number, string | null>()
  for (const item of items) {
    const { row, status, price_override } = item.classified
    const shouldImport =
      status === 'ready' || (status === 'duplicate' && item.includeDuplicate)
    if (!shouldImport) {
      result.skipped += 1
      continue
    }
    // ولي الأمر الافتراضي مثل الاستيراد النصي (§5.8): «ولي أمر {أول اسم}»
    const input: StudentInput = {
      name: row.name,
      grade: row.grade,
      school: row.school,
      phone: row.phone,
      guardian_name: row.guardian_name ?? t('students.impApiGuardianDefault', { firstName: row.name.split(/\s+/)[0] }),
      guardian_phone: row.guardian_phone,
      level_note: row.level_note,
      paused: false,
    }
    byRowNumber.set(row.rowNumber, item.classified)
    // (QA-2) مجموعة الصف نفسها أولاً (عمود «المجموعات»)، وإلا اختيار الشيت
    const rowGroupId = item.group_id ?? groupId
    groupByRowNumber.set(row.rowNumber, rowGroupId)
    rows.push({
      rowNumber: row.rowNumber,
      student: input,
      enrollments: rowGroupId
        ? [
            {
              group_id: rowGroupId,
              price_override,
              prepaid_sessions: null,
            },
          ]
        : [],
      publicCode: row.code,
    })
  }
  const outcomes = await bulkRunner(teacherId, rows)
  const seen = new Set<number>()
  for (const outcome of outcomes) {
    seen.add(outcome.row_number)
    const classified = byRowNumber.get(outcome.row_number)
    if (!outcome.ok) {
      result.failed += 1
      const message = mapBulkImportRowError(outcome.error, classified?.row.code ?? null)
      result.errors.push(
        t('students.impApiRowFailed', {
          row: outcome.row_number,
          name: classified?.row.name ?? '',
          message: message ?? t('students.impApiAddFailed'),
        }),
      )
      continue
    }
    result.created += 1
    if (groupByRowNumber.get(outcome.row_number) ?? groupId) result.enrolled += 1
  }
  // دفاعاً: أي صف بلا نتيجة في المخرجات يُحسب فاشلاً لا مفقوداً.
  for (const row of rows) {
    if (seen.has(row.rowNumber)) continue
    const classified = byRowNumber.get(row.rowNumber)
    result.failed += 1
    result.errors.push(
      t('students.impApiRowFailed', {
        row: row.rowNumber,
        name: classified?.row.name ?? '',
        message: t('students.impApiAddFailed'),
      }),
    )
  }
  return result
}
