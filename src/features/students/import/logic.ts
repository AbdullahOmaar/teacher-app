/**
 * منطق استيراد الطلاب من Excel/CSV — دوال نقية بلا أي اعتماد على المتصفح
 * أو Supabase أو مكتبة القراءة (قابلة للاختبار منفردة):
 * • تطبيع الترويسات ورسم خريطة الأعمدة (مطابقة تلقائية عربي/إنجليزي).
 * • تحويل الصفوف الخام (مصفوفة خلايا) لسجلات طالب مُطبَّعة.
 * • كشف التكرار والتحقق — قواعد التكرار الموثّقة:
 *   1) الكود: إن وُجد في الصف وطابق public_code لطالب حالي (بعد التطبيع:
 *      قصّ + أحرف كبيرة + إزالة بادئة #) ⇒ تكرار.
 *   2) موبايل الطالب: إن وُجد وطابق — بعد تطبيع الرقم المصري (أرقام فقط،
 *      إزالة 0020/20 الدولية وإعادة الصفر) — موبايل طالب حالي ⇒ تكرار.
 *      موبايل ولي الأمر ليس مفتاح تكرار وحده (إخوة يتشاركونه شرعياً).
 *   3) داخل الملف نفسه: نفس الكود أو نفس موبايل الطالب لصف سابق ⇒ تكرار
 *      (يُشار لرقم أول صف).
 *   4) الاسم بديلاً أخيراً (3A-913): صف بلا كود ولا موبايل لا مفتاح له
 *      أصلاً — فمطابقة الاسم المُطبَّع (قصّ + مسافات موحدة + لاتيني
 *      صغير) وحدها تكفي: ضد طالب حالي بنفس الاسم، أو ضد صف سابق بلا
 *      مفتاح بنفس الاسم. بدون هذه القاعدة كان ملف أسماء فقط (أو صفوف
 *      بلا كود/موبايل) يستورد المكرر فعلاً رغم وعد الواجهة «المكرر
 *      هيتخطى تلقائياً». الإيجاب الكاذب ممكن (اسمان متطابقان لطالبين
 *      مختلفين بلا مفاتيح) — والمعاينة تعرض السبب صراحة والمدرس يضمّ
 *      الصف بنقرة واحدة إن كان طالباً مختلفاً فعلاً.
 * • أخطاء تمنع الحفظ: غياب الاسم، سعر خاص غير رقمي/سالب، أو موبايل
 *   موجود لكن أرقامه خارج 7–15 رقماً.
 * • أرقام عربية مشرقية/ممتدة (٠-٩/۰-۹) مرفوضة في الحقول الرقمية
 *   (موبايل الطالب/ولي الأمر والسعر الخاص) برسالة تسمّي المشكلة —
 *   كانت تُقبل صامتة في موبايل ولي الأمر تحديداً: المعاينة تعلّمه
 *   «جاهز» ثم يفشل الحفظ عند createStudent (عيب زين MR-D19).
 * • خلية صيغة (تبدأ بـ = مثل ‎=HYPERLINK(...)‎) خطأ في أي حقل —
 *   الصيغة ليست قيمة، فلا تُعلَّم «جاهز» أبداً (عيب زين MR-D19).
 * • موبايل ولي الأمر يُحقَّق في المعاينة بنفس قاعدة موبايل الطالب
 *   (7–15 رقماً بعد التطبيع) برسالة ولي الأمر — لا يُكتشف عند الحفظ فقط.
 * • تحذير حد الخطة (planLimitWarning): يُحسب في المعاينة من حدّ
 *   الطلاب الفعّال وعدد المستوردين — تحذير فقط لا حظر؛ الحارس
 *   الخادمي يبقى assertStudentsLimit عند الحفظ صفاً صفاً.
 * أعمدة القالب هي نفس أسماء أعمدة تصدير الطلاب في وحدة الإعدادات
 * (settings/api ‏buildStudentsCsv) قدر الإمكان حتى يتوافق التصدير مع
 * الاستيراد ذهاباً وإياباً، + عمود اختياري «سعر خاص» للتسجيل.
 */

