import { t } from '../../i18n'
import { db } from '../../lib/supabase'
import { friendlyDbError } from '../../lib/supabaseErrors'
import { normalizeStoredPhone, validateEgyptianMobile } from '../../lib/phone'
import { cleanText, stripHtmlTags } from '../../lib/text'
import { isMissingRpcFunction } from '../auth/api'
import { logActivity } from '../activity/api'
import { checkUsageLimit } from '../platform-admin/usage'
import type {
  EnrollmentInput,
  EnrollmentRow,
  Json,
  StudentInput,
  StudentRow,
} from '../../types/database'

const STUDENT_COLS =
  'id, teacher_id, public_code, name, grade, school, paused, phone, guardian_name, guardian_phone, level_note, created_at, updated_at'
const ENROLLMENT_COLS = 'id, teacher_id, student_id, group_id, price_override, prepaid_sessions, created_at'

export async function fetchStudents(teacherId: string): Promise<StudentRow[]> {
  const { data, error } = await db()
    .from('students')
    .select(STUDENT_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return data ?? []
}

/**
 * عدد الطلاب النشطين (غير المؤرشفين) — عدّ رأسي بلا تحميل صفوف
 * (صفحة الملف الشخصي — سطر الأرقام؛ نفس نمط عدّ التسجيلات).
 */
export async function fetchStudentsCount(teacherId: string): Promise<number> {
  const { count, error } = await db()
    .from('students')
    .select('id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq('paused', false)
  if (error) throw error
  return count ?? 0
}

export async function fetchStudent(teacherId: string, studentId: string): Promise<StudentRow | null> {
  const { data, error } = await db()
    .from('students')
    .select(STUDENT_COLS)
    .eq('teacher_id', teacherId)
    .eq('id', studentId)
    .maybeSingle()
  if (error) throw error
  return data ?? null
}

export async function fetchEnrollments(teacherId: string): Promise<EnrollmentRow[]> {
  const { data, error } = await db()
    .from('enrollments')
    .select(ENROLLMENT_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return data ?? []
}

export async function fetchStudentEnrollments(
  teacherId: string,
  studentId: string,
): Promise<EnrollmentRow[]> {
  const { data, error } = await db()
    .from('enrollments')
    .select(ENROLLMENT_COLS)
    .eq('teacher_id', teacherId)
    .eq('student_id', studentId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return data ?? []
}

/** أرصدة الطلاب من view ‏student_balances (محسوبة، غير مخزنة) */
export async function fetchStudentBalances(teacherId: string): Promise<Map<string, number>> {
  const { data, error } = await db()
    .from('student_balances')
    .select('teacher_id, student_id, balance')
    .eq('teacher_id', teacherId)
  if (error) throw error
  const map = new Map<string, number>()
  for (const row of data ?? []) {
    // أعمدة الـ view مولّدة nullable؛ تعريف الـ view يضمن وجودها فعلياً
    if (!row.student_id) continue
    map.set(row.student_id, Number(row.balance) || 0)
  }
  return map
}

/**
 * فحص مسبق ودود لحد الطلاب قبل الإدراج (0062 — الخطوة 5): عند بلوغ
 * الحد يُرفض برسالة ترقية عربية قبل أي كتابة. الدالة غائبة قبل
 * تطبيق 0062 فيُتخطى الفحص (null) — والتريجر الخادمي
 * ‏students_limit_trg هو الحارس النهائي بعد التطبيق.
 */
export async function assertStudentsLimit(teacherId: string): Promise<void> {
  const check = await checkUsageLimit(teacherId, 'max_students')
  if (check && !check.allowed) {
    throw new Error(t('settings.usageLimitStudentsReached'))
  }
}

/**
 * تحقق نقي من موبايلات الطالب (3A-913 — يغطي 3A-910 أيضاً): أي رقم
 * غير فارغ لازم يكون موبايلاً مصرياً صالحاً (010/011/012/015، 11 رقماً).
 * الفارغ مسموح (الحقلان اختياريان). يعيد رسالة الخطأ العربية أو null.
 * المدقق هو المشترك validateEgyptianMobile (MR-D44/MR-D53) — الأرقام
 * العربية تُحوَّل للاتينية أولاً داخل المدقق نفسه.
 */
export function validateStudentPhones(
  input: Pick<StudentInput, 'phone' | 'guardian_phone'>,
): string | null {
  if (input.phone != null && input.phone.trim() !== '' && validateEgyptianMobile(input.phone) === null) {
    return t('students.formPhoneError')
  }
  if (
    input.guardian_phone != null &&
    input.guardian_phone.trim() !== '' &&
    validateEgyptianMobile(input.guardian_phone) === null
  ) {
    return t('students.formGuardianPhoneError')
  }
  return null
}

/**
 * تحقق نقي من اسم الطالب (طلب المالك 2026-12-11): اسم من أرقام أو رموز
 * بس («1234567890») كان بيتحفظ في الداتابيز.
 * القاعدة: الاسم لازم يحتوي حرفاً واحداً على الأقل (عربي/لاتيني)،
 * ويُسمح فيه بالأرقام والمسافات و«-» و«'» و«.» كأجزاء من اسم حقيقي
 * («طالب 1»، «TEST-D116») — وترفض الرموز الغريبة (@#$%<>…).
 * يعيد رسالة الخطأ العربية أو null. الاسم الفاضي له رسالة الإلزام.
 */
export function validateStudentName(name: string): string | null {
  const trimmed = name.trim()
  if (!trimmed) return null
  // لا حرف واحد في الاسم؟ أرقام/رموز بس → مرفوض
  if (!/\p{L}/u.test(trimmed)) {
    return t('students.formNameNoDigits')
  }
  // رموز غريبة (خارج الحروف والأرقام والمسافات و«-» «'» «.») → مرفوض
  if (!/^[\p{L}\p{N}\s'\u2019.\-]+$/u.test(trimmed)) {
    return t('students.formNameNoSymbols')
  }
  return null
}

/**
 * تطبيع إدخال طالب قبل أي حفظ (دفعة 11): نصوص حرة منظفة (143 — قصّ +
 * دمج مسافات) وموبايلات بصيغة التخزين الموحدة 01xxxxxxxxx (140/177 —
 * أرقام عربية تُحوَّل للاتينية، والصفر المفقود يُستعاد). غير الصالح
 * يُترك خاماً ليرفضه validateStudentPhones برسالة عربية. تُستدعى من
 * كل مسارات الحفظ حتى لا يفلت أي مسار — بما فيها حمولة الاستيراد
 * الجماعي (bulkRowPayload — MR-D82).
 */
export function normalizeStudentInput(input: StudentInput): StudentInput {
  const cleanNullable = (v: string | null): string | null =>
    v == null ? null : cleanText(v)
  // (D6): الأسماء تُنزع وسومها قبل التنظيف — اسم ملصوق فيه وسوم كان
  // يُخزَّن حرفياً ويظهر مشوّهاً في القوائم.
  const cleanName = (v: string): string => cleanText(stripHtmlTags(v))
  return {
    ...input,
    name: cleanName(input.name),
    grade: cleanNullable(input.grade),
    school: cleanNullable(input.school),
    phone: normalizeStoredPhone(input.phone),
    guardian_name: input.guardian_name == null ? null : cleanName(input.guardian_name),
    guardian_phone: normalizeStoredPhone(input.guardian_phone),
    level_note: cleanNullable(input.level_note),
  }
}

/**
 * توحيد موبايلات الطالب لصيغة التخزين الموحدة 01xxxxxxxxx (MR-D44) —
 * وحدة مختبَرة مباشرة (اختبارات الانحدار بالإدخال المرصود): مسارات
 * الحفظ نفسها تطبع الموبايلات عبر normalizeStudentInput (نفس التحويل
 * حرفياً — normalizeStoredPhone يطبّق validateEgyptianMobile نفسه)،
 * فهذه الدالة مرجع الوحدة لا نقطة استدعاء في مسارات الحفظ.
 */
export function normalizeStudentPhones(
  input: Pick<StudentInput, 'phone' | 'guardian_phone'>,
): Pick<StudentInput, 'phone' | 'guardian_phone'> {
  const normalize = (v: string | null): string | null => {
    if (v == null || v.trim() === '') return v
    return validateEgyptianMobile(v) ?? v
  }
  return { phone: normalize(input.phone), guardian_phone: normalize(input.guardian_phone) }
}

/** (MR-D124) صدام رقم موبايل مع طالب تاني في نفس السنتر */
export interface StudentPhoneClash {
  id: string
  name: string
  field: 'phone' | 'guardian_phone'
}

/**
 * كشف رقم موبايل مسجّل لطالب تاني قبل الحفظ (MR-D124): كان الرقم
 * المكرر بيتقبل بصمت بلا أي تحذير. ده كشف للتحذير مش منع — إخوات
 * بيشاركوا رقم ولي الأمر فالمنع هيمنع تسجيل مشروع؛ القرار للمدرس.
 * يقارن بالصيغة المخزّنة الموحّدة (نفس normalizeStudentPhones) وبلا
 * حساب الطالب نفسه عند التعديل.
 */
export async function findStudentPhoneClash(
  teacherId: string,
  input: Pick<StudentInput, 'phone' | 'guardian_phone'>,
  excludeStudentId?: string,
): Promise<StudentPhoneClash | null> {
  const { phone, guardian_phone } = normalizeStudentPhones(input)
  const clauses: string[] = []
  if (phone) clauses.push(`phone.eq.${phone}`)
  if (guardian_phone) clauses.push(`guardian_phone.eq.${guardian_phone}`)
  if (clauses.length === 0) return null
  let query = db()
    .from('students')
    .select('id, name, phone, guardian_phone')
    .eq('teacher_id', teacherId)
    .or(clauses.join(','))
    .limit(5)
  if (excludeStudentId) query = query.neq('id', excludeStudentId)
  const { data, error } = await query
  if (error) throw friendlyDbError(error, t('common.unknownError'), t('common.unknownError'))
  const row = (data ?? [])[0]
  if (!row) return null
  return {
    id: row.id,
    name: row.name,
    field: phone && row.phone === phone ? 'phone' : 'guardian_phone',
  }
}

export async function createStudent(teacherId: string, input: StudentInput): Promise<StudentRow> {
  const normalized = normalizeStudentInput(input)
  // (طلب المالك 2026-12-11) اسم من أرقام/رموز بس مرفوض على كل مسار
  // إنشاء — مش في النموذج بس.
  const nameIssue = validateStudentName(normalized.name)
  if (nameIssue) throw new Error(nameIssue)
  const phoneError = validateStudentPhones(normalized)
  if (phoneError) throw new Error(phoneError)
  await assertStudentsLimit(teacherId)
  // public_code لا يُرسل: الـ trigger يولّد كوداً عشوائياً من 8 أحرف
  const { data, error } = await db()
    .from('students')
    .insert({ teacher_id: teacherId, ...normalized })
    .select(STUDENT_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return data
}

/** تسجيل واحد داخل إنشاء ذري (0082): مجموعة + سعر خاص + حصص مسبقة */
export interface AtomicEnrollmentInput {
  group_id: string
  price_override: number | null
  prepaid_sessions: number | null
}

/**
 * ترجمة رسائل دالة 0082 المميزة إلى رسائل عربية دقيقة — نفس مفردات
 * حراس العميل (enrollGroupFull/enrollGroupArchived) حتى لا يرى
 * المستخدم أي نص خام من الخادم. حد الطلاب يمرّ عبر friendlyDbError
 * (نفس رسالة الترقية في createStudent).
 */
export function mapCreateStudentWithEnrollmentsError(error: unknown): Error {
  // خطأ PostgREST كائن عادي {code, message} لا Error — اقرأ message
  // من الخاصية مباشرة (نفس شكل الخطأ في friendlyDbError).
  const message =
    typeof (error as { message?: unknown } | null)?.message === 'string'
      ? (error as { message: string }).message
      : ''
  const full = message.match(/group_full:(\d+)/)
  if (full) return new Error(t('students.enrollGroupFull', { capacity: Number(full[1]) }))
  const archived = message.match(/group_archived:(.+)/)
  if (archived) return new Error(t('students.enrollGroupArchived', { name: archived[1].trim() }))
  if (message.includes('invalid phone')) return new Error(t('students.formPhoneError'))
  if (message.includes('invalid guardian phone'))
    return new Error(t('students.formGuardianPhoneError'))
  if (message.includes('name too long')) return new Error(t('students.formNameTooLong'))
  if (message.includes('invalid name')) return new Error(t('students.formNameRequired'))
  if (message.includes('forbidden')) return new Error(t('assistant.errForbidden'))
  return friendlyDbError(error, t('students.enrollError'))
}

function parseStudentRow(data: unknown): StudentRow {
  if (typeof data !== 'object' || data === null) throw new Error(t('students.enrollError'))
  const row = data as Record<string, unknown>
  if (
    typeof row.id !== 'string' ||
    typeof row.teacher_id !== 'string' ||
    typeof row.public_code !== 'string' ||
    typeof row.name !== 'string'
  ) {
    throw new Error(t('students.enrollError'))
  }
  return row as unknown as StudentRow
}

/**
 * إنشاء طالب وتسجيله في مجموعاته ذرياً عبر دالة 0082 (MR-D16):
 * أي رفض (سعة ممتلئة/مجموعة مؤرشفة/حد الطلاب) يتراجع عن الكل — بلا
 * طالب يتيم إطلاقاً، والضغطة الثانية لا تنشئ مكرراً. الكود العام
 * اختياري: الاستيراد ذهاباً وإياباً يمرّر كوده الصريح، وغيره يتركه
 * للتريجر. التحقق المسبق للهواتف يبقى في العميل (validateStudentPhones)
 * قبل النداء حتى لا تصل الدالة مدخلات مرفوضة أصلاً.
 * قبل تطبيق 0082 عند بوابة التجميد ترجع الدالة غائبة (PGRST202) —
 * حينها المسار القديم خطوتين (نفس سلوك ما قبل هذا الإصلاح) حتى
 * تُطبَّق المهاجرة؛ بعدها الذرية كاملة.
 */
/**
 * توكنات نداءات الإنشاء الجارية (MR-D116): ضغطتان في نفس اللحظة
 * بنفس التوكن = نداء شبكة واحد وطالب واحد. التوكن يُنشأ مرة واحدة
 * لكل فتح للفورم، ويُحرَّر بعد استقرار النداء (نجاحاً أو فشلاً) حتى
 * تبقى إعادة المحاولة بعد فشل حقيقي ممكنة.
 */
const inFlightStudentCreates = new Map<string, Promise<StudentRow>>()

export async function createStudentWithEnrollments(
  teacherId: string,
  input: StudentInput,
  enrollments: AtomicEnrollmentInput[],
  publicCode?: string | null,
  requestToken?: string | null,
): Promise<StudentRow> {
  const token = (requestToken ?? '').trim()
  if (token) {
    const running = inFlightStudentCreates.get(token)
    if (running) return running
  }
  const run = insertStudentWithEnrollments(teacherId, input, enrollments, publicCode)
  if (!token) return run
  inFlightStudentCreates.set(token, run)
  const cleanup = () => {
    if (inFlightStudentCreates.get(token) === run) inFlightStudentCreates.delete(token)
  }
  // تنظيف بعد الاستقرار — بلا ابتلاع خطأ النداء نفسه (يرجع للمتصل)
  void run.then(cleanup, cleanup)
  return run
}

async function insertStudentWithEnrollments(
  teacherId: string,
  input: StudentInput,
  enrollments: AtomicEnrollmentInput[],
  publicCode?: string | null,
): Promise<StudentRow> {
  const normalized = normalizeStudentInput(input)
  // (طلب المالك 2026-12-11) اسم من أرقام/رموز بس مرفوض على كل مسار
  // إنشاء — مش في النموذج بس.
  const nameIssue = validateStudentName(normalized.name)
  if (nameIssue) throw new Error(nameIssue)
  const phoneError = validateStudentPhones(normalized)
  if (phoneError) throw new Error(phoneError)
  await assertStudentsLimit(teacherId)
  // حمولة JSON تُبنى ككائنات حرفية طازجة (سابقة ledgerApi لـ p_lines):
  // الأنواع المسمّاة بلا فهرس نصي لا تُسند لـ Json مباشرة.
  const { data, error } = await db().rpc('create_student_with_enrollments', {
    p_teacher_id: teacherId,
    p_student: {
      name: normalized.name,
      grade: normalized.grade,
      school: normalized.school,
      phone: normalized.phone,
      guardian_name: normalized.guardian_name,
      guardian_phone: normalized.guardian_phone,
      level_note: normalized.level_note,
      paused: normalized.paused,
    },
    p_enrollments: enrollments.map((e) => ({
      group_id: e.group_id,
      price_override: e.price_override,
      prepaid_sessions: e.prepaid_sessions,
    })),
    p_public_code: publicCode ?? null,
  })
  if (!error) return parseStudentRow(data)
  if (isMissingRpcFunction(error as { code?: string; message?: string })) {
    const student = publicCode
      ? await createStudentWithPublicCode(teacherId, normalized, publicCode)
      : await createStudent(teacherId, normalized)
    for (const e of enrollments) {
      await upsertEnrollment(teacherId, { student_id: student.id, ...e })
    }
    return student
  }
  throw mapCreateStudentWithEnrollmentsError(error)
}

/** حجم دفعة الاستيراد الجماعي للنداء الواحد (0088): 200 طالب = 4 نداءات. */
export const IMPORT_BULK_CHUNK_SIZE = 50

/** صف واحد في دفعة الاستيراد الجماعي — نفس حمولة 0082 للصف الواحد. */
export interface BulkImportRow {
  rowNumber: number
  student: StudentInput
  enrollments: AtomicEnrollmentInput[]
  publicCode?: string | null
}

/** نتيجة صف واحد من دالة 0088 — error علامة (marker) لا رسالة عرض. */
export interface BulkImportRowResult {
  row_number: number
  ok: boolean
  student_id: string | null
  public_code: string | null
  error: string | null
}

/**
 * ترجمة علامة خطأ صف في الاستيراد الجماعي لرسالة عربية — نفس مفردات
 * 0082 (group_full/group_archived/الهواتف/الاسم) + علامتا الدفعة
 * (duplicate_code/limit_reached). رسالة عربية جاهزة من مسار الرجوع
 * القديم تمرّ كما هي (لا تبدأ بأي علامة ASCII معروفة).
 */
export function mapBulkImportRowError(error: string | null, code?: string | null): string | null {
  if (error == null || error === '') return null
  if (error === 'duplicate_code') return t('students.impReasonCodeExists', { code: code ?? '' })
  if (error.includes('limit_reached')) return t('settings.usageLimitStudentsReached')
  if (/^(group_full|group_archived|invalid |forbidden|too_many_rows)/.test(error)) {
    return mapCreateStudentWithEnrollmentsError({ message: error }).message
  }
  return error
}

export function bulkRowPayload(row: BulkImportRow): Json {
  // نفس تطبيع بقية مسارات الحفظ (MR-D82): الحمولة كانت ترسل الموبايلات
  // خاماً — فموبايل بالجزء الوطني وحده (10 أرقام) كان يصل الدالة كما
  // كُتب بينما كل مسار آخر يخزّنه موحّداً 01xxxxxxxxx.
  const s = normalizeStudentInput(row.student)
  return {
    row_number: row.rowNumber,
    student: {
      name: s.name,
      grade: s.grade,
      school: s.school,
      phone: s.phone,
      guardian_name: s.guardian_name,
      guardian_phone: s.guardian_phone,
      level_note: s.level_note,
      paused: s.paused,
    },
    enrollments: row.enrollments.map((e) => ({
      group_id: e.group_id,
      price_override: e.price_override,
      prepaid_sessions: e.prepaid_sessions,
    })),
    public_code: row.publicCode ?? null,
  }
}

export function parseBulkResults(data: unknown): BulkImportRowResult[] {
  if (typeof data !== 'object' || data === null) throw new Error(t('students.importErrorFallback'))
  const results = (data as Record<string, unknown>).results
  if (!Array.isArray(results)) throw new Error(t('students.importErrorFallback'))
  return results.map((r) => {
    const row = r as Record<string, unknown>
    return {
      row_number: typeof row.row_number === 'number' ? row.row_number : 0,
      ok: row.ok === true,
      student_id: typeof row.student_id === 'string' ? row.student_id : null,
      public_code: typeof row.public_code === 'string' ? row.public_code : null,
      error: typeof row.error === 'string' ? row.error : null,
    }
  })
}

/**
 * استيراد جماعي عبر دالة 0088 (MR-D38): الدفعة كلها في نداءات RPC
 * مقطّعة 50 صفاً — 200 طالب = 4 طلبات بدل ≈1800 في المسار القديم
 * (أو 400 مع 0082 مطبّقة: فحص حد + RPC لكل طالب). قبل تطبيق 0088
 * ترجع الدالة غائبة (PGRST202) فيُستخدم مسار الرجوع القديم صفاً صفاً
 * (نفس سلوك اليوم تماماً) حتى تُطبَّق المهاجرة؛ بعدها المسار الجماعي
 * كاملاً. الدالة كلية: كل صف مدخل له نتيجة واحدة في المخرجات مهما
 * حدث — فشل نداء مقطّع يحوَّل لصفوف فاشلة برسالة الخطأ نفسها (لا
 * رمي استثناء يضيّع محاسبة الصفوف).
 */
export async function importStudentsBulk(
  teacherId: string,
  rows: BulkImportRow[],
): Promise<BulkImportRowResult[]> {
  if (rows.length === 0) return []
  // حد الخطة يُفحص بالعدد المطلوب كله قبل أي كتابة (عيب QA 2026-12-11):
  // التريجر الخادمي يفحص صفاً صفاً، والدفعة تُنفَّذ في استدعاء واحد
  // فتقرأ كلها نفس العدّ القديم — فدخل ١٠ طلاب على حد ٥٠ والحساب ٤١
  // وبقي ٥١. الفحص هنا يمنع التجاوز برسالة عربية واضحة قبل الإرسال.
  const limitCheck = await checkUsageLimit(teacherId, 'max_students')
  if (limitCheck && limitCheck.limit !== null && limitCheck.used + rows.length > limitCheck.limit) {
    const remaining = Math.max(0, limitCheck.limit - limitCheck.used)
    throw new Error(t('settings.usageLimitStudentsBatch', { remaining, adding: rows.length }))
  }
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
      res = await db().rpc('import_students_bulk', {
        p_teacher_id: teacherId,
        p_rows: chunk.map(bulkRowPayload),
      })
    } catch (err) {
      // فشل نقل (شبكة) — الصفوف غير محسومة: فاشلة بالرسالة، ويكمل
      // المقطع التالي (قد ينجح إن كان العطل عابراً).
      failedChunk(chunk, err instanceof Error ? err.message : t('students.impApiAddFailed'))
      continue
    }
    if (res.error) {
      // 0088 غائبة — قبل إنشاء أي صف (المقطع الأول حتماً) — الرجوع
      // القديم للدفعة كلها.
      if (i === 0 && isMissingRpcFunction(res.error as { code?: string; message?: string })) {
        return importStudentsBulkLegacy(teacherId, rows)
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

/** مسار الرجوع (0088 غائبة): صفاً صفاً كما اليوم — نفس النتائج. */
async function importStudentsBulkLegacy(
  teacherId: string,
  rows: BulkImportRow[],
): Promise<BulkImportRowResult[]> {
  const out: BulkImportRowResult[] = []
  for (const r of rows) {
    try {
      const created = await createStudentWithEnrollments(teacherId, r.student, r.enrollments, r.publicCode)
      out.push({
        row_number: r.rowNumber,
        ok: true,
        student_id: created.id,
        public_code: created.public_code,
        error: null,
      })
    } catch (err) {
      out.push({
        row_number: r.rowNumber,
        ok: false,
        student_id: null,
        public_code: null,
        error: err instanceof Error ? err.message : t('students.impApiAddFailed'),
      })
    }
  }
  return out
}

/**
 * إنشاء طالب بكود عام صريح (الاستيراد ذهاباً وإياباً): نفس تحقق
 * createStudent، والتريجر يحترم الكود الممرَّر ولا يولّد غيره إلا عند
 * الفراغ — حتى يتوافق التصدير ثم الاستيراد بلا فقدان أكواد.
 */export async function createStudentWithPublicCode(
  teacherId: string,
  input: StudentInput,
  code: string,
): Promise<StudentRow> {
  const normalized = normalizeStudentInput(input)
  // (طلب المالك 2026-12-11) اسم من أرقام/رموز بس مرفوض على كل مسار
  // إنشاء — مش في النموذج بس.
  const nameIssue = validateStudentName(normalized.name)
  if (nameIssue) throw new Error(nameIssue)
  const phoneError = validateStudentPhones(normalized)
  if (phoneError) throw new Error(phoneError)
  await assertStudentsLimit(teacherId)
  const { data, error } = await db()
    .from('students')
    .insert({ teacher_id: teacherId, public_code: code, ...normalized })
    .select(STUDENT_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return data
}

/**
 * (QA-3 #1) تغيير رقم ولي الأمر لازم يلغي روابط بوابة ولي الأمر الحية.
 * الرابط توكن حيازة: لو الرقم اتغيّر لولي أمر تاني، صاحب الرابط القديم
 * لسه بيفتح بوابة الطالب (بيانات + إجراءات مالية). التريجر 0161 بيلغي
 * جلسات الدخول ويزامن الهوية، لكنه مش بيمسّ guardian_access_tokens —
 * فالإلغاء بيتم هنا في نفس مسار الحفظ، وفي 0165 على السيرفر كمان.
 */
export function normalizePhoneDigits(v: string | null | undefined): string {
  return (v ?? '').replace(/\D/g, '')
}

/** هل تغيّر رقم ولي الأمر فعلًا؟ (تطبيع الأرقام قبل المقارنة) */
export function guardianPhoneChanged(
  before: string | null | undefined,
  after: string | null | undefined,
): boolean {
  const a = normalizePhoneDigits(before)
  const b = normalizePhoneDigits(after)
  return a !== '' && b !== '' && a !== b
}

/** إلغاء كل روابط بوابة ولي الأمر الحية لطالب واحد (revoked_at، لا حذف) */
export async function revokeLiveGuardianLinks(
  teacherId: string,
  studentId: string,
): Promise<number> {
  const { data, error } = await db()
    .from('guardian_access_tokens')
    .update({ revoked_at: new Date().toISOString() })
    .eq('teacher_id', teacherId)
    .eq('student_id', studentId)
    .is('revoked_at', null)
    .select('id')
  if (error) throw error
  return data?.length ?? 0
}

/**
 * تحديث طالب مع حماية تفاؤلية ضد الكتابة المتزامنة (MR-D15 — دفعات
 * زين 5): الحفظ يشترط أن `updated_at` ما زال كما حُمّل به النموذج
 * (التريجر students_updated_trg يرفعه عند كل تحديث)؛ فإن تغيّر الصف
 * في تبويب آخر قبل الحفظ عاد صفر صفوف (PGRST116) فيُرفض الحفظ
 * برسالة تعارض عربية بدل الكتابة الصامتة فوق التعديل الآخر.
 */
export async function updateStudent(
  teacherId: string,
  studentId: string,
  input: StudentInput,
  expectedUpdatedAt: string,
): Promise<StudentRow> {
  const normalized = normalizeStudentInput(input)
  // (طلب المالك 2026-12-11) اسم من أرقام/رموز بس مرفوض على كل مسار
  // إنشاء — مش في النموذج بس.
  const nameIssue = validateStudentName(normalized.name)
  if (nameIssue) throw new Error(nameIssue)
  const phoneError = validateStudentPhones(normalized)
  if (phoneError) throw new Error(phoneError)
  // (QA-3 #1) الرقم القديم قبل التحديث — المقارنة بعد النجاح تحدد لو
  // لازم نلغي روابط البوابة الحية.
  const beforeQ = await db()
    .from('students')
    .select('guardian_phone')
    .eq('teacher_id', teacherId)
    .eq('id', studentId)
    .maybeSingle()
  const phoneBefore = (beforeQ.data as { guardian_phone: string | null } | null)?.guardian_phone ?? null
  const { data, error } = await db()
    .from('students')
    .update(normalized)
    .eq('teacher_id', teacherId)
    .eq('id', studentId)
    .eq('updated_at', expectedUpdatedAt)
    .select(STUDENT_COLS)
    .single()
  if (error) {
    if (error.code === 'PGRST116') throw new Error(t('students.formConflictError'))
    throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
  // (QA-3 #1) رقم ولي الأمر اتغيّر ⇒ الروابط القديمة تتلغي فورًا. فشل
  // الإلغاء ما بيرجّعش الحفظ (الحفظ تم) لكنه بيظهر في الكونسول للتحقيق.
  if (guardianPhoneChanged(phoneBefore, normalized.guardian_phone)) {
    try {
      await revokeLiveGuardianLinks(teacherId, studentId)
    } catch (err) {
      console.warn('[students] guardian link revoke failed after phone change', err)
    }
  }
  return data
}

export async function setStudentPaused(
  teacherId: string,
  studentId: string,
  paused: boolean,
): Promise<void> {
  // الاستئناف يعيد التسجيل — فلازم كرسي شاغر في كل مجموعة (MR-D32)
  if (!paused) await assertRestoreCapacity(teacherId, studentId)
  // اسم الطالب قبل التغيير (لقطة السجل) — فشله لا يمنع العملية نفسها
  const before = await fetchStudent(teacherId, studentId).catch(() => null)
  const { error } = await db()
    .from('students')
    .update({ paused })
    .eq('teacher_id', teacherId)
    .eq('id', studentId)
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  // سجل النشاط: الإيقاف هو «أرشفة» الطالب في هذا النظام (انظر قسم الحذف/
  // الأرشفة الآمنة أسفل) وإلغاؤه إلغاء أرشفة.
  void logActivity(teacherId, {
    event_type: paused ? 'student_archived' : 'student_unarchived',
    entity_type: 'student',
    entity_id: studentId,
    entity_label: before?.name ?? null,
    details: before?.public_code ? { student_code: before.public_code } : {},
  })
}

/** هل امتلأت سعة مجموعة؟ (نقي — 3A-925): capacity null = بلا حد فلا امتلاء أبداً */
export function isGroupFull(capacity: number | null, enrolledCount: number): boolean {
  return capacity != null && enrolledCount >= capacity
}

/**
 * عدد الطلاب النشطين في مجموعة — الموقوف (المؤرشف) لا يشغل كرسياً
 * (MR-D32): العدّ يضمّ تسجيلات الطلاب غير الموقوفين فقط. مساعد مشترك
 * لحارس السعة وحارس الاستئناف وعدّادات المجموعات.
 */
export async function fetchActiveEnrollmentCount(teacherId: string, groupId: string): Promise<number> {
  const { count, error } = await db()
    .from('enrollments')
    .select('id, students!inner(paused)', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq('group_id', groupId)
    .eq('students.paused', false)
  if (error) throw error
  return count ?? 0
}

/** أول مجموعة ممتلئة في قائمة الاستئناف (نقي — MR-D32) */
export function findFullGroupForRestore(
  groups: { id: string; name: string; capacity: number | null }[],
  activeCounts: Map<string, number>,
): { id: string; name: string; capacity: number } | null {
  for (const g of groups) {
    if (g.capacity != null && (activeCounts.get(g.id) ?? 0) >= g.capacity) {
      return { id: g.id, name: g.name, capacity: g.capacity }
    }
  }
  return null
}

/**
 * حارس الاستئناف (MR-D32): الأرشفة تحرّر كرسي الطالب فوراً — فالاستئناف
 * يعيد التسجيل فقط إن كان في كل مجموعاته كرسي شاغر؛ مجموعة ممتلئة
 * ترفض برسالة عربية تسمّيها. الطالب نفسه موقوف فيُستثنى من العدّ
 * تلقائياً (العدّ يشمل النشطين فقط) — فلا حاجة لاستثنائه يدوياً.
 */
async function assertRestoreCapacity(teacherId: string, studentId: string): Promise<void> {
  const enrollments = await fetchStudentEnrollments(teacherId, studentId)
  const groupIds = [...new Set(enrollments.map((e) => e.group_id))]
  if (groupIds.length === 0) return
  const { data: groups, error: gErr } = await db()
    .from('groups')
    .select('id, name, capacity')
    .eq('teacher_id', teacherId)
    .in('id', groupIds)
  if (gErr) throw gErr
  const { data: active, error: aErr } = await db()
    .from('enrollments')
    .select('group_id, students!inner(paused)')
    .eq('teacher_id', teacherId)
    .in('group_id', groupIds)
    .eq('students.paused', false)
  if (aErr) throw aErr
  const counts = new Map<string, number>()
  for (const row of active ?? []) {
    counts.set(row.group_id, (counts.get(row.group_id) ?? 0) + 1)
  }
  const full = findFullGroupForRestore(
    (groups ?? []).map((g) => ({ id: g.id, name: g.name, capacity: g.capacity })),
    counts,
  )
  if (full) {
    throw new Error(t('students.detailUnarchiveGroupFull', { group: full.name, capacity: full.capacity }))
  }
}

/**
 * حارس سعة المجموعة (3A-925 بند ١): أي تسجيل جديد في مجموعة وصلت سعتها
 * يُرفض برسالة عربية واضحة — قرار المالك: المنع لا قائمة الانتظار.
 * تحديث تسجيل قائم (سعر خاص/حصص مسبقة) لا يعيقه الحارس أبداً.
 * يسري على كل مسارات upsertEnrollment: نموذج التسجيل، نموذج الطالب،
 * قبول طلب الانتظار/الحجز، والاستيراد (يفشل الصف وحده برسالة واضحة).
 * (MR-D32): العدّ نشطون فقط — طالب مؤرشف لا يشغل كرسياً.
 */
async function assertGroupCapacity(teacherId: string, input: EnrollmentInput): Promise<void> {
  const { data: existing, error: exErr } = await db()
    .from('enrollments')
    .select('id')
    .eq('teacher_id', teacherId)
    .eq('student_id', input.student_id)
    .eq('group_id', input.group_id)
    .maybeSingle()
  if (exErr) throw exErr
  if (existing) return
  const { data: group, error: gErr } = await db()
    .from('groups')
    .select('capacity')
    .eq('teacher_id', teacherId)
    .eq('id', input.group_id)
    .maybeSingle()
  if (gErr) throw gErr
  if (!group || group.capacity == null) return
  const activeCount = await fetchActiveEnrollmentCount(teacherId, input.group_id)
  if (isGroupFull(group.capacity, activeCount)) {
    throw new Error(t('students.enrollGroupFull', { capacity: group.capacity }))
  }
}

/**
 * حارس الأرشفة (عيب سند الحي 2026-11-28 — الاستيراد بيتخطى حماية الأرشفة):
 * أي تسجيل جديد في مجموعة مؤرشفة يُرفض برسالة عربية واضحة — قرار 0007:
 * المجموعة المؤرشفة «لا تظهر كخيار تسجيل جديد».
 * تحديث تسجيل قائم (سعر خاص/حصص مسبقة) لا يعيقه الحارس أبداً.
 * يسري على كل مسارات upsertEnrollment: نموذج التسجيل، نموذج الطالب،
 * قبول طلب الانتظار/الحجز، والاستيراد (يفشل الصف وحده برسالة واضحة).
 */
async function assertGroupNotArchived(teacherId: string, input: EnrollmentInput): Promise<void> {
  const { data: existing, error: exErr } = await db()
    .from('enrollments')
    .select('id')
    .eq('teacher_id', teacherId)
    .eq('student_id', input.student_id)
    .eq('group_id', input.group_id)
    .maybeSingle()
  if (exErr) throw exErr
  if (existing) return
  const { data: group, error: gErr } = await db()
    .from('groups')
    .select('archived_at, name')
    .eq('teacher_id', teacherId)
    .eq('id', input.group_id)
    .maybeSingle()
  if (gErr) throw gErr
  if (group?.archived_at != null) {
    throw new Error(t('students.enrollGroupArchived', { name: group.name }))
  }
}

/** تسجيل طالب في مجموعة (أو تحديث سعره الخاص) — unique (student_id, group_id) */
export async function upsertEnrollment(
  teacherId: string,
  input: EnrollmentInput,
): Promise<EnrollmentRow> {
  await assertGroupNotArchived(teacherId, input)
  await assertGroupCapacity(teacherId, input)
  const { data, error } = await db()
    .from('enrollments')
    .upsert(
      { teacher_id: teacherId, ...input },
      { onConflict: 'student_id,group_id' },
    )
    .select(ENROLLMENT_COLS)
    .single()
  if (error) throw mapEnrollmentError(error)

/**
 * ترجمة أخطاء التسجيل المباشر في جدول enrollments (0147): التريجر بيرفع
 * نفس إشارة الدوال 'group_full:<السعة>' — لازم تتحوّل لنفس الرسالة
 * العربية اللي بيشوفها المدرس من باقي المسارات، مش خطأ قاعدة بيانات خام.
 */
function mapEnrollmentError(error: unknown): Error {
  const message =
    typeof (error as { message?: unknown } | null)?.message === 'string'
      ? (error as { message: string }).message
      : ''
  const full = message.match(/group_full:(\d+)/)
  if (full) return new Error(t('students.enrollGroupFull', { capacity: Number(full[1]) }))
  const archived = message.match(/group_archived:(.+)/)
  if (archived) return new Error(t('students.enrollGroupArchived', { name: archived[1].trim() }))
  return friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
}

  return data
}

export async function deleteEnrollment(teacherId: string, enrollmentId: string): Promise<void> {
  const { error } = await db()
    .from('enrollments')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', enrollmentId)
  if (error) throw friendlyDbError(error, t('common.deleteError'))
}


// ---------------------------------------------------------------------------
// حذف / أرشفة آمنة (Phase 2 — خطوة 10)
//
// قواعد الطالب:
// - الأرشفة = حالة «موقوف» القائمة أصلاً (students.paused): المرجع يعرّفها
//   «موقوف/مؤرشف»، وهي تُخفي الطالب من كل القوائم التشغيلية (فوترة/حضور/
//   تسجيل) وتُبقي كل سجلاته المالية والتاريخية سليمة، وتظهر فقط في فلتر
//   «موقوف / أرشيف». لا حالة أرشفة ثانية — حتى لا تتداخل حالتان.
// - الحذف النهائي ممنوع إطلاقاً عند وجود أي أثر مالي (فواتير أو دفعات)،
//   والقاعدة نفسها تحرسه: invoices.student_id بقيد on delete restrict
//   و payments.invoice_id بقيد restrict — أي محاولة حذف رغم الفحص تُرفض
//   بقيد 23503 وتُترجم لرسالة عربية واضحة (لا خطأ خام).
// - بلا أثر مالي: الحذف النهائي يحذف معه تلقائياً (on delete cascade في
//   0001) التسجيلات والحضور والدرجات وملاحظات الطالب وروابط أولياء الأمور
//   ورموز بوابتهم وإثباتات الدفع المرتبطة به.
// ---------------------------------------------------------------------------

export interface StudentFootprint {
  invoiceCount: number
  paymentCount: number
  enrollmentCount: number
  attendanceCount: number
  scoreCount: number
  /** الحذف النهائي مسموح فقط بلا أي فاتورة أو دفعة */
  canDelete: boolean
}

/** الجداول القابلة للعدّ في بصمة الطالب — كلها تحمل teacher_id وstudent_id */
type StudentCountTable = 'invoices' | 'enrollments' | 'attendance' | 'scores'

async function countRows(
  table: StudentCountTable,
  teacherId: string,
  column: 'student_id',
  value: string,
): Promise<number> {
  const { count, error } = await db()
    .from(table)
    // '*' لأن جداول مثل attendance/scores مفاتيحها مركّبة بلا عمود id
    .select('*', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq(column, value)
  if (error) throw error
  return count ?? 0
}

/** بصمة الطالب: ما يرتبط به فعلياً — أساس قرار «حذف نهائي أم أرشفة فقط» */
export async function fetchStudentFootprint(
  teacherId: string,
  studentId: string,
): Promise<StudentFootprint> {
  // الدفعات لا تحمل student_id مباشرة: تُعدّ عبر فواتير الطالب (join داخلي)
  const paymentsQ = db()
    .from('payments')
    .select('id, invoices!inner(student_id)', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq('invoices.student_id', studentId)
  const [invoiceCount, paymentsRes, enrollmentCount, attendanceCount, scoreCount] =
    await Promise.all([
      countRows('invoices', teacherId, 'student_id', studentId),
      paymentsQ,
      countRows('enrollments', teacherId, 'student_id', studentId),
      countRows('attendance', teacherId, 'student_id', studentId),
      countRows('scores', teacherId, 'student_id', studentId),
    ])
  if (paymentsRes.error) throw paymentsRes.error
  const paymentCount = paymentsRes.count ?? 0
  return {
    invoiceCount,
    paymentCount,
    enrollmentCount,
    attendanceCount,
    scoreCount,
    canDelete: invoiceCount === 0 && paymentCount === 0,
  }
}

/**
 * حذف نهائي لطالب بلا أثر مالي. الروابط غير المالية تُحذف cascade من
 * القاعدة؛ ووجود فاتورة يمنع الحذف بقيد restrict فيظهر سبب واضح.
 * لا تُحذف أي فاتورة أو دفعة من هذا المسار إطلاقاً.
 */
export async function deleteStudent(teacherId: string, studentId: string): Promise<void> {
  // لقطة الاسم/الكود قبل الحذف — بعد الحذف لا يبقى من الطالب إلا سجل النشاط
  const before = await fetchStudent(teacherId, studentId).catch(() => null)
  const { error } = await db()
    .from('students')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', studentId)
  if (error) throw friendlyDbError(error, t('students.apiDeleteStudentError'))
  void logActivity(teacherId, {
    event_type: 'student_deleted',
    entity_type: 'student',
    entity_id: studentId,
    entity_label: before?.name ?? null,
    details: before?.public_code ? { student_code: before.public_code } : {},
  })
}
