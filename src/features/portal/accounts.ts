import { db } from '../../lib/supabase'
import { t } from '../../i18n'
import { toLatinDigits } from '../../lib/phone'
import { waLink } from '../../lib/format'
import {
  GUARDIAN_SECTION_KEYS,
  STUDENT_SECTION_KEYS,
  clampTtlDays,
  type GuardianSectionKey,
  type StudentSectionKey,
} from './tokenLifecycle'
import type { TeacherSettingsRow } from '../../types/database'

// ===========================================================================
// حسابات دخول البوابات الحقيقية (3A-385 — هجرات 0040/0041/0042؛ إكمال
// المهمة 20 — هجرة 0056: دخول الطالب برقم موبايله المسجل بديلاً عن
// الكود، والـ claim يستهلك الرابط ويفتح جلسة فوراً؛ 3A-957 — هجرة
// 0099: تعدد المطابقات عبر السناتر صار قائمة اختيار سنتر يكملها
// portal_login_choose بنفس الاعتماد بدل خطأ التوجيه).
//
// نموذج الأمان كما صُمم خادمياً ولا يضعفه العميل:
// • كلمة السر لا تُهشّ إلا في القاعدة (bcrypt داخل RPC) — العميل
//   يرسلها نصاً عبر اتصال Supabase المشفّر إلى الـ RPC فقط، ولا
//   يحفظها في أي تخزين أو كاش.
// • توكن الجلسة الخام (90 يوماً) يُحفظ في localStorage لهذا المتصفح
//   فقط — القاعدة فيها SHA-256 hash فقط، وإبطاله من المدرس أو خروج
//   صاحبه يقتله خادمياً فوراً. التوكن الخام للرابط لا يُحفظ هنا
//   إطلاقاً (يبقى في الرابط وحالة الصفحة كما كان دائماً).
// • اسم الدخول يُشتق خادمياً (هاتف ولي الأمر المطبّع / كود الطالب
//   العام) — دوال التطبيع هنا للعرض والتحقق المبكر فقط، والخادم هو
//   الحَكَم عند أي اختلاف.
// ===========================================================================

export type PortalAccountRole = 'guardian' | 'student'

interface PortalSessionStudent {
  id: string
  name: string
  code: string
}

export interface PortalLoginResult {
  session_token: string
  role: PortalAccountRole
  username: string
  teacher_id: string
  student_id: string | null
  students: PortalSessionStudent[]
}

export type PortalSessionInfo = Omit<PortalLoginResult, 'session_token'>

/**
 * نتيجة الـ claim (0056): حمولة دخول كاملة (جلسة مفتوحة فوراً) + معرّف
 * الحساب — الرابط المستعمل أُبطل خادمياً، فالصفحة تكمل بالجلسة.
 */
export interface PortalClaimResult extends PortalLoginResult {
  account_id: string
}

/**
 * نتيجة الـ claim قد تأتي بشكلين: 0056 الكاملة (جلسة مفتوحة فوراً +
 * account_id) أو 0044 القديمة ({username} فقط — 0056 غير مطبّقة بعد
 * على قاعدة الديمو/الإنتاج). التمييز هنا حتى لا يحفظ العميل توكن
 * جلسة ناقصاً (undefined) ولا يحذف توكن الرابط من الـ URL قبل أن
 * يُستهلك الرابط خادمياً فعلاً — في الشكل القديم الرابط يبقى صالحاً.
 */
export type ClaimOutcome =
  | { kind: 'session'; username: string; sessionToken: string; accountId: string }
  | { kind: 'legacy'; username: string }

export function resolveClaimOutcome(res: unknown): ClaimOutcome {
  const r = res as Partial<PortalClaimResult> | null
  const username = typeof r?.username === 'string' ? r.username : ''
  if (r && typeof r.session_token === 'string' && r.session_token.length > 0) {
    return {
      kind: 'session',
      username,
      sessionToken: r.session_token,
      accountId: typeof r.account_id === 'string' ? r.account_id : '',
    }
  }
  return { kind: 'legacy', username }
}

// ---------------------------------------------------------------------------
// دوال نقية — تطبيع اسم الدخول وتحقق كلمة السر (مرآة لقواعد الخادم)
// ---------------------------------------------------------------------------

