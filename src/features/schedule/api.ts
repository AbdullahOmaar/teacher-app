import { t } from '../../i18n'
import { db } from '../../lib/supabase'
import { friendlyDbError } from '../../lib/supabaseErrors'
import { DAY_NAMES, formatTime12 } from '../../lib/format'
import type { ExtraSessionInput, GroupRow, HolidayRow, SessionRow } from '../../types/database'
import { groupSlotsOf } from '../groups/slots'
import {
  addDaysStr,
  cairoDateStr,
  fetchSessionsInRange,
  monthEndStr,
  monthStartStr,
  toDateStr,
  todayStr,
  type SessionWithGroup,
} from '../home/api'

export { fetchSessionsInRange, todayStr }
export type { SessionWithGroup }

// ---------------------------------------------------------------------------
// مساعدات التاريخ — كل التواريخ بصيغة 'YYYY-MM-DD' بالتوقيت المحلي مثل المخطط.
// ترتيب الأيام: 0 = الأحد … 6 = السبت (Date.getDay و Postgres dow و groups.days)
// ---------------------------------------------------------------------------

export const MONTH_NAMES = [
  t('format.monthJanuary'), t('format.monthFebruary'), t('format.monthMarch'),
  t('format.monthApril'), t('format.monthMay'), t('format.monthJune'),
  t('format.monthJuly'), t('format.monthAugust'), t('format.monthSeptember'),
  t('format.monthOctober'), t('format.monthNovember'), t('format.monthDecember'),
]

/** '2026-11-01' → 'نوفمبر 2026' — تسمية الفترة الشهرية الموحّدة لكل الوحدات
 * (كانت مكرّرة حرفياً في invoices وnotifications — وحّدتها المراجعة الشاملة 3A-314) */
export function periodLabel(periodMonth: string): string {
  const [y, m] = periodMonth.split('-').map(Number)
  return `${MONTH_NAMES[(m ?? 1) - 1] ?? ''} ${y ?? ''}`.trim()
}

/**
 * يقبل 'YYYY-MM-DD' أو طابعاً زمنياً ISO كاملاً ويرجّع 'YYYY-MM-DD'
 * بتوقيت القاهرة. السبب: parseDate كان يلصق 'T00:00:00' بأي مدخل، فأي
 * طابع زمني كامل ('2026-12-13T10:20:33+00:00') يطلع 'Invalid Date' ثم
 * «undefined NaN undefined NaN» على الشاشة — ده اللي كان بيحصل في تذاكر
 * الدعم وإعلانات المنصة، لأن created_at/last_message_at أعمدة timestamptz
 * بترجع طابعاً زمنياً لا تاريخاً.
 */
export function toDateOnly(value: string): string {
  const s = (value ?? '').trim()
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return s
  const d = new Date(s)
  if (Number.isNaN(d.getTime())) return s
  return cairoDateStr(s)
}

export function parseDate(dateStr: string): Date {
  return new Date(`${toDateOnly(dateStr)}T00:00:00`)
}

/** ساعة بتوقيت القاهرة 'HH:MM' — للطوابع الزمنية اللحظية فقط */
function cairoClockStr(value: string): string {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Cairo',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(new Date(value))
  const hour = parts.find((p) => p.type === 'hour')?.value ?? '00'
  const minute = parts.find((p) => p.type === 'minute')?.value ?? '00'
  return `${hour}:${minute}`
}

/** بداية أسبوع التاريخ (الأحد) */
export function weekStartStr(dateStr: string): string {
  const d = parseDate(dateStr)
  d.setDate(d.getDate() - d.getDay())
  return toDateStr(d)
}

/** أيام أسبوع يبدأ في التاريخ المعطى (7 تواريخ) */
export function weekDates(weekStart: string): string[] {
  return Array.from({ length: 7 }, (_, i) => addDaysStr(weekStart, i))
}

/** أول يوم في شهر آخر مزاحاً بعدد الشهور n عن شهر التاريخ المعطى */
export function addMonthsStr(dateStr: string, n: number): string {
  const [y, m] = dateStr.split('-').map(Number)
  return toDateStr(new Date(y, m - 1 + n, 1))
}

