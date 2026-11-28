import { t } from '../../i18n'
import { fetchProviderKeyStatus } from '../assistant/apiAssistant'
import { attendanceRatePct } from '../../lib/format'
import { db } from '../../lib/supabase'
import type { InvoiceBalanceRow, SessionRow } from '../../types/database'

// ---------------------------------------------------------------------------
// مساعدات التاريخ — بالتوقيت المحلي للجهاز، وبصيغة 'YYYY-MM-DD' مثل المخطط
// ---------------------------------------------------------------------------

export function toDateStr(d: Date): string {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function todayStr(): string {
  return toDateStr(new Date())
}

/**
 * «الآن» كقيمة واحدة لكل تصيير — تلتقطها الصفحة مرة واحدة أعلى المكوّن
 * وتمرّرها للاشتقاقات (hero/الترحيب/الوقت النسبي) حتى لا تتضارب ساعتان
 * في تصيير واحد. (3A-361: بديل new Date() المباشر في العرض، الذي
 * يخالف react(purity) — والمساعد نفسه يستدعي new Date() داخلياً
 * كما يفعل todayStr() أصلاً.)
 */
export function nowDate(): Date {
  return new Date()
}

export function addDaysStr(dateStr: string, n: number): string {
  const d = new Date(`${dateStr}T00:00:00`)
  d.setDate(d.getDate() + n)
  return toDateStr(d)
}

/** أول يوم في شهر التاريخ المعطى — يطابق invoices.period_month في المخطط */
export function monthStartStr(dateStr: string): string {
  return `${dateStr.slice(0, 7)}-01`
}

export function monthEndStr(dateStr: string): string {
  const [y, m] = dateStr.split('-').map(Number)
  return toDateStr(new Date(y, m, 0))
}

/**
 * تاريخ لحظة (timestamptz) بتوقيت Africa/Cairo بصيغة 'YYYY-MM-DD' — نفس
 * التحويل الذي تستخدمه أرضية الإنشاء 0070 في المخطط
 * ((g.created_at at time zone 'Africa/Cairo')::date)، فتقويم العميل
 * والخادم يتفقان على «يوم إنشاء المجموعة».
 */
export function cairoDateStr(iso: string): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date(iso))
}

/**
 * حصة قبل يوم إنشاء مجموعتها (MR-D25): توليد المخطط قبل 0070 كان يملأ
 * الشهر كله من أوله حتى لمجموعة أُنشئت اليوم — هذه الحصص موجودة في
 * القاعدة لكنها لا تُعرض ولا يُسجَّل عليها حضور؛ أرضية 0070 تمنع
 * توليد جديد مثلها، وهذا الفحص يخفي القديم منها على أي إصدار مخطط.
 * بلا تاريخ إنشاء (مجموعة قديمة قبل العمود) لا يُخفى شيء.
 */
export function isSessionBeforeGroupCreation(
  sessionDate: string,
  groupCreatedAt: string | null | undefined,
): boolean {
  if (!groupCreatedAt) return false
  return sessionDate < cairoDateStr(groupCreatedAt)
}

export function sessionStart(s: { session_date: string; start_time: string }): Date {
  return new Date(`${s.session_date}T${s.start_time.slice(0, 8)}`)
}

export function sessionEnd(s: { session_date: string; start_time: string; duration_minutes: number }): Date {
  return new Date(sessionStart(s).getTime() + s.duration_minutes * 60_000)
}

function fmtDuration(ms: number): string {
  const mins = Math.max(1, Math.round(ms / 60_000))
  if (mins < 60) return t('home.apiMinutes', { mins })
  const h = Math.floor(mins / 60)
  const m = mins % 60
  const hTxt = h === 1 ? t('home.apiHourOne') : h === 2 ? t('home.apiHourTwo') : t('home.apiHours', { h })
  return m ? t('home.apiHoursAndMinutes', { hTxt, m }) : hTxt
}