/**
 * تطبيع هاتف لصيغة اسم الدخول المحلية — مرآة لـ portal_norm_phone
 * في 0041 (أرقام فقط، والبادئة الدولية المصرية ترجع للصيغة المحلية
 * التي تبدأ بـ 0) مع إضافتين مقصودتين في العميل (دفعة 11) حتى تطابق
 * قيمة الدخول ما يُخزَّن بصيغة 01xxxxxxxxx الموحدة: (140) الأرقام
 * العربية المشرقية/الممتدة تُحوَّل للاتينية أولاً، و(177) الرقم
 * الوطني وحده بلا صفر أول (10 أرقام تبدأ بـ 1) يُستعاد صفره. الخادم
 * (0041) لم يُحدَّث بعد بهاتين — فدخول مباشر عبر API برقم عربي أو
 * بلا صفر يبقى بلا مطابقة حتى تُحدَّث الدالة (بند متابعة موثّق في PR).
 */
export function normalizePhoneDigits(phone: string): string {
  let d = toLatinDigits(phone).replace(/\D/g, '')
  if (d.startsWith('0020')) d = `0${d.slice(4)}`
  else if (d.startsWith('20') && d.length === 12) d = `0${d.slice(2)}`
  else if (d.length === 10 && d.startsWith('1')) d = `0${d}`
  return d
}

/** تطبيع كود طالب لاسم دخول: قصّ + أحرف كبيرة (أكواد public_code لاتينية) */
export function normalizeStudentCode(code: string): string {
  return code.trim().toUpperCase()
}

/** مشكلة كلمة سر البوابة أو null — نفس حدود الخادم في 0041 (6..72 حرفاً) */
export function portalPasswordProblem(password: string): 'too-short' | 'too-long' | null {
  if (password.length < 6) return 'too-short'
  if (password.length > 72) return 'too-long'
  return null
}

// ---------------------------------------------------------------------------
// جهة البوابة العامة — الدخول والجلسات (anon + RPC فقط)
// ---------------------------------------------------------------------------

/**
 * اختيار سنتر واحد في حمولة 0099: بيانات عرض فقط (اسم المدرس كما
 * يظهر في صفحته العامة + اسم الطالب عند هذا السنتر لحساب الطالب) —
 * لا تحمل أي سر، ولا تظهر إلا بعد تحقق كلمة السر خادمياً من الحساب.
 */
export interface PortalLoginChoice {
  account_id: string
  teacher_id: string
  teacher_name: string
  role: PortalAccountRole
  student_name: string | null
}

/**
 * مآلات الدخول الثلاثة (0099): جلسة فورية (مطابقة واحدة — سلوك
 * 0041/0056 كما هو)، أو قائمة سناتر للاختيار (أكثر من مطابقة بنفس
 * الاعتماد)، أو خطأ عام برسالة الخادم. التمييز هنا — كدالة نقية —
 * حتى لا يبني العميل جلسة من حمولة ناقصة ولا يبتلع قائمة الاختيار
 * كأنها خطأ.
 */
export type LoginOutcome =
  | { kind: 'session'; result: PortalLoginResult }
  | { kind: 'choices'; choices: PortalLoginChoice[] }
  | { kind: 'error'; message: string }

function isPortalLoginChoice(v: unknown): v is PortalLoginChoice {
  const c = v as Partial<PortalLoginChoice> | null
  return Boolean(
    c &&
      typeof c === 'object' &&
      typeof c.account_id === 'string' &&
      c.account_id &&
      typeof c.teacher_id === 'string' &&
      c.teacher_id &&
      typeof c.teacher_name === 'string' &&
      (c.role === 'student' || c.role === 'guardian') &&
      (c.student_name === null || typeof c.student_name === 'string'),
  )
}

export function resolveLoginOutcome(res: unknown): LoginOutcome {
  const r = res as
    | (Partial<PortalLoginResult> & { error?: string; needs_choice?: boolean; choices?: unknown })
    | null
  if (r && typeof r === 'object' && typeof r.error === 'string') {
    return { kind: 'error', message: r.error }
  }
  if (r && typeof r === 'object' && r.needs_choice === true) {
    const choices = Array.isArray(r.choices) ? r.choices.filter(isPortalLoginChoice) : []
    // الخادم لا يرسل الاختيار إلا عند تعدد المطابقات؛ قائمة أقصر من
    // اثنين أو فاسدة الشكل = حمولة غير متوقعة — نرجع لخطأ التوجيه
    // المصمم القديم بدل عرض مُنتقي ناقص.
    if (choices.length < 2) return { kind: 'error', message: 'multiple accounts match' }
    return { kind: 'choices', choices }
  }
  if (r && typeof r.session_token === 'string' && r.session_token) {
    return { kind: 'session', result: r as PortalLoginResult }
  }
  return { kind: 'error', message: 'unexpected response' }
}

