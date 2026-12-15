import { t } from '../../i18n'
import { normalizeEgyptianLocal, toLatinDigits } from '../../lib/phone'
import {
  fetchStudents,
  importStudentsBulk,
  mapBulkImportRowError,
  updateStudent,
  upsertEnrollment,
  type BulkImportRow,
} from '../students/api'
import type { StudentRow } from '../../types/database'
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
//
// كشف التكرار (طلب المالك 2026-12-13 — جولة E2E ٣): الاستيراد النصي
// كان **بلا أي كشف تكرار**، فكان يضيف طالباً جديداً بنفس الموبايل
// (وبنفس الاسم) كل مرة — نفس قواعد استيراد الملف (students/import/logic):
//   • مفتاح التكرار الأساسي = **موبايل الطالب** بعد التطبيع
//     (normalizeEgyptianLocal: أرقام فقط، ٠١٠… و+٢٠١٠… و002010… كلها
//     لصيغة واحدة). رقم لا يصلح للتطبيع يُقارن بأرقامه فقط.
//   • التكرار داخل النص نفسه: نفس الموبايل لسطرين ⇒ السطر التالي مكرر.
//   • **الاسم وحده ليس مفتاح تكرار** — اسمان متشابهان برقمين مختلفين
//     طالبان مختلفان.
//   • الافتراضي: المكرر يُتخطّى ويُذكر في الملخص «موجود بالفعل».
//     ولو اختار المدرس «حدّث بياناته»: يُحدَّث الاسم لو اختلف ويُسجَّل
//     الطالب في مجموعة السطر (upsert على student_id,group_id).
// ===========================================================================

export type QuickImportMode = 'skip' | 'update'

export interface QuickImportResult {
  created: number
  enrolled: number
  /** عدد السطور المكررة (موبايل موجود) — سواء تخطّيناها أو حدّثناها */
  duplicates: number
  /** أسماء السطور المكررة — تُعرض في الملخص */
  duplicateNames: string[]
  /** عدد السطور التي حُدِّثت (وضع «حدّث بياناته» فقط) */
  updated: number
  skippedLines: number
  errors: string[]
}

/**
 * تطبيع موبايل للمقارنة في الاستيراد: الصيغة المصرية الموحّدة
 * (٠١٠…/+٢٠١٠…/002010… ⇒ 01…) وإلا أرقام فقط، وإلا null.
 */
export function normalizeImportPhone(raw: string | null | undefined): string | null {
  if (raw == null) return null
  const latin = toLatinDigits(String(raw)).trim()
  if (!latin) return null
  const local = normalizeEgyptianLocal(latin)
  if (local) return local
  const digits = latin.replace(/\D/g, '')
  return digits.length > 0 ? digits : null
}

export interface QuickImportLine {
  lineNumber: number
  name: string
  phone: string | null
  /** مفتاح التكرار المطبَّع (null = السطر بلا موبايل ⇒ لا يُكشف تكراره) */
  phoneKey: string | null
  groupText: string
}

/** تفكيك نص الاستيراد إلى سطور مطبَّعة (بلا أي اعتماد على الشبكة) */
export function parseQuickImportLines(text: string): QuickImportLine[] {
  const lines: QuickImportLine[] = []
  let lineNumber = 0
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim()
    if (!line) continue
    lineNumber += 1
    const parts = line.split(',').map((p) => p.trim())
    lines.push({
      lineNumber,
      name: parts[0] ?? '',
      phone: parts[1] ? parts[1] : null,
      phoneKey: normalizeImportPhone(parts[1] ?? null),
      groupText: parts[2] ?? '',
    })
  }
  return lines
}

/**
 * أي سطر مكرر؟ يرجّع خريطة lineNumber ⇒ id الطالب الموجود.
 * المفتاح: موبايل مطبَّع موجود عند طالب حالي، أو سبق في نفس النص.
 */
export function findDuplicateLines(
  lines: QuickImportLine[],
  existing: { id: string; phone: string | null }[],
): Map<number, string> {
  const byPhone = new Map<string, string>()
  for (const s of existing) {
    const key = normalizeImportPhone(s.phone)
    if (key && !byPhone.has(key)) byPhone.set(key, s.id)
  }
  const dupes = new Map<number, string>()
  const seenInText = new Set<string>()
  for (const line of lines) {
    if (!line.phoneKey) continue
    const existingId = byPhone.get(line.phoneKey)
    if (existingId) {
      dupes.set(line.lineNumber, existingId)
      continue
    }
    if (seenInText.has(line.phoneKey)) {
      dupes.set(line.lineNumber, '')
      continue
    }
    seenInText.add(line.phoneKey)
  }
  return dupes
}