/** الوقت النسبي لحصة اليوم (المرجع §5.5 ‏relTime): «بعد…» / «بدأت من…» / «خلصت» */
export function relLabel(s: { session_date: string; start_time: string; duration_minutes: number }, now: Date): string {
  const start = sessionStart(s)
  const end = sessionEnd(s)
  if (now < start) return t('home.apiAfter', { duration: fmtDuration(start.getTime() - now.getTime()) })
  if (now <= end) return t('home.apiStartedAgo', { duration: fmtDuration(now.getTime() - start.getTime()) })
  return t('home.apiFinished')
}

// ---------------------------------------------------------------------------
// الاستعلامات
// ---------------------------------------------------------------------------

const SESSION_COLS =
  'id, teacher_id, group_id, session_date, start_time, duration_minutes, kind, status, origin_session_id, note, created_at, updated_at'

export interface SessionWithGroup extends SessionRow {
  group_name: string
  group_room: string | null
}

/** حصص مدى زمني (شامل الطرفين) مرتبة بالتاريخ ثم الميعاد، مع اسم المجموعة وقاعتها.
 * حصص قبل يوم إنشاء مجموعتها تُستبعد (MR-D25 — أرضية 0070): موجودة في
 * القاعدة من توليد قديم لكنها ليست حصصاً حقيقية للمجموعة.
 * والمجموعات المؤرشفة مستبعدة (MR-D17 — دفعات زين 5): حصصها مولَّدة
 * مسبقاً حتى نهاية الفصل، لكنها ميتة تشغيلياً — فلا تظهر في حضور
 * اليوم ولا في الرئيسية ولا في الجدول ولا في تنبيهات الحصص. */
export async function fetchSessionsInRange(
  teacherId: string,
  from: string,
  to: string,
): Promise<SessionWithGroup[]> {
  const { data, error } = await db()
    .from('sessions')
    .select(`${SESSION_COLS}, groups(name, room, created_at)`)
    .eq('teacher_id', teacherId)
    .is('groups.archived_at', null)
    .gte('session_date', from)
    .lte('session_date', to)
    .order('session_date', { ascending: true })
    .order('start_time', { ascending: true })
  if (error) throw error
  return (data ?? [])
    .filter(
      (row) =>
        !isSessionBeforeGroupCreation(
          row.session_date,
          (row.groups as { created_at?: string | null } | null)?.created_at,
        ),
    )
    .map((row) => {
      return {
        ...row,
        group_name: row.groups?.name ?? '—',
        group_room: row.groups?.room ?? null,
      }
    })
}