/**
 * بدء الدخول باسم مستخدم وكلمة سر: جلسة فورية عند مطابقة واحدة، أو
 * قائمة سناتر للاختيار عند تعدد المطابقات (0099). فشل الاعتماد يعود
 * داخل النطاق {error} لا كاستثناء (0043 — حتى يصمد تحديث عدّاد
 * المحاولات)؛ يُصنَّف هنا كمآل خطأ برسالة الخادم العامة حتى تتعامل
 * الواجهة مع كل الفشل بشكل واحد.
 */
export async function portalLoginStart(
  username: string,
  password: string,
): Promise<LoginOutcome> {
  const { data, error } = await db().rpc('portal_login', {
    p_username: username,
    p_password: password,
  })
  if (error) throw error
  return resolveLoginOutcome(data)
}

/**
 * إكمال الدخول بعد اختيار السنتر: الخادم يعيد التحقق من نفس الاعتماد
 * ويشترط أن يكون الحساب المختار ضمن المطابقات المتحقق منها (0099)،
 * ثم يفتح جلسته بنفس عقد نجاح الدخول العادي. أي مآل غير الجلسة =
 * استثناء برسالة الخادم العامة.
 */
export async function portalLoginChoose(
  username: string,
  password: string,
  accountId: string,
): Promise<PortalLoginResult> {
  const { data, error } = await db().rpc('portal_login_choose', {
    p_username: username,
    p_password: password,
    p_account_id: accountId,
  })
  if (error) throw error
  const outcome = resolveLoginOutcome(data)
  if (outcome.kind === 'session') return outcome.result
  if (outcome.kind === 'choices') throw new Error('multiple accounts match')
  throw new Error(outcome.message)
}

/** طلاب جلسة قائمة — لإعادة فتح البوابة على جهاز سجّل دخوله من قبل */
export async function portalSessionStudents(sessionToken: string): Promise<PortalSessionInfo> {
  const { data, error } = await db().rpc('portal_session_students', {
    p_session_token: sessionToken,
  })
  if (error) throw error
  return data as unknown as PortalSessionInfo
}

/**
 * خروج: إبطال الجلسة خادمياً. أفضل جهد مقصود — فشل الشبكة لا يمنع
 * مسح التوكن محلياً (ينتهي وحده بعد 90 يوماً كحد أقصى).
 */
export async function portalLogout(sessionToken: string): Promise<void> {
  try {
    await db().rpc('portal_logout', { p_session_token: sessionToken })
  } catch {
    // مقصود: الخروج المحلي يتم على أي حال — انظر التعليق أعلاه
  }
}

/**
 * إنشاء كلمة سر لولي الأمر من داخل بوابته عند الوصول برابط صالح.
 * منذ 0056: الـ claim يستهلك الرابط (يُبطَل خادمياً) ويعيد جلسة حساب
 * مفتوحة — على المستدعي حفظ توكن الجلسة وتبديل الاعتماد فوراً، فالرابط
 * لن يعمل بعدها.
 */
export async function portalClaimGuardian(
  rawToken: string,
  studentId: string,
  password: string,
): Promise<PortalClaimResult> {
  const { data, error } = await db().rpc('portal_account_claim_guardian', {
    p_token: rawToken,
    p_student_id: studentId,
    p_password: password,
  })
  if (error) throw error
  return data as unknown as PortalClaimResult
}

/** إنشاء كلمة سر للطالب من داخل بوابته عند الوصول برابط صالح — نفس عقد 0056 */
export async function portalClaimStudent(
  rawToken: string,
  password: string,
): Promise<PortalClaimResult> {
  const { data, error } = await db().rpc('portal_account_claim_student', {
    p_token: rawToken,
    p_password: password,
  })
  if (error) throw error
  return data as unknown as PortalClaimResult
}

/** تغيير كلمة السر بجلسة قائمة (يتحقق من القديمة ويبطل باقي الجلسات) */
export async function portalChangePassword(
  sessionToken: string,
  oldPassword: string,
  newPassword: string,
): Promise<void> {
  const { error } = await db().rpc('portal_account_change_password', {
    p_session_token: sessionToken,
    p_old_password: oldPassword,
    p_new_password: newPassword,
  })
  if (error) throw error
}

// ---------------------------------------------------------------------------
// تخزين توكن الجلسة على هذا المتصفح (localStorage) — منفصل لكل بوابة
// ---------------------------------------------------------------------------