/** بدايات الشهور ('YYYY-MM-01') التي يغطيها المدى [from, to] شاملاً الطرفين */
export function monthsCovering(from: string, to: string): string[] {
  const out: string[] = []
  let cur = monthStartStr(from)
  const last = monthStartStr(to)
  while (cur <= last) {
    out.push(cur)
    cur = addMonthsStr(cur, 1)
  }
  return out
}

/** كل التواريخ من from إلى to شاملاً الطرفين (لنطاقات الإجازات) */
export function datesBetween(from: string, to: string): string[] {
  const out: string[] = []
  let cur = from
  while (cur <= to) {
    out.push(cur)
    cur = addDaysStr(cur, 1)
  }
  return out
}

/** تسمية عربية كاملة: «السبت 15 نوفمبر 2026» */
export function formatDateLabel(dateStr: string): string {
  const d = parseDate(dateStr)
  // نص غير صالح يُعرض كما هو بدل «undefined NaN» (حراسة أخيرة للعرض)
  if (Number.isNaN(d.getTime())) return dateStr
  return `${DAY_NAMES[d.getDay()]} ${d.getDate()} ${MONTH_NAMES[d.getMonth()]} ${d.getFullYear()}`
}

/** تسمية مختصرة: «15 نوفمبر» */
export function formatDayMonth(dateStr: string): string {
  const d = parseDate(dateStr)
  if (Number.isNaN(d.getTime())) return dateStr
  return `${d.getDate()} ${MONTH_NAMES[d.getMonth()]}`
}

/**
 * تاريخ + وقت بتوقيت القاهرة: «الأحد 13 ديسمبر 2026 · 12:20 م» — للطوابع
 * الزمنية اللحظية (رسائل الدعم، الإعلانات). المدخل اليومي 'YYYY-MM-DD'
 * يرجّع التاريخ وحده بلا وقت.
 */
export function formatDateTimeLabel(value: string): string {
  const s = (value ?? '').trim()
  if (s === '') return ''
  const d = new Date(s)
  if (/^\d{4}-\d{2}-\d{2}$/.test(s) || Number.isNaN(d.getTime())) {
    return formatDateLabel(s)
  }
  return `${formatDateLabel(s)} · ${formatTime12(cairoClockStr(s))}`
}

// ---------------------------------------------------------------------------
// توليد الحصص — الدالة الجاهزة في المخطط public.generate_group_sessions
// (0001_init.sql): تولّد حصص شهر كامل لمجموعة من أيامها الأسبوعية
// (groups.days/start_time/duration_minutes)، آمنة التكرار
// (on conflict do nothing مدعوماً بالقيد الفريد الجزئي
// sessions_regular_unique على (group_id, session_date) حيث kind='regular')،
// وحصة يوم الإجازة تُنشأ بحالة cancelled لا تُتخطى.
//
// نافذة التوليد: 3 شهور حول اليوم — الشهر الماضي + الحالي + القادم —
// بما يخدم الرئيسية (اليوم/غداً) والحضور والفوترة الشهرية، وتتوسع تلقائياً
// لأي شهر يتنقّل إليه المستخدم في شاشة الجدول. مفاتيح (مدرس، مجموعة، شهر)
// التي اكتمل توليدها تُحفظ في ذاكرة الجلسة فلا تتكرر استدعاءات RPC،
// وزر «تحديث الحصص» في الشاشة يمسح الذاكرة ويعيد التوليد.
// ---------------------------------------------------------------------------

/** نافذة التوليد الافتراضية حول مرساة (اليوم): الماضي + الحالي + القادم */
export function generationWindowMonths(anchor: string = todayStr()): string[] {
  const cur = monthStartStr(anchor)
  return [addMonthsStr(cur, -1), cur, addMonthsStr(cur, 1)]
}

const ensuredKeys = new Set<string>()

/**
 * شهور تستحق التوليد لمجموعات نشطة (MR-D25): شهر ينتهي قبل إنشاء كل
 * المجموعات لا يولَّد إطلاقاً — لا حصة قبل يوم إنشاء المجموعة بتوقيت
 * القاهرة. مجموعة بلا تاريخ إنشاء (قديمة قبل العمود) تمنع التقييد
 * احتياطاً فلا يُحجب شهر تحتاجه. الحالة المختلطة — مجموعة جديدة بجانب
 * قديمة — يحميها مرشح القراءة في fetchSessionsInRange، وأرضية 0070
 * تمنع التوليد الجديد على الخادم.
 */
