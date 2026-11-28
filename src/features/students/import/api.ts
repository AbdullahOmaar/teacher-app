import type { StudentInput } from '../../../types/database'
import { createStudentWithEnrollments } from '../api'
import type { ClassifiedRow } from './logic'
import { t } from '../../../i18n'

/**
 * حفظ الاستيراد من الملف — إنشاء الطالب وتسجيله ذرياً عبر دالة 0082
 * (MR-D16): فشل تسجيل الصف يُفشل الصف كله — بلا طالب يتيم بلا مجموعة
 * (كسابقة حارس السعة/الأرشفة القديمة التي كانت تنشئ الطالب ثم ترفض
 * تسجيله). الاستثناء الوحيد الموثّق: إن حمل الصف كوداً غير مكرر،
 * يُمرَّر الكود للدالة صراحة (التريجر يحترم الكود المُمرَّر ولا يولّد
 * غيره إلا عند الفراغ) — حتى يتوافق التصدير ثم الاستيراد ذهاباً
 * وإياباً بلا فقدان أكواد.
 * فشل أي صف (إنشاء أو تسجيل) لا يوقف بقية الصفوف أبداً.
 */

export interface FileImportItem {
  classified: ClassifiedRow
  /** تضمين صف مكرر قسراً باختيار المدرس في المعاينة */
  includeDuplicate: boolean
}

export interface FileImportResult {
  created: number
  enrolled: number
  skipped: number
  failed: number
  errors: string[]
}

export async function importStudentsFromFile(
  teacherId: string,
  items: FileImportItem[],
  groupId: string | null,
): Promise<FileImportResult> {
  const result: FileImportResult = { created: 0, enrolled: 0, skipped: 0, failed: 0, errors: [] }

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
    try {
      // ذري (0082): فشل التسجيل يُفشل الصف كله — بلا طالب يتيم.
      await createStudentWithEnrollments(
        teacherId,
        input,
        groupId
          ? [
              {
                group_id: groupId,
                price_override,
                prepaid_sessions: null,
              },
            ]
          : [],
        row.code,
      )
      result.created += 1
      if (groupId) result.enrolled += 1
    } catch (err) {
      result.failed += 1
      result.errors.push(
        t('students.impApiRowFailed', { row: row.rowNumber, name: row.name, message: err instanceof Error ? err.message : t('students.impApiAddFailed') }),
      )
    }
  }
  return result
}