const SESSION_KEYS: Record<PortalAccountRole, string> = {
  guardian: 'portal.session.guardian',
  student: 'portal.session.student',
}

export function loadPortalSessionToken(role: PortalAccountRole): string | null {
  try {
    return window.localStorage.getItem(SESSION_KEYS[role])
  } catch {
    // وضع تصفح خاص/متصفح يمنع التخزين: البوابة تعمل بالرابط فقط
    return null
  }
}

export function savePortalSessionToken(role: PortalAccountRole, token: string): void {
  try {
    window.localStorage.setItem(SESSION_KEYS[role], token)
  } catch {
    // مقصود: فشل الحفظ يعني إعادة الدخول في الزيارة القادمة فقط
  }
}

export function clearPortalSessionToken(role: PortalAccountRole): void {
  try {
    window.localStorage.removeItem(SESSION_KEYS[role])
  } catch {
    // مقصود: لا شيء يُمسح إن منع المتصفح الوصول للتخزين أصلاً
  }
}

// ---------------------------------------------------------------------------
// جهة المدرس — إدارة الحسابات (جلسة مصادقة؛ RLS مالك فقط على الجدول،
// وكلمة السر لا تُقرأ أبداً: قائمة الأعمدة بلا password_hash عمداً)
// ---------------------------------------------------------------------------

export interface PortalAccountRow {
  id: string
  teacher_id: string
  student_id: string | null
  guardian_id: string | null
  role: PortalAccountRole
  username: string
  is_active: boolean
  last_login_at: string | null
  created_at: string
}

const ACCOUNT_COLS =
  'id, teacher_id, student_id, guardian_id, role, username, is_active, last_login_at, created_at'

/** كل حسابات بوابات المدرس (بلا أي عمود سرّي — انظر الترويسة) */
export async function fetchPortalAccounts(teacherId: string): Promise<PortalAccountRow[]> {
  const { data, error } = await db()
    .from('portal_accounts')
    .select(ACCOUNT_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: false })
  if (error) throw error
  return (data ?? []) as unknown as PortalAccountRow[]
}

/** ولي أمر الطالب المرتبط (أول ارتباط) — لعرض/إدارة حسابه من شيت الطالب */
export async function fetchGuardianIdForStudent(
  teacherId: string,
  studentId: string,
): Promise<string | null> {
  const { data, error } = await db()
    .from('guardian_students')
    .select('guardian_id')
    .eq('teacher_id', teacherId)
    .eq('student_id', studentId)
    .limit(1)
    .maybeSingle()
  if (error) throw error
  return data?.guardian_id ?? null
}

/** إنشاء حساب أو إعادة ضبط كلمة سره — اسم الدخول يُشتق خادمياً ويعود في الرد */
export async function upsertPortalAccount(
  teacherId: string,
  role: PortalAccountRole,
  targetId: string,
  password: string,
): Promise<{ account_id: string; username: string; role: PortalAccountRole }> {
  const { data, error } = await db().rpc('portal_account_upsert', {
    p_teacher_id: teacherId,
    p_role: role,
    p_target_id: targetId,
    p_password: password,
  })
  if (error) throw error
  return data as unknown as { account_id: string; username: string; role: PortalAccountRole }
}

/** تفعيل/تعطيل حساب — التعطيل يبطل جلساته خادمياً فوراً */
export async function setPortalAccountActive(accountId: string, active: boolean): Promise<void> {
  const { error } = await db().rpc('portal_account_set_active', {
    p_account_id: accountId,
    p_active: active,
  })
  if (error) throw error
}

/** إبطال كل جلسات حساب (خروج من كل الأجهزة) دون لمس كلمة السر */
export async function revokePortalAccountSessions(accountId: string): Promise<void> {
  const { error } = await db().rpc('portal_account_revoke_sessions', {
    p_account_id: accountId,
  })
  if (error) throw error
}

/**
 * رسالة واتساب ببيانات الدخول بعد تعيينها مباشرة — كلمة السر هنا هي
 * التي كتبها المدرس للتو في النموذج (لا تُقرأ من أي مكان ولا تُحفظ).
 */
export function portalCredentialsWaUrl(
  phone: string | null,
  input: { username: string; password: string; role: PortalAccountRole; portalUrl: string },
): string | null {
  const base = waLink(phone)
  if (!base) return null
  const msg = t(
    input.role === 'guardian' ? 'portal.apiCredentialsWaGuardian' : 'portal.apiCredentialsWaStudent',
    { username: input.username, password: input.password, url: input.portalUrl },
  )
  return `${base}?text=${encodeURIComponent(msg)}`
}