export function monthsToGenerate(
  groups: Pick<GroupRow, 'created_at' | 'archived_at'>[],
  monthStarts: string[],
): string[] {
  const active = groups.filter((g) => g.archived_at == null)
  if (active.length === 0) return monthStarts
  if (active.some((g) => !g.created_at)) return monthStarts
  const earliest = active.map((g) => cairoDateStr(g.created_at)).sort()[0]
  return monthStarts.filter((m) => monthEndStr(m) >= earliest)
}

/** يمسح ذاكرة التوليد — يستخدمه زر التحديث اليدوي لإعادة التوليد الكاملة */
export function resetGenerationCache() {
  ensuredKeys.clear()
}

/**
 * يضمن توليد حصص المجموعات المعطاة لشهور البدايات المعطاة عبر RPC المخطط.
 * Idempotent تماماً: لا حصص مكررة أبداً (قيد المخطط + on conflict)، وإعادة
 * الاستدعاء لنفس (مجموعة، شهر) داخل نفس جلسة التطبيق لا تستدعي RPC أصلاً.
 * مجموعة بلا أيام جدول لا تُستدعى لها الدالة (لن تولّد شيئاً).
 *
 * أداء (3A-296): التوليد يمرّ بدالة المخطط المجمّعة generate_teacher_sessions
 * (0022) — استدعاء واحد لكل الشهور المطلوبة غير المضمونة بعد بدل استدعاء
 * لكل (مجموعة × شهر)؛ والدالة الداخلية تولّد لكل مجموعات المدرس النشطة
 * غير المؤرشفة (وهي مرشحات القائمة هنا نفسها)، فلا فرق سلوكياً.
 */
export async function ensureSessionsGenerated(
  teacherId: string,
  groups: GroupRow[],
  monthStarts: string[],
): Promise<void> {
  const active = groups.filter((g) => groupSlotsOf(g).length > 0 && g.archived_at == null)
  if (active.length === 0 || monthStarts.length === 0) return
  // شهور قبل إنشاء كل المجموعات لا تُطلَب أصلاً (MR-D25 — أرضية الإنشاء)
  const wantedMonths = monthsToGenerate(active, monthStarts)
  if (wantedMonths.length === 0) return
  // الشهور التي لم تُضمَن بعد لأي مجموعة نشطة واحدة على الأقل
  const pendingMonths = wantedMonths.filter((month) =>
    active.some((g) => !ensuredKeys.has(`${teacherId}|${g.id}|${month}`)),
  )
  if (pendingMonths.length === 0) return
  const { error } = await db().rpc('generate_teacher_sessions', {
    p_teacher_id: teacherId,
    p_months: pendingMonths,
  })
  if (error) {
    // لا نعلّم أي شهر كمضمون — المحاولة القادمة تعيد الاستدعاء كاملاً
    throw error
  }
  for (const g of active) {
    for (const month of pendingMonths) {
      ensuredKeys.add(`${teacherId}|${g.id}|${month}`)
    }
  }
}

// ---------------------------------------------------------------------------
// الإجازات — holidays صف لكل يوم (holiday_date) بقيد فريد (teacher_id, date).
// نطاق إجازة من الواجهة = صف لكل يوم في النطاق.
// إنشاء إجازة يُعلّم حصص أيامها القائمة كـ cancelled (لا حذف — المرجع §5.5
// والمخطط يولّد حصة يوم الإجازة cancelled أصلاً)، وحذف إجازة يوم يعيد حصص
// ذلك اليوم الملغاة إلى scheduled. ملحوظة موثّقة: حصة أُلغيت يدوياً في نفس
// يوم إجازة ثم حُذفت الإجازة ستُستعاد أيضاً — لا يوجد حقل «سبب إلغاء» في
// المخطط يميّز الحالتين.
// ---------------------------------------------------------------------------

const HOLIDAY_COLS = 'id, teacher_id, holiday_date, name, created_at'

export async function fetchHolidays(teacherId: string): Promise<HolidayRow[]> {
  const { data, error } = await db()
    .from('holidays')
    .select(HOLIDAY_COLS)
    .eq('teacher_id', teacherId)
    .order('holiday_date', { ascending: true })
  if (error) throw error
  return data ?? []
}