function matchGroup(
  groups: { id: string; name: string }[],
  groupText: string,
): { id: string; name: string } | undefined {
  const needle = groupText.trim()
  // (QA-3) مفيش «أول مجموعة» كبديل: اسم مش موجود ⇒ مفيش مطابقة، والسطر
  // يترفض برسالة. الإسناد الصامت لمجموعة تانية أسوأ من رسالة خطأ.
  if (!needle) return undefined
  return groups.find((g) => g.name.includes(needle) || needle.includes(g.name))
}

export async function quickImportStudents(
  teacherId: string,
  text: string,
  opts: { mode?: QuickImportMode; existing?: StudentRow[] } = {},
): Promise<QuickImportResult> {
  const mode: QuickImportMode = opts.mode === 'update' ? 'update' : 'skip'
  const result: QuickImportResult = {
    created: 0,
    enrolled: 0,
    duplicates: 0,
    duplicateNames: [],
    updated: 0,
    skippedLines: 0,
    errors: [],
  }
  const groups = await fetchGroups(teacherId)
  const existing = opts.existing ?? (await fetchStudents(teacherId))
  const parsed = parseQuickImportLines(text)
  const dupes = findDuplicateLines(parsed, existing)

  const rows: BulkImportRow[] = []
  const lineMeta: { name: string; hadGroup: boolean }[] = []
  for (const line of parsed) {
    if (!line.name) {
      result.skippedLines += 1
      continue
    }
    const existingId = dupes.get(line.lineNumber)
    if (existingId !== undefined) {
      result.duplicates += 1
      result.duplicateNames.push(line.name)
      if (mode === 'update' && existingId) {
        const current = existing.find((s) => s.id === existingId)
        if (current) {
          try {
            const nextName = line.name || current.name
            if (nextName !== current.name) {
              await updateStudent(
                teacherId,
                current.id,
                {
                  name: nextName,
                  grade: current.grade,
                  school: current.school,
                  phone: current.phone,
                  guardian_name: current.guardian_name,
                  guardian_phone: current.guardian_phone,
                  level_note: current.level_note,
                  paused: current.paused,
                },
                current.updated_at,
              )
            }
            const group = matchGroup(groups, line.groupText)
            if (line.groupText.trim() && !group) {
              result.errors.push(
                t('settings.settingsApiQuickImportLineError', {
                  name: line.name,
                  message: `${t('groups.detailNotFoundTitle')}: ${line.groupText.trim()}`,
                }),
              )
              continue
            }
            if (group) {
              await upsertEnrollment(teacherId, {
                student_id: current.id,
                group_id: group.id,
                price_override: null,
                prepaid_sessions: null,
              })
            }
            result.updated += 1
          } catch (err) {
            result.errors.push(
              t('settings.settingsApiQuickImportLineError', {
                name: line.name,
                message: err instanceof Error ? err.message : t('settings.settingsApiAddFailed'),
              }),
            )
          }
        }
      }
      continue
    }
    const match = matchGroup(groups, line.groupText)
    if (line.groupText.trim() && !match) {
      result.errors.push(
        t('settings.settingsApiQuickImportLineError', {
          name: line.name,
          message: `${t('groups.detailNotFoundTitle')}: ${line.groupText.trim()}`,
        }),
      )
      continue
    }
    rows.push({
      rowNumber: rows.length + 1,
      student: {
        name: line.name,
        grade: null,
        school: null,
        phone: line.phone,
        guardian_name: t('settings.settingsApiGuardianDefault', {
          firstName: line.name.split(/\s+/)[0],
        }),
        guardian_phone: null,
        level_note: null,
        paused: false,
      },
      enrollments: match
        ? [{ group_id: match.id, price_override: null, prepaid_sessions: null }]
        : [],
    })
    lineMeta.push({ name: line.name, hadGroup: match != null })
  }

  if (rows.length === 0) return result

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