import { t } from '../../../i18n'
import { normalizeGuardianPhone } from '../../../lib/guardianPhone'
import { normalizeEgyptianLocal, toLatinDigits } from '../../../lib/phone'
import { cleanText } from '../../../lib/text'

export type ImportField =
  | 'name'
  | 'code'
  | 'grade'
  | 'school'
  | 'phone'
  | 'guardian_name'
  | 'guardian_phone'
  | 'group_name'
  | 'level_note'
  | 'price_override'

export const IMPORT_FIELDS: { field: ImportField; label: string }[] = [
  { field: 'name', label: t('students.impFieldName') },
  { field: 'code', label: t('students.impFieldCode') },
  { field: 'grade', label: t('students.impFieldGrade') },
  { field: 'school', label: t('students.impFieldSchool') },
  { field: 'phone', label: t('students.impFieldPhone') },
  { field: 'guardian_name', label: t('students.impFieldGuardianName') },
  { field: 'guardian_phone', label: t('students.impFieldGuardianPhone') },
  { field: 'group_name', label: t('students.impFieldGroupName') },
  { field: 'level_note', label: t('students.impFieldLevelNote') },
  { field: 'price_override', label: t('students.impFieldPriceOverride') },
]

/** ترويسات القالب بالترتيب — تطابق تصدير الطلاب + «سعر خاص» أخيراً */
export const TEMPLATE_HEADERS = [
  'الكود',
  'الاسم',
  'الصف',
  'المدرسة',
  'موبايل الطالب',
  'ولي الأمر',
  'موبايل ولي الأمر',
  'المجموعة',
  'ملاحظة المستوى',
  'سعر خاص',
]

/** صف المثال الوحيد في القالب — واضح أنه مثال من الاسم نفسه */
export const TEMPLATE_EXAMPLE_ROW = [
  '',
  'مثال: أحمد محمد علي',
  '3 ثانوي',
  'مدرسة النور الثانوية',
  '01001234567',
  'محمد علي',
  '01112223334',
  '',
  'مستواه كويس في الجبر',
  '',
]

/** أسماء بديلة شائعة لكل حقل (تُطبَّع قبل المقارنة بـ normalizeHeader) */
const HEADER_ALIASES: Record<ImportField, string[]> = {
  name: ['الاسم', 'اسم الطالب', 'name', 'student name', 'student', 'full name'],
  code: ['الكود', 'كود الطالب', 'code', 'student code', 'public code', 'id'],
  grade: ['الصف', 'المرحلة', 'الصف الدراسي', 'grade', 'level', 'class'],
  school: ['المدرسة', 'school'],
  phone: [
    'موبايل الطالب',
    'هاتف الطالب',
    'رقم الطالب',
    'الموبايل',
    'الهاتف',
    'الرقم',
    'phone',
    'mobile',
    'student phone',
    'student mobile',
  ],
  guardian_name: ['ولي الأمر', 'اسم ولي الأمر', 'guardian', 'guardian name', 'parent', 'parent name'],
  guardian_phone: [
    'موبايل ولي الأمر',
    'هاتف ولي الأمر',
    'رقم ولي الأمر',
    'guardian phone',
    'guardian mobile',
    'parent phone',
    'parent mobile',
  ],
  group_name: ['المجموعة', 'المجموعات', 'اسم المجموعة', 'group', 'group name', 'groups'],
  level_note: ['ملاحظة المستوى', 'ملاحظات', 'ملاحظة', 'notes', 'note', 'level note', 'level notes', 'remarks'],
  price_override: ['سعر خاص', 'السعر الخاص', 'السعر', 'price', 'price override', 'custom price'],
}