/** عدد الطلاب النشطين: students حيث paused = false */
export async function fetchActiveStudentsCount(teacherId: string): Promise<number> {
  const { count, error } = await db()
    .from('students')
    .select('id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq('paused', false)
  if (error) throw error
  return count ?? 0
}

export interface MonthlyAttendance {
  /** حصص الشهر التي سُجّلت لها حالة حضور (status غير null) */
  marked: number
  /** منها الحضور الفعلي p/l/m (المرجع §2.4) */
  attended: number
  /** النسبة % — null عند غياب أي حضور مسجل (لا نخترع صفراً) */
  rate: number | null
}

/** نسبة حضور الشهر الحالي من attendance لحصص sessions داخل الشهر */
export async function fetchMonthlyAttendance(
  teacherId: string,
  monthStart: string,
  monthEnd: string,
): Promise<MonthlyAttendance> {
  const { data: sess, error: sessErr } = await db()
    .from('sessions')
    .select('id')
    .eq('teacher_id', teacherId)
    .gte('session_date', monthStart)
    .lte('session_date', monthEnd)
  if (sessErr) throw sessErr
  const ids = ((sess ?? []) as { id: string }[]).map((s) => s.id)
  if (ids.length === 0) return { marked: 0, attended: 0, rate: null }

  const { data, error } = await db()
    .from('attendance')
    .select('status')
    .eq('teacher_id', teacherId)
    .in('session_id', ids)
  if (error) throw error
  let marked = 0
  let attended = 0
  for (const row of (data ?? []) as { status: string | null }[]) {
    if (row.status == null) continue
    marked += 1
    if (row.status === 'p' || row.status === 'l' || row.status === 'm') attended += 1
  }
  // النسبة بالعُشر الموحّد (PAT-4ب) — كانت عدداً صحيحاً هنا وعُشراً في
  // التحليلات لنفس البسط/المقام
  return { marked, attended, rate: attendanceRatePct(attended, marked) }
}

/**
 * عدد سجلات الحضور المُعلَّمة فعلياً (status غير خالٍ) عبر كل الفترات —
 * خطوة «سجّل أول حضور» في بطاقة «ابدأ هنا» تُحسم بأي تعليم تاريخي،
 * لا بحضور الشهر الحالي وحده (M3).
 */
export async function fetchAnyAttendanceCount(teacherId: string): Promise<number> {
  // جدول attendance بلا عمود id (مفتاحه المركب session_id+student_id) —
  // العدّ يكون على session_id؛ اختيار 'id' كان يفشل بـ 42703 فيبقى
  // الاستعلام بلا بيانات وتتعطل بطاقة «ابدأ هنا» كلها بصمت.
  const { count, error } = await db()
    .from('attendance')
    .select('session_id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .not('status', 'is', null)
  if (error) throw error
  return count ?? 0
}

// ---------------------------------------------------------------------------
// قنوات المدرس الاختيارية — خطوة «فعّل قنواتك» في بطاقة «ابدأ هنا»
// (مهمة 11 — بند 1، ج9-2؛ الجرد الكامل في docs/GATES-INVENTORY.md)
// الخطوة لا تعرض إلا القنوات المتاحة للمدرس نفسه الآن — قناتان:
// تهيئة واتساب الذاتية (3A-300) وحفظ مفتاح مزوّد المساعد BYOK (مهمة 6).
// أعلام المنصة (ASSISTANT_ENABLED وغيرها) ليست خطوات مدرس ولا تظهر له.
// ---------------------------------------------------------------------------

export interface TeacherChannels {
  /** واتساب ذاتي قابل للتهيئة من الإعدادات الآن (3A-300) */
  whatsappAvailable: boolean
  /** مفتاح BYOK للمساعد قابل للحفظ من الإعدادات الآن (مهمة 6 — 0049) */
  assistantKeyAvailable: boolean
  /** هل هيّأ المدرس إعداد واتساب فعلاً (صف في teacher_whatsapp_config) */
  whatsappConfigured: boolean
  /** هل حفظ مفتاح مزوّد فعلاً (assistant_provider_key_status.is_set) */
  assistantKeySet: boolean
}

/** الخطوة تظهر فقط عند وجود قناة واحدة متاحة على الأقل للمدرس (شريط قبول §3) */
export function channelsStepVisible(c: TeacherChannels): boolean {
  return c.whatsappAvailable || c.assistantKeyAvailable
}

/** الخطوة تكتمل بتهيئة أي قناة متاحة واحدة على الأقل */
export function channelsStepDone(c: TeacherChannels): boolean {
  return (
    (c.whatsappAvailable && c.whatsappConfigured) ||
    (c.assistantKeyAvailable && c.assistantKeySet)
  )
}

/** حالة قناتي المدرس: وجود صف التهيئة + حالة المفتاح عبر دالة المساعد */
export async function fetchTeacherChannels(teacherId: string): Promise<TeacherChannels> {
  const { count, error } = await db()
    .from('teacher_whatsapp_config')
    .select('teacher_id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
  if (error) throw error
  // حالة المفتاح تمر عبر دالة assistant-chat (الجدول بلا أي وصول عميل
  // بالتصميم — مهمة 6). إن تعذّر الوصول للدالة (درس CORS 2026-11-25:
  // البوابة مغلقة من المتصفح حتى نشر إصلاح Package 2) تبقى حالة
  // المفتاح «غير مُعدّ» هنا بلا كسر للخطوة — تهيئة واتساب وحدها
  // تُكملها، وبطاقة الإعدادات نفسها تعرض الحالة الدقيقة عند فتحها.
  let keySet = false
  try {
    const status = await fetchProviderKeyStatus(teacherId)
    keySet = status.is_set
  } catch {
    keySet = false
  }
  return {
    whatsappAvailable: true,
    assistantKeyAvailable: true,
    whatsappConfigured: (count ?? 0) > 0,
    assistantKeySet: keySet,
  }
}

export interface MonthPayments {
  /** محصّل الشهر = مجموع payments.amount داخل الشهر (يشمل العكسيات السالبة) */
  collectedMonth: number
  /** محصّل اليوم = مجموع دفعات paid_on = اليوم */
  collectedToday: number
}

export async function fetchMonthPayments(
  teacherId: string,
  monthStart: string,
  monthEnd: string,
  today: string,
): Promise<MonthPayments> {
  const { data, error } = await db()
    .from('payments')
    .select('amount, paid_on')
    .eq('teacher_id', teacherId)
    .gte('paid_on', monthStart)
    .lte('paid_on', monthEnd)
  if (error) throw error
  let collectedMonth = 0
  let collectedToday = 0
  for (const row of (data ?? []) as { amount: number | string; paid_on: string }[]) {
    const amt = Number(row.amount) || 0
    collectedMonth += amt
    if (row.paid_on === today) collectedToday += amt
  }
  return { collectedMonth, collectedToday }
}

// ---------------------------------------------------------------------------
// مقارنات الدلتا (W5 — R-13): كل KPI في الرئيسية يقارن بنفس عدد أيام
// الشهر السابق — نافذة الشهر السابق تبدأ من أوله وتنتهي عند نفس رقم
// اليوم (مقصوصة عند نهاية الشهر الأقصر).
// ---------------------------------------------------------------------------

/** نافذة «نفس الأيام» من الشهر السابق لتاريخ معطى */
export function prevMonthSameDaysWindow(today: string): { start: string; end: string } {
  const day = Number(today.slice(8, 10))
  const [y, m] = monthStartStr(today).split('-').map(Number)
  const start = toDateStr(new Date(y, m - 2, 1))
  const prevEndAll = monthEndStr(start)
  const candidate = addDaysStr(start, day - 1)
  return { start, end: candidate <= prevEndAll ? candidate : prevEndAll }
}

export interface KpiDelta {
  /** الفرق المطلق (حالي − سابق) بوحدة المؤشر نفسه */
  abs: number
  /** النسبة % — null عند قاعدة صفرية (يُعرض المطلق فقط، R-13) */
  pct: number | null
  direction: 'up' | 'down' | 'flat'
}

/** دلتا نقية: القيمة الحالية مقابل نافذة المقارنة (R-13).
 * الفرق يُقرَّب لمنزلة عشرية واحدة: كل وحدات المؤشرات أعداد صحيحة أو نسب
 * بمنزلة واحدة (attendanceRatePct)، والطرح الخام كان يُظهر بقايا فاصلة
 * عائمة في الواجهة (87.5 − 84.2 = 3.299999999999997 — إصلاح المراجعة
 * الشاملة 3A-314 بعد رصده حياً في دلتا حضور الرئيسية). */
export function kpiDelta(current: number, previous: number): KpiDelta {
  const rounded = Math.round((current - previous) * 10) / 10
  const abs = rounded === 0 ? 0 : rounded
  return {
    abs,
    pct: previous !== 0 ? Math.round((abs / Math.abs(previous)) * 100) : null,
    direction: abs > 0 ? 'up' : abs < 0 ? 'down' : 'flat',
  }
}

/** مجموع الدفعات داخل مدى تاريخي (paid_on ضمناً) — لنافذة مقارنة الشهر السابق */
export async function fetchCollectedInRange(
  teacherId: string,
  from: string,
  to: string,
): Promise<number> {
  const { data, error } = await db()
    .from('payments')
    .select('amount')
    .eq('teacher_id', teacherId)
    .gte('paid_on', from)
    .lte('paid_on', to)
  if (error) throw error
  return ((data ?? []) as { amount: number | string }[]).reduce(
    (sum, r) => sum + (Number(r.amount) || 0),
    0,
  )
}

/** عدد الطلاب المنشأين داخل مدى تاريخي (created_at) — لدلتا الانضمامات */
export async function fetchNewStudentsCount(
  teacherId: string,
  from: string,
  to: string,
): Promise<number> {
  const { count, error } = await db()
    .from('students')
    .select('id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .gte('created_at', from)
    .lt('created_at', addDaysStr(to, 1))
  if (error) throw error
  return count ?? 0
}

/** كل أرصدة الفواتير من view ‏invoice_balances (محسوبة في قاعدة البيانات) */
export async function fetchInvoiceBalances(teacherId: string): Promise<InvoiceBalanceRow[]> {
  const { data, error } = await db()
    .from('invoice_balances')
    .select('invoice_id, teacher_id, student_id, group_id, period_month, total, paid, balance, is_paid, status, voided_at, void_reason')
    .eq('teacher_id', teacherId)
  if (error) throw error
  // أعمدة الـ view مولّدة nullable؛ تعريفها يضمن القيم فعلياً (COD-1)
  return (data ?? []).map((r) => ({
    invoice_id: r.invoice_id ?? '',
    teacher_id: r.teacher_id ?? '',
    student_id: r.student_id ?? '',
    group_id: r.group_id ?? '',
    period_month: r.period_month ?? '',
    total: Number(r.total) || 0,
    paid: Number(r.paid) || 0,
    balance: Number(r.balance) || 0,
    is_paid: Boolean(r.is_paid),
    status: r.status ?? 'issued',
    voided_at: r.voided_at ?? null,
    void_reason: r.void_reason ?? null,
  }))
}

export interface SessionAttendanceMark {
  session_id: string
  student_id: string
  status: string | null
}

/** صفوف الحضور لحصص محددة — لحساب تقدّم تحضير حصص اليوم */
export async function fetchAttendanceForSessions(
  teacherId: string,
  sessionIds: string[],
): Promise<SessionAttendanceMark[]> {
  if (sessionIds.length === 0) return []
  const { data, error } = await db()
    .from('attendance')
    .select('session_id, student_id, status')
    .eq('teacher_id', teacherId)
    .in('session_id', sessionIds)
  if (error) throw error
  return data ?? []
}

/** عدد الطلاب النشطين المسجلين في كل مجموعة (تسجيل + طالب غير موقوف) */
export async function fetchActiveCountsByGroup(
  teacherId: string,
  groupIds: string[],
): Promise<Map<string, number>> {
  const map = new Map<string, number>()
  if (groupIds.length === 0) return map
  const { data, error } = await db()
    .from('enrollments')
    .select('group_id, students!inner(paused)')
    .eq('teacher_id', teacherId)
    .in('group_id', groupIds)
    .eq('students.paused', false)
  if (error) throw error
  for (const row of data ?? []) {
    map.set(row.group_id, (map.get(row.group_id) ?? 0) + 1)
  }
  return map
}

// ---------------------------------------------------------------------------
// التنبيهات (getAlerts) انتقلت في الخطوة 8 إلى مصدر الاشتقاق الواحد
// features/notifications/api.ts (fetchAlerts): بطاقة تنبيهات الرئيسية
// (useHomeAlerts هنا) وشاشة الإشعارات تقرآن منها بنفس مفتاح الكاش،
// فنصوص الأنواع ووجهاتها وعددها لا يمكن أن تتناقض بين الشاشتين.
// ---------------------------------------------------------------------------
