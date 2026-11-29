import { t } from '../../i18n'
import {
  importStudentsBulk,
  mapBulkImportRowError,
  type BulkImportRow,
} from '../students/api'
import { fetchGroups } from '../groups/api'

// ===========================================================================
// استيراد طلاب سريع (نص) (الدفعة #7 / 3A-360 — COD-2: فُصلت من
// settings/api.ts بنقل حرفي؛ السطح العام يبقى عبر api.ts).
// ===========================================================================

// ===========================================================================
// استيراد طلاب سريع (نص) — المرجع §3.14 + §5.8: كل سطر
// «الاسم, الموبايل, اسم المجموعة»؛ المجموعة تُطابَق باحتواء الاسم
// (includes في أي اتجاه) وإلا تُستخدم أول مجموعة؛ الطالب الجديد ولي
// أمره الافتراضي «ولي أمر {أول اسم}» وبقية الحقول فارغة، وكوده يولّده
// trigger المخطط (لا أكواد تسلسلية كما حذّر المرجع §7).
// الحفظ جماعي عبر دالة 0088 (MR-D38) — نفس مسار استيراد الملف:
// سطر واحد = صف واحد في الدفعة، وفشل السطر يفشل السطر وحده برسالة
// عربية ولا يوقف بقية الأسطر أبداً.
// ===========================================================================

export interface QuickImportResult {
  created: number
  enrolled: number
  skippedLines: number
  errors: string[]
}

export async function quickImportStudents(
  teacherId: string,
  text: string,
): Promise<QuickImportResult> {
  const result: QuickImportResult = { created: 0, enrolled: 0, skippedLines: 0, errors: [] }
  const groups = await fetchGroups(teacherId)
  const lines = text.split(/\r?\n/)
  const rows: BulkImportRow[] = []
  const lineMeta: { name: string; hadGroup: boolean }[] = []
  for (const raw of lines) {
    const line = raw.trim()
    if (!line) continue
    const parts = line.split(',').map((p) => p.trim())
    const name = parts[0] ?? ''
    if (!name) {
      result.skippedLines += 1
      continue
    }
    const phone = parts[1] ? parts[1] : null
    const groupText = parts[2] ?? ''
    const match =
      (groupText
        ? groups.find((g) => g.name.includes(groupText) || groupText.includes(g.name))
        : undefined) ?? groups[0]
    rows.push({
      rowNumber: rows.length + 1,
      student: {
        name,
        grade: null,
        school: null,
        phone,
        guardian_name: t('settings.settingsApiGuardianDefault', { firstName: name.split(/\s+/)[0] }),
        guardian_phone: null,
        level_note: null,
        paused: false,
      },
      enrollments: match
        ? [{ group_id: match.id, price_override: null, prepaid_sessions: null }]
        : [],
    })
    lineMeta.push({ name, hadGroup: match != null })
  }
  const outcomes = await importStudentsBulk(teacherId, rows)
  const seen = new Set<number>()
  for (const outcome of outcomes) {
    seen.add(outcome.row_number)
    const meta = lineMeta[outcome.row_number - 1]
    if (!outcome.ok) {
      result.errors.push(
        t('settings.settingsApiQuickImportLineError', {
          name: meta?.name ?? '',
          message: mapBulkImportRowError(outcome.error) ?? t('settings.settingsApiAddFailed'),
        }),
      )
      continue
    }
    result.created += 1
    if (meta?.hadGroup) result.enrolled += 1
  }
  // دفاعاً: أي سطر بلا نتيجة في المخرجات يُحسب خطأً لا مفقوداً.
  for (const row of rows) {
    if (seen.has(row.rowNumber)) continue
    const meta = lineMeta[row.rowNumber - 1]
    result.errors.push(
      t('settings.settingsApiQuickImportLineError', {
        name: meta?.name ?? '',
        message: t('settings.settingsApiAddFailed'),
      }),
    )
  }
  return result
}