/** يضيف أيام إجازة (يتجاهل الأيام الموجودة) ويُلغي حصصها القائمة */
/**
 * (QA-3/٣) عدد الحصص المجدولة اللي هتتلغي لو الإجازة اتحفظت على التواريخ دي.
 * الإلغاء نفسه في addHolidayDates — دي بس للعدّ والتأكيد قبل الحفظ.
 */
export async function countScheduledSessionsOnDates(
  teacherId: string,
  dates: string[],
): Promise<number> {
  if (dates.length === 0) return 0
  const { count, error } = await db()
    .from('sessions')
    .select('id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .in('session_date', dates)
    .eq('status', 'scheduled')
  if (error) throw error
  return count ?? 0
}

export async function addHolidayDates(
  teacherId: string,
  dates: string[],
  name: string | null,
): Promise<void> {
  if (dates.length === 0) return
  const { error } = await db()
    .from('holidays')
    .upsert(
      dates.map((d) => ({ teacher_id: teacherId, holiday_date: d, name })),
      { onConflict: 'teacher_id,holiday_date', ignoreDuplicates: true },
    )
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  const { error: sessErr } = await db()
    .from('sessions')
    .update({ status: 'cancelled' })
    .eq('teacher_id', teacherId)
    .in('session_date', dates)
    .eq('status', 'scheduled')
  if (sessErr) throw sessErr
}

/** يحذف إجازة يوم واحد ويستعيد حصص ذلك اليوم الملغاة إلى scheduled */
export async function deleteHoliday(teacherId: string, holiday: HolidayRow): Promise<void> {
  const { error } = await db()
    .from('holidays')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', holiday.id)
  if (error) throw friendlyDbError(error, t('common.deleteError'))
  const { error: sessErr } = await db()
    .from('sessions')
    .update({ status: 'scheduled' })
    .eq('teacher_id', teacherId)
    .eq('session_date', holiday.holiday_date)
    .eq('status', 'cancelled')
  if (sessErr) throw sessErr
}

// ---------------------------------------------------------------------------
// الحصص الاستثنائية — النموذج المصمم له المخطط (sessions.kind +
// origin_session_id + status):
// • إضافية: صف جديد kind='extra' لمرة واحدة دون تغيير الجدول الثابت (§4/8).
// • منقولة: الأصلية (regular) تُعلَّم cancelled ويُنشأ صف جديد kind='moved'
//   بنفس المدة و origin_session_id يشير للأصلية (§5.5: نقل = إلغاء + نسخة).
//   أما نقل حصة extra/moved أصلاً فيُعدَّل صفّها نفسه (لا سلسلة نسخ).
// • حصة تُنشأ/تُنقل إلى يوم إجازة تُنشأ بحالة cancelled اتساقاً مع دالة
//   التوليد في المخطط.
// ---------------------------------------------------------------------------

const SESSION_COLS =
  'id, teacher_id, group_id, session_date, start_time, duration_minutes, kind, status, origin_session_id, note, created_at, updated_at'

async function isHolidayDate(teacherId: string, date: string): Promise<boolean> {
  const { data, error } = await db()
    .from('holidays')
    .select('id')
    .eq('teacher_id', teacherId)
    .eq('holiday_date', date)
    .maybeSingle()
  if (error) throw error
  return Boolean(data)
}

export async function createExtraSession(
  teacherId: string,
  input: ExtraSessionInput,
): Promise<SessionRow> {
  const existing = await db()
    .from('sessions')
    .select('id')
    .eq('teacher_id', teacherId)
    .eq('group_id', input.group_id)
    .eq('session_date', input.session_date)
    .eq('start_time', input.start_time)
    .eq('kind', 'extra')
    .limit(1)
    .maybeSingle()
  if (existing.error) throw friendlyDbError(existing.error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  if (existing.data) throw new Error(t('schedule.extraDuplicate'))
  const holiday = await isHolidayDate(teacherId, input.session_date)
  const { data, error } = await db()
    .from('sessions')
    .insert({
      teacher_id: teacherId,
      group_id: input.group_id,
      session_date: input.session_date,
      start_time: input.start_time,
      duration_minutes: input.duration_minutes,
      kind: 'extra',
      status: holiday ? 'cancelled' : 'scheduled',
      note: input.note,
    })
    .select(SESSION_COLS)
    .single()
  if (isDuplicateExtraSession(error)) throw new Error(t('schedule.extraDuplicate'))
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return data
}

function isDuplicateExtraSession(error: { code?: string; message?: string } | null): boolean {
  return error?.code === '23505' && Boolean(error.message?.includes('sessions_extra_slot_unique'))
}

/**
 * علّامة خطأ التريجر 0083 في نص خطأ PostgREST — النقل لماضٍ مرفوض
 * خادمياً أيضاً (MR-D20): العميل يفحص أولاً، والتريجر هو الضمان
 * الصلب لمن ينادي الـ API مباشرة. النص الخام لا يصل للمستخدم أبداً.
 */
const MOVE_TO_PAST_MARKER = 'session_move_to_past'

function isMoveToPastError(error: unknown): boolean {
  // خطأ PostgREST كائن عادي {code, message} لا Error — اقرأ message من
  // أيٍّ من الشكلين، وإلا ما كان التطابق ليشتغل أبداً.
  const raw = (error as { message?: unknown } | null)?.message
  const msg =
    typeof raw === 'string' ? raw : error instanceof Error ? error.message : ''
  const code = (error as { code?: unknown } | null)?.code
  return (
    msg.includes(MOVE_TO_PAST_MARKER) ||
    (code === '23514' && msg.includes('session_move_to_past'))
  )
}

export async function moveSession(
  teacherId: string,
  session: SessionRow,
  newDate: string,
  newTime: string,
): Promise<void> {
  // حدّ النقل الزمني (MR-D20): النقل لماضٍ مرفوض — اليوم أو بعده فقط.
  // المقارنة نصية سليمة لصيغة YYYY-MM-DD.
  if (newDate < todayStr()) throw new Error(t('schedule.movePastDateError'))
  const holiday = await isHolidayDate(teacherId, newDate)
  const targetStatus = holiday ? 'cancelled' : 'scheduled'

  if (session.kind !== 'regular') {
    // extra / moved: تعديل الصف نفسه — لا نسخ ولا تغيير للنوع أو الأصل
    const { error } = await db()
      .from('sessions')
      .update({ session_date: newDate, start_time: newTime })
      .eq('teacher_id', teacherId)
      .eq('id', session.id)
    if (error) {
      if (isDuplicateExtraSession(error)) throw new Error(t('schedule.extraDuplicate'))
      if (isMoveToPastError(error)) throw new Error(t('schedule.movePastDateError'))
      throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
    }
    return
  }

  // regular: إنشاء النسخة المنقولة أولاً ثم إلغاء الأصلية (مع تعويض عند الفشل)
  const { data, error } = await db()
    .from('sessions')
    .insert({
      teacher_id: teacherId,
      group_id: session.group_id,
      session_date: newDate,
      start_time: newTime,
      duration_minutes: session.duration_minutes,
      kind: 'moved',
      status: targetStatus,
      origin_session_id: session.id,
      note: session.note,
    })
    .select('id')
    .single()
  if (error) {
    if (isMoveToPastError(error)) throw new Error(t('schedule.movePastDateError'))
    throw error
  }
  const newId = data.id

  const { error: cancelErr } = await db()
    .from('sessions')
    .update({ status: 'cancelled' })
    .eq('teacher_id', teacherId)
    .eq('id', session.id)
  if (cancelErr) {
    // تعويض: احذف النسخة المنشأة حتى لا تبقى حصتان نشطتان لنفس الموعد الأصلي
    await db().from('sessions').delete().eq('teacher_id', teacherId).eq('id', newId)
    throw friendlyDbError(cancelErr, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
}

/** إلغاء / استرجاع حصة — تبديل status فقط، بلا حذف أبداً */
export async function setSessionStatus(
  teacherId: string,
  sessionId: string,
  status: 'scheduled' | 'cancelled',
): Promise<void> {
  const { error } = await db()
    .from('sessions')
    .update({ status })
    .eq('teacher_id', teacherId)
    .eq('id', sessionId)
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
}

export { monthEndStr, monthStartStr }