/** تطبيع ترويسة للمقارنة: قصّ، مسافات موحدة، لاتيني صغير، إزالة # و* وعلامات ترقيم طرفية */
function normalizeHeader(raw: unknown): string {
  return String(raw ?? '')
    .trim()
    .toLowerCase()
    .replace(/[#*_«»"]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
}

const ALIAS_INDEX = new Map<string, ImportField>()
for (const [field, aliases] of Object.entries(HEADER_ALIASES) as [ImportField, string[]][]) {
  for (const a of aliases) ALIAS_INDEX.set(normalizeHeader(a), field)
}

/**
 * رسم خريطة الأعمدة تلقائياً: لكل عمود في الملف الحقل المطابق أو null
 * (يُتجاهل). أول عمود يفوز عند تنافس عمودين على نفس الحقل.
 */
export function autoMapHeaders(headers: unknown[]): (ImportField | null)[] {
  const used = new Set<ImportField>()
  return headers.map((h) => {
    const field = ALIAS_INDEX.get(normalizeHeader(h))
    if (!field || used.has(field)) return null
    used.add(field)
    return field
  })
}

/**
 * تطبيع رقم هاتف: الصيغة المحلية الموحدة 01xxxxxxxxx (دفعة 11): أرقام
 * عربية مشرقية/ممتدة تُحوَّل للاتينية أولاً (140)، والبادئة الدولية
 * المصرية تُفكّ، والصفر الأول المفقود يُستعاد (177 — Excel/CSV يحوّل
 * خلية الموبايل الرقمية لرقم فتسقط الـ 0). غير الصالح كموبايل مصري
 * يرجع أرقاماً فقط (للمقارنة) — والتحقق يرفضه لاحقاً برسالة عربية.
 * يُستخدم للمقارنة وللتخزين معاً حتى تكون الأرقام المستوردة بنفس
 * صيغة المدخلة يدوياً.
 */
function normalizePhone(raw: unknown): string {
  if (raw == null) return ''
  const local = normalizeEgyptianLocal(String(raw))
  if (local) return local
  return toLatinDigits(String(raw)).replace(/\D/g, '')
}

/** تطبيع كود طالب للمقارنة */
function normalizeCode(raw: unknown): string {
  return String(raw ?? '')
    .trim()
    .replace(/^#+/, '')
    .toUpperCase()
}

/** تطبيع اسم للمقارنة (قاعدة 4): قصّ + مسافات داخلية موحدة + لاتيني صغير */
function normalizeName(raw: string): string {
  return raw.trim().replace(/\s+/g, ' ').toLowerCase()
}

function cellText(v: unknown): string {
  if (v == null) return ''
  // قصّ + دمج مسافات داخلية (دفعة 11 — 143): نصوص الخلايا تُخزَّن نظيفة
  return cleanText(String(v))
}

/** سجل طالب مُستخرج من صف واحد بعد تطبيق خريطة الأعمدة */
export interface ParsedStudentRow {
  /** رقم الصف في الملف (1 = أول صف بيانات بعد الترويسات) */
  rowNumber: number
  name: string
  code: string | null
  grade: string | null
  school: string | null
  phone: string | null
  guardian_name: string | null
  guardian_phone: string | null
  group_name: string | null
  /** نص الخلية كما كتبه المدرس — لرسالة الخطأ (الموبايل المطبَّع بيبان مقطوع) */
  phone_raw?: string | null
  level_note: string | null
  /** نص السعر الخاص كما في الخلية (التحقق الرقمي في مرحلة التصنيف) */
  price_raw: string | null
}

/** تحويل صفوف خام (بعد صف الترويسات) لسجلات — الصفوف الفارغة تماماً تُتخطى */
export function rowsToStudents(
  rawRows: unknown[][],
  mapping: (ImportField | null)[],
): ParsedStudentRow[] {
  const out: ParsedStudentRow[] = []
  rawRows.forEach((cells, idx) => {
    const values = new Map<ImportField, string>()
    mapping.forEach((field, colIdx) => {
      if (!field) return
      const text = cellText(cells[colIdx])
      if (text) values.set(field, text)
    })
    if (values.size === 0) return
    const get = (f: ImportField) => values.get(f) ?? null
    const phoneNorm = (f: ImportField) => {
      const v = get(f)
      if (!v) return null
      return normalizePhone(v) || v
    }
    out.push({
      rowNumber: idx + 1,
      name: get('name') ?? '',
      code: get('code'),
      grade: get('grade'),
      school: get('school'),
      phone: phoneNorm('phone'),
      phone_raw: get('phone'),
      guardian_name: get('guardian_name'),
      guardian_phone: normalizeGuardianPhone(get('guardian_phone') ?? '') ?? get('guardian_phone'),
      group_name: get('group_name'),
      level_note: get('level_note'),
      price_raw: get('price_override'),
    })
  })
  return out
}

type RowStatus = 'ready' | 'duplicate' | 'error'

export interface ClassifiedRow {
  row: ParsedStudentRow
  status: RowStatus
  /** سبب التكرار/الخطأ بالعربي — فارغ للجاهز */
  reason: string
  /** السعر الخاص المحلّل (null = سعر المجموعة الافتراضي) */
  price_override: number | null
}

/** الحد الأدنى/الأقصى المقبول لأرقام هاتف موجودة في الصف */
function isPlausiblePhone(normalized: string): boolean {
  return normalized.length >= 7 && normalized.length <= 15
}

/**
 * أرقام عربية مشرقية (٠-٩ ‏U+0660–U+0669) وممتدة (۰-۹ ‏U+06F0–U+06F9):
 * ليست أرقاماً ASCII فتُحذف صامتة عند أي تطبيع بـ \D — لذلك تُكتشف
 * هنا صراحة قبل أي تطبيع، برسالة تسمّي المشكلة بدل «شكله غير صالح».
 */
const ARABIC_INDIC_RE = /[٠-٩۰-۹]/
export function hasArabicIndicDigits(value: string): boolean {
  return ARABIC_INDIC_RE.test(value)
}

/** خلية صيغة جدول (تبدأ بـ = بعد القصّ) — ليست قيمة مهما بدا محتواها */
export function isFormulaCell(value: string): boolean {
  return value.trim().startsWith('=')
}

const FIELD_LABEL = new Map<ImportField, string>(
  IMPORT_FIELDS.map((f) => [f.field, f.label]),
)

/** أول خلية صيغة في الصف (حقل + قيمة) — null إن لم توجد */
function findFormulaCell(row: ParsedStudentRow): { field: ImportField; value: string } | null {
  const values: [ImportField, string | null][] = [
    ['name', row.name],
    ['code', row.code],
    ['grade', row.grade],
    ['school', row.school],
    ['phone', row.phone],
    ['guardian_name', row.guardian_name],
    ['guardian_phone', row.guardian_phone],
    ['group_name', row.group_name],
    ['level_note', row.level_note],
    ['price_override', row.price_raw],
  ]
  for (const [field, value] of values) {
    if (value != null && value !== '' && isFormulaCell(value)
      && !(field === 'guardian_phone' && normalizeGuardianPhone(value))) return { field, value }
  }
  return null
}

/**
 * تحذير حد خطة الطلاب في المعاينة — تحذير فقط لا حظر: الحارس
 * الخادمي (assertStudentsLimit) هو من يرفض عند الحفظ صفاً صفاً.
 * limit ‏null = بلا حد معروف (أو RPC ‏0062 غائب) ⇒ بلا تحذير أبداً.
 */
export type PlanLimitWarning =
  | { kind: 'reached'; used: number; limit: number }
  | { kind: 'exceeds'; used: number; limit: number; importCount: number; saveable: number }

export function planLimitWarning(
  limit: number | null,
  used: number,
  importCount: number,
): PlanLimitWarning | null {
  if (limit == null || importCount <= 0) return null
  const remaining = limit - used
  if (remaining <= 0) return { kind: 'reached', used, limit }
  if (importCount <= remaining) return null
  return { kind: 'exceeds', used, limit, importCount, saveable: remaining }
}

/**
 * (QA-2) مطابقة اسم مجموعة من الملف بمجموعات المدرس — بتطبيع الاسم نفسه
 * المستخدم في مطابقة الطلاب. الأولوية للمجموعة غير المؤرشفة لو الاسم مكرر.
 * null = مفيش مجموعة بالاسم ده ⇒ الصف يبان خطأ في المعاينة بدل ما يدخل
 * «بلا مجموعة» بصمت (تصدير ← استيراد كان بيضيّع التسجيل والفواتير).
 */
export function matchGroupByName<T extends { name: string; archived_at?: string | null }>(
  name: string | null,
  groups: T[],
): T | null {
  if (!name) return null
  const key = normalizeName(name)
  if (!key) return null
  const hits = groups.filter((g) => normalizeName(g.name) === key)
  return hits.find((g) => g.archived_at == null) ?? hits[0] ?? null
}

/**
 * تصنيف كل صف: خطأ ← تكرار (قاعدة بيانات ثم داخل الملف) ← جاهز.
 * existing: طلاب المدرس الحاليون (نحتاج الاسم والكود والموبايل).
 */
export function classifyRows(
  rows: ParsedStudentRow[],
  existing: { name: string; public_code: string; phone: string | null }[],
  /**
   * صفوف لازم تتعلّم «خطأ» مهما كانت بياناتها (OS-2020): اللصق الحر ممكن
   * يجيب سطر مش مفهوم (اسم بلا رقم، أو سطر اتقسم غلط) — بيتعلّم ويستبعد
   * بدل ما يتضاف ناقصاً. الأرقام ١-based زي أرقام صفوف المعاينة.
   */
  forceErrorRows?: Set<number>,
  /**
   * (QA-2) فحص عمود «المجموعات»: يُمرَّر فقط لما المدرس ما اختارش مجموعة
   * للكل فوق. اسم مجموعة مش موجودة ⇒ الصف خطأ صريح لا استيراد بلا تسجيل.
   */
  groupCheck?: { groups: { name: string; archived_at?: string | null }[] } | null,
): ClassifiedRow[] {
  const existingByCode = new Map<string, string>()
  const existingByPhone = new Map<string, string>()
  const existingByName = new Map<string, string>()
  for (const s of existing) {
    const code = normalizeCode(s.public_code)
    if (code) existingByCode.set(code, s.public_code)
    const phone = normalizePhone(s.phone)
    if (phone) existingByPhone.set(phone, phone)
    const name = normalizeName(s.name)
    if (name) existingByName.set(name, s.name)
  }
  const seenCodes = new Map<string, number>()
  const seenPhones = new Map<string, number>()
  const seenNames = new Map<string, number>()

  return rows.map((row, rowIdx) => {
    if (forceErrorRows?.has(rowIdx + 1)) {
      return {
        row,
        status: 'error' as RowStatus,
        reason: t('students.impReasonUnclearLine'),
        price_override: null,
      }
    }
    // — خلية صيغة أولاً: الصيغة ليست قيمة — تُرفض برسالة تسمّي الحقل
    const formula = findFormulaCell(row)
    if (formula) {
      return {
        row,
        status: 'error' as RowStatus,
        reason: t('students.impReasonFormulaCell', {
          field: FIELD_LABEL.get(formula.field) ?? formula.field,
          value: formula.value,
        }),
        price_override: null,
      }
    }
    // — أخطاء بنيوية أولاً
    if (!row.name) {
      return { row, status: 'error' as RowStatus, reason: t('students.impReasonNameEmpty'), price_override: null }
    }
    // (QA-2/٢) نفس حد الاسم في نموذج «طالب جديد» — كان الاستيراد بيعرض
    // «جاهز» وبعدين يفشل برسالة «الاسم إلزامي» وهي مش صحيحة.
    if (row.name.length > 200) {
      return { row, status: 'error' as RowStatus, reason: t('students.formNameTooLong'), price_override: null }
    }
    // — أرقام عربية في السعر: تُرفض برسالة تسمّي المشكلة (السعر حقل
    // رقمي بلا تطبيع أرقام — بخلاف الموبايلات: الأرقام العربية فيها
    // تُقبَل وتُحوَّل للاتينية عند التحليل (دفعة 11 — 140) فلا تصل هنا).
    if (row.price_raw != null && row.price_raw !== '' && hasArabicIndicDigits(row.price_raw)) {
      return {
        row,
        status: 'error' as RowStatus,
        reason: t('students.impReasonPriceArabicDigits', { price: row.price_raw }),
        price_override: null,
      }
    }
    // (QA-2) عمود «المجموعات»: اسم مش موجود ⇒ خطأ، لا استيراد بلا مجموعة
    if (groupCheck && row.group_name && !matchGroupByName(row.group_name, groupCheck.groups)) {
      return {
        row,
        status: 'error' as RowStatus,
        reason: `${t('groups.detailNotFoundTitle')}: ${row.group_name}`,
        price_override: null,
      }
    }
    let price: number | null = null
    if (row.price_raw != null && row.price_raw !== '') {
      const n = Number(String(row.price_raw).replace(/[,،\s]/g, ''))
      if (!Number.isFinite(n) || n < 0) {
        return {
          row,
          status: 'error' as RowStatus,
          reason: t('students.impReasonPriceInvalid', { price: row.price_raw }),
          price_override: null,
        }
      }
      price = n
    }
    if (row.phone) {
      const np = normalizePhone(row.phone)
      if (!isPlausiblePhone(np)) {
        return {
          row,
          status: 'error' as RowStatus,
          reason: t('students.impReasonPhoneInvalid', { phone: row.phone_raw ?? row.phone }),
          price_override: price,
        }
      }
    }
    // Validate the guardian contact on preview, including international numbers.
    if (row.guardian_phone) {
      if (!normalizeGuardianPhone(row.guardian_phone)) {
        return {
          row,
          status: 'error' as RowStatus,
          reason: t('students.impReasonGuardianPhoneInvalid', { phone: row.guardian_phone }),
          price_override: price,
        }
      }
    }

    // — تكرار ضد قاعدة البيانات
    const code = normalizeCode(row.code)
    if (code && existingByCode.has(code)) {
      return {
        row,
        status: 'duplicate' as RowStatus,
        reason: t('students.impReasonCodeExists', { code: row.code ?? '' }),
        price_override: price,
      }
    }
    const phone = normalizePhone(row.phone)
    if (phone && existingByPhone.has(phone)) {
      return {
        row,
        status: 'duplicate' as RowStatus,
        reason: t('students.impReasonPhoneExists', { phone: row.phone ?? '' }),
        price_override: price,
      }
    }

    // — تكرار داخل الملف نفسه
    if (code && seenCodes.has(code)) {
      return {
        row,
        status: 'duplicate' as RowStatus,
        reason: t('students.impReasonDupCodeInFile', { row: seenCodes.get(code) ?? 0 }),
        price_override: price,
      }
    }
    if (phone && seenPhones.has(phone)) {
      return {
        row,
        status: 'duplicate' as RowStatus,
        reason: t('students.impReasonDupPhoneInFile', { row: seenPhones.get(phone) ?? 0 }),
        price_override: price,
      }
    }
    if (code) seenCodes.set(code, row.rowNumber)
    if (phone) seenPhones.set(phone, row.rowNumber)

    // — قاعدة 4: صف بلا كود ولا موبايل — الاسم وحده هو المفتاح.
    // ضد قاعدة البيانات أولاً، ثم ضد صف سابق بلا مفتاح بنفس الاسم.
    // صف بمفتاح (كود/موبايل) لا يدخل هذه المقارنة إطلاقاً ولا يُسجَّل
    // فيها — حتى لا يُعلَّم طالب مختلف بنفس الاسم لمجرد تشابهه مع صف
    // سابق له مفتاح.
    if (!code && !phone) {
      const name = normalizeName(row.name)
      if (name && existingByName.has(name)) {
        return {
          row,
          status: 'duplicate' as RowStatus,
          reason: t('students.impReasonNameExists', { name: row.name }),
          price_override: price,
        }
      }
      if (name && seenNames.has(name)) {
        return {
          row,
          status: 'duplicate' as RowStatus,
          reason: t('students.impReasonDupNameInFile', { row: seenNames.get(name) ?? 0 }),
          price_override: price,
        }
      }
      if (name) seenNames.set(name, row.rowNumber)
    }

    return { row, status: 'ready' as RowStatus, reason: '', price_override: price }
  })
}

/** هل يبدو صف المثال في القالب؟ (حتى لا يُستورد لو رفعه المدرس كما هو) */
export function isTemplateExampleRow(row: ParsedStudentRow): boolean {
  return row.name.startsWith('مثال:')
}