// ---------------------------------------------------------------------------
// إعدادات دخول البوابات عند المدرس (teacher_settings — أعمدة 0037):
// مدة الرابط الافتراضية + أقسام كل بوابة الظاهرة.
// ---------------------------------------------------------------------------

export interface PortalAccessSettings {
  ttlDays: number
  guardian: Record<GuardianSectionKey, boolean>
  student: Record<StudentSectionKey, boolean>
}

type SettingsPortalCols = Pick<
  TeacherSettingsRow,
  | 'portal_link_ttl_days'
  | 'portal_guardian_show_attendance'
  | 'portal_guardian_show_scores'
  | 'portal_guardian_show_notes'
  | 'portal_guardian_show_money'
  | 'portal_guardian_show_groups'
  | 'portal_student_show_schedule'
  | 'portal_student_show_homework'
  | 'portal_student_show_grades'
  | 'portal_student_show_money'
  | 'portal_student_show_content'
>

const ACCESS_COLS =
  'portal_link_ttl_days, portal_guardian_show_attendance, portal_guardian_show_scores, portal_guardian_show_notes, portal_guardian_show_money, portal_guardian_show_groups, portal_student_show_schedule, portal_student_show_homework, portal_student_show_grades, portal_student_show_money, portal_student_show_content'

const GUARDIAN_FLAG_COLS: Record<GuardianSectionKey, keyof SettingsPortalCols> = {
  attendance: 'portal_guardian_show_attendance',
  scores: 'portal_guardian_show_scores',
  notes: 'portal_guardian_show_notes',
  money: 'portal_guardian_show_money',
  groups: 'portal_guardian_show_groups',
}

const STUDENT_FLAG_COLS: Record<StudentSectionKey, keyof SettingsPortalCols> = {
  schedule: 'portal_student_show_schedule',
  homework: 'portal_student_show_homework',
  grades: 'portal_student_show_grades',
  money: 'portal_student_show_money',
  content: 'portal_student_show_content',
}

/** تحويل صف إعدادات (أو غيابه) لشكل الواجهة — الغائب/الشاذ = الافتراضي الآمن (ظاهر/30) */
export function accessSettingsFromRow(row: Partial<SettingsPortalCols> | null): PortalAccessSettings {
  const guardian = {} as Record<GuardianSectionKey, boolean>
  for (const k of GUARDIAN_SECTION_KEYS) guardian[k] = row?.[GUARDIAN_FLAG_COLS[k]] !== false
  const student = {} as Record<StudentSectionKey, boolean>
  for (const k of STUDENT_SECTION_KEYS) student[k] = row?.[STUDENT_FLAG_COLS[k]] !== false
  return { ttlDays: clampTtlDays(row?.portal_link_ttl_days ?? undefined), guardian, student }
}

/** تحويل شكل الواجهة لأعمدة التحديث — المدة تُضبط قبل الحفظ دائماً */
export function accessSettingsToColumns(s: PortalAccessSettings): SettingsPortalCols {
  return {
    portal_link_ttl_days: clampTtlDays(s.ttlDays),
    portal_guardian_show_attendance: s.guardian.attendance,
    portal_guardian_show_scores: s.guardian.scores,
    portal_guardian_show_notes: s.guardian.notes,
    portal_guardian_show_money: s.guardian.money,
    portal_guardian_show_groups: s.guardian.groups,
    portal_student_show_schedule: s.student.schedule,
    portal_student_show_homework: s.student.homework,
    portal_student_show_grades: s.student.grades,
    portal_student_show_money: s.student.money,
    portal_student_show_content: s.student.content,
  }
}

/** قراءة إعدادات دخول البوابات للمدرس الحالي (صف إعداداته الوحيد) */
export async function fetchPortalAccessSettings(teacherId: string): Promise<PortalAccessSettings> {
  const { data, error } = await db()
    .from('teacher_settings')
    .select(ACCESS_COLS)
    .eq('teacher_id', teacherId)
    .maybeSingle()
  if (error) throw error
  return accessSettingsFromRow((data ?? null) as unknown as Partial<SettingsPortalCols> | null)
}

/** حفظ إعدادات دخول البوابات كاملة (نموذج البطاقة يرسل الشكل كله) */
export async function updatePortalAccessSettings(
  teacherId: string,
  settings: PortalAccessSettings,
): Promise<void> {
  const { error } = await db()
    .from('teacher_settings')
    .update(accessSettingsToColumns(settings))
    .eq('teacher_id', teacherId)
  if (error) throw error
}
