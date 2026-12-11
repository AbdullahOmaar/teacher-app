import { t } from '../../i18n'
import { normalizeStoredPhone, validateEgyptianMobile } from '../../lib/phone'
import { db } from '../../lib/supabase'
import { friendlyDbError } from '../../lib/supabaseErrors'
import { cleanText } from '../../lib/text'
import { logActivity } from '../activity/api'
import { parseGroupSlots } from './slots'
import type {
  EnrollmentRow,
  GroupInput,
  GroupRow,
  GroupWaitlistRow,
  Tables,
  WaitlistInput,
  WaitlistSource,
} from '../../types/database'

const GROUP_COLS =
  'id, teacher_id, name, billing_type, price, days, start_time, duration_minutes, slots, room, capacity, assistant_name, links, archived_at, created_at, updated_at'
/** قائمة الأعمدة قبل مهاجرة 0070 — تُستخدم عند كشف غياب عمود slots (نمط #27) */
const GROUP_COLS_LEGACY =
  'id, teacher_id, name, billing_type, price, days, start_time, duration_minutes, room, capacity, assistant_name, links, archived_at, created_at, updated_at'

/**
 * قراءة متسامحة لعمود slots (مهاجرة 0070، بوابة التجميد — نمط #27):
 * على قاعدة بلا المهاجرة يرفض PostgREST الـ select بـ PGRST204 —
 * نرجع لقائمة الأعمدة القديمة ونشتق المواعيد من المرايا (parseGroupSlots)،
 * فتبقى قراءة المجموعات وكتابتها شغالة حتى تطبيق 0070.
 */
export function isMissingSlotsColumn(error: {
  code?: string
  message?: string
} | null): boolean {
  if (!error) return false
  return error.code === 'PGRST204' || (error.message ?? '').includes('slots')
}

/** إكمال صف مجموعة قديم (بلا slots) بالمواعيد المشتقة من مراياه */
export function withSlotsFromLegacy(
  row: Omit<GroupRow, 'slots'> & { slots?: unknown },
): GroupRow {
  // القيمة المشتقة مصفوفة JSON صالحة حرفياً (كائنات يوم/وقت/مدة) — الصب
  // هنا جسر بين نوع GroupSlot الدقيق ونوع Json المولّد لا تغيير قيمة.
  return { ...row, slots: parseGroupSlots(row.slots, row) as unknown as GroupRow['slots'] }
}
const ENROLLMENT_COLS = 'id, teacher_id, student_id, group_id, price_override, prepaid_sessions, created_at'
const WAITLIST_COLS = 'id, teacher_id, group_id, name, phone, note, source, wants_trial, created_at'

/**
 * صف انتظار من العميل الم typed: ‏source نص في الأنواع المولّدة ومقيّد
 * بقيد CHECK في المخطط (group_waitlist_source_check) لقيمتي
 * WaitlistSource — التضييق هنا توثيق لذلك القيد.
 */
function toWaitlistRow(r: Tables<'group_waitlist'>): GroupWaitlistRow {
  return { ...r, source: r.source as WaitlistSource }
}

export async function fetchGroups(teacherId: string): Promise<GroupRow[]> {
  const { data, error } = await db()
    .from('groups')
    .select(GROUP_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: true })
  if (error) {
    if (isMissingSlotsColumn(error)) {
      const retry = await db()
        .from('groups')
        .select(GROUP_COLS_LEGACY)
        .eq('teacher_id', teacherId)
        .order('created_at', { ascending: true })
      if (retry.error) throw retry.error
      return (retry.data ?? []).map(withSlotsFromLegacy)
    }
    throw error
  }
  return data ?? []
}

export async function fetchGroup(teacherId: string, groupId: string): Promise<GroupRow | null> {
  const { data, error } = await db()
    .from('groups')
    .select(GROUP_COLS)
    .eq('teacher_id', teacherId)
    .eq('id', groupId)
    .maybeSingle()
  if (error) {
    if (isMissingSlotsColumn(error)) {
      const retry = await db()
        .from('groups')
        .select(GROUP_COLS_LEGACY)
        .eq('teacher_id', teacherId)
        .eq('id', groupId)
        .maybeSingle()
      if (retry.error) throw retry.error
      return retry.data ? withSlotsFromLegacy(retry.data) : null
    }
    throw error
  }
  return data ?? null
}

/**
 * حمولة حفظ مجموعة: المواعيد تُكتب ككائنات JSON صريحة (العمود jsonb) —
 * والمرايا القديمة (days/start_time/duration_minutes) تأتي جاهزة في
 * GroupInput مشتقة من المواعيد نفسها (slotsToMirrors عند النموذج).
 * النصوص الحرة منظفة عند الحفظ (دفعة 11 — 143: قصّ + دمج مسافات).
 */
function groupPayload(input: GroupInput) {
  return {
    ...input,
    name: cleanText(input.name),
    room: input.room == null ? null : cleanText(input.room),
    assistant_name: input.assistant_name == null ? null : cleanText(input.assistant_name),
    slots: input.slots.map((s) => ({
      day: s.day,
      start_time: s.start_time,
      duration_minutes: s.duration_minutes,
    })),
  }
}

/**
 * حارس اسم المجموعة المكرر (قرار المالك 2026-12-11): نفس الاسم لنفس
 * المدرّس مرفوض برسالة عربية واضحة — لا فهرس unique على القاعدة
 * (فيه تكرار قائم، والمقارنة على الاسم المطبّع قد تتعارض مع بيانات
 * موجودة). التحقق هنا في دالة الكتابة الوحيدة + نفس الرسالة في الواجهة.
 */
async function assertGroupNameAvailable(
  teacherId: string,
  name: string,
  excludeGroupId: string | null,
): Promise<void> {
  const target = cleanText(name).replace(/\s+/g, ' ').trim()
  if (!target) return
  // الاستعلام دفاعي: لو القراءة فشلت لأي سبب (صلاحية/شكل استجابة) نكمل
  // بالحفظ — الحارس هنا إرشاد للمستخدم، وقاعدة البيانات تبقى المرجع.
  try {
    const { data, error } = await db()
      .from('groups')
      .select('id, name, archived_at')
      .eq('teacher_id', teacherId)
    if (error) return
    const clash = (data ?? []).find(
      (row) =>
        row.id !== excludeGroupId &&
        !row.archived_at &&
        cleanText(String(row.name)).replace(/\s+/g, ' ').trim() === target,
    )
    if (clash) throw new Error(t('groups.duplicateNameError', { name: target }))
  } catch (err) {
    if (err instanceof Error && err.message === t('groups.duplicateNameError', { name: target })) throw err
    return
  }
}

export async function createGroup(teacherId: string, input: GroupInput): Promise<GroupRow> {
  await assertGroupNameAvailable(teacherId, input.name, null)
  const payload = groupPayload(input)
  const { data, error } = await db()
    .from('groups')
    .insert({ teacher_id: teacherId, ...payload })
    .select(GROUP_COLS)
    .single()
  if (error) {
    if (isMissingSlotsColumn(error)) {
      // قاعدة بلا 0070: المرايا في الحمولة نفسها تكفي — نسقط slots ونعيد
      const { slots: _dropped, ...withoutSlots } = payload
      void _dropped
      const retry = await db()
        .from('groups')
        .insert({ teacher_id: teacherId, ...withoutSlots })
        .select(GROUP_COLS_LEGACY)
        .single()
      if (retry.error)
        throw friendlyDbError(retry.error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
      return withSlotsFromLegacy(retry.data)
    }
    throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
  return data
}

export async function updateGroup(
  teacherId: string,
  groupId: string,
  input: GroupInput,
): Promise<GroupRow> {
  await assertGroupNameAvailable(teacherId, input.name, groupId)
  const payload = groupPayload(input)
  const { data, error } = await db()
    .from('groups')
    .update(payload)
    .eq('teacher_id', teacherId)
    .eq('id', groupId)
    .select(GROUP_COLS)
    .single()
  if (error) {
    if (isMissingSlotsColumn(error)) {
      const { slots: _dropped, ...withoutSlots } = payload
      void _dropped
      const retry = await db()
        .from('groups')
        .update(withoutSlots)
        .eq('teacher_id', teacherId)
        .eq('id', groupId)
        .select(GROUP_COLS_LEGACY)
        .single()
      if (retry.error)
        throw friendlyDbError(retry.error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
      return withSlotsFromLegacy(retry.data)
    }
    throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
  return data
}

/** قائمة طلاب مجموعة (roster): تسجيلات المجموعة مرتبطة ببيانات الطلاب */
export async function fetchGroupRoster(
  teacherId: string,
  groupId: string,
): Promise<(EnrollmentRow & { student_name: string; student_code: string; student_paused: boolean })[]> {
  const { data, error } = await db()
    .from('enrollments')
    .select(`${ENROLLMENT_COLS}, students(name, public_code, paused)`)
    .eq('teacher_id', teacherId)
    .eq('group_id', groupId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data ?? []).map((row) => {
    const st = row.students
    return {
      ...row,
      student_name: st?.name ?? '—',
      student_code: st?.public_code ?? '',
      student_paused: Boolean(st?.paused),
    }
  })
}

export async function fetchWaitlist(teacherId: string, groupId: string): Promise<GroupWaitlistRow[]> {
  const { data, error } = await db()
    .from('group_waitlist')
    .select(WAITLIST_COLS)
    .eq('teacher_id', teacherId)
    .eq('group_id', groupId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data ?? []).map(toWaitlistRow)
}

export async function addWaitlistEntry(
  teacherId: string,
  groupId: string,
  input: WaitlistInput,
): Promise<GroupWaitlistRow> {
  // دفعة 11: اسم منظف (143) + موبايل ولي الأمر بصيغة التخزين الموحدة
  // (140/177) — وإلا يصل createStudent لاحقاً برقم غير موحّد.
  const normalized: WaitlistInput = {
    name: cleanText(input.name),
    phone: normalizeStoredPhone(input.phone),
    note: input.note == null ? null : cleanText(input.note),
  }
  // MR-D76: تحقق الموبايل نفسه المطبق على فورم الطالب (validateStudentPhones
  // عبر validateEgyptianMobile المشترك — MR-D44/MR-D53): قبله كان الرقم غير
  // الصالح يمرّ خاماً من normalizeStoredPhone ويُحفَظ في قائمة الانتظار
  // (12345 اتحفظ فعلياً في R16) بينما فورم الطالب يرفض القيمة نفسها.
  // الفارغ مسموح (الحقل اختياري).
  if (
    normalized.phone != null &&
    normalized.phone.trim() !== '' &&
    validateEgyptianMobile(normalized.phone) === null
  ) {
    throw new Error(t('groups.wlPhoneError'))
  }
  const { data, error } = await db()
    .from('group_waitlist')
    .insert({ teacher_id: teacherId, group_id: groupId, ...normalized })
    .select(WAITLIST_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return toWaitlistRow(data)
}

/** حذف طلب انتظار (رفض طلب حجز أو إزالة اسم يدوياً) */
export async function deleteWaitlistEntry(teacherId: string, entryId: string): Promise<void> {
  const { error } = await db()
    .from('group_waitlist')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', entryId)
  if (error) throw friendlyDbError(error, t('common.deleteError'))
}

/**
 * قبول طلب انتظار: يتحول لطالب مسجل في مجموعة الطلب نفسها — يُنشأ الطالب
 * (رقم الانتظار هو موبايل ولي الأمر)، يُسجَّل في المجموعة، ثم يُحذف طلب
 * الانتظار. طلب الحصة التجريبية وملاحظة ولي الأمر تنتقلان لملاحظة مستوى
 * الطالب حتى لا تضيعا. عند فشل أي خطوة بعد إنشاء الطالب يبقى الطلب في
 * مكانه ليعيد المدرس المحاولة (التسجيل upsert آمن التكرار).
 */
export async function acceptWaitlistEntry(
  teacherId: string,
  entry: GroupWaitlistRow,
): Promise<{ studentId: string }> {
  const { createStudent, upsertEnrollment } = await import('../students/api')
  const levelBits = [
    entry.wants_trial ? t('groups.apiTrialNote') : null,
    entry.source === 'booking_page' && entry.note ? t('groups.apiBookingNote', { note: entry.note }) : entry.note,
  ].filter(Boolean)
  const student = await createStudent(teacherId, {
    name: entry.name,
    grade: null,
    school: null,
    phone: null,
    guardian_name: null,
    guardian_phone: entry.phone,
    level_note: levelBits.length ? levelBits.join(' — ') : null,
    paused: false,
  })
  await upsertEnrollment(teacherId, {
    student_id: student.id,
    group_id: entry.group_id,
    price_override: null,
    prepaid_sessions: null,
  })
  await deleteWaitlistEntry(teacherId, entry.id)
  return { studentId: student.id }
}

// ---------------------------------------------------------------------------
// حذف / أرشفة آمنة (Phase 2 — خطوة 10)
//
// قواعد المجموعة:
// - الأرشفة (groups.archived_at من 0007): تتوقف المجموعة عن توليد حصص
//   جديدة (حارس في RPC generate_group_sessions + تصفية ensureSessionsGenerated)
//   ولا تظهر كخيار تسجيل جديد، وتبقى كل بياناتها التاريخية سليمة.
// - الحذف النهائي لمجموعة فارغة تماماً فقط: لا تسجيلات ولا حصص ولا فواتير
//   ولا تقييمات. أي تاريخ ⇒ أرشفة فقط. والقاعدة تحرس أيضاً:
//   invoices.group_id بقيد on delete restrict يمنع حذف أي مجموعة لها فواتير.
// - عند حذف مجموعة فارغة إلا من قائمة الانتظار، تُحذف أسماء الانتظار معها
//   (on delete cascade) — ويُذكر ذلك صراحة في شاشة التأكيد قبل التنفيذ.
// - لا تُحذف أي فاتورة أو دفعة من هذا المسار إطلاقاً.
// ---------------------------------------------------------------------------

export interface GroupFootprint {
  enrollmentCount: number
  sessionCount: number
  invoiceCount: number
  assessmentCount: number
  waitlistCount: number
  /** الحذف النهائي مسموح فقط لمجموعة بلا أي تاريخ تشغيلي أو مالي */
  canDelete: boolean
}

/** الجداول القابلة للعدّ في بصمة المجموعة — كلها تحمل teacher_id وgroup_id */
type GroupCountTable = 'enrollments' | 'sessions' | 'invoices' | 'assessments' | 'group_waitlist'

async function countGroupRows(
  table: GroupCountTable,
  teacherId: string,
  groupId: string,
): Promise<number> {
  const { count, error } = await db()
    .from(table)
    .select('*', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq('group_id', groupId)
  if (error) throw error
  return count ?? 0
}

/** بصمة المجموعة: ما يرتبط بها فعلياً — أساس قرار «حذف نهائي أم أرشفة فقط» */
export async function fetchGroupFootprint(
  teacherId: string,
  groupId: string,
): Promise<GroupFootprint> {
  const [enrollmentCount, sessionCount, invoiceCount, assessmentCount, waitlistCount] =
    await Promise.all([
      countGroupRows('enrollments', teacherId, groupId),
      countGroupRows('sessions', teacherId, groupId),
      countGroupRows('invoices', teacherId, groupId),
      countGroupRows('assessments', teacherId, groupId),
      countGroupRows('group_waitlist', teacherId, groupId),
    ])
  return {
    enrollmentCount,
    sessionCount,
    invoiceCount,
    assessmentCount,
    waitlistCount,
    canDelete:
      enrollmentCount === 0 && sessionCount === 0 && invoiceCount === 0 && assessmentCount === 0,
  }
}

/** أرشفة مجموعة (archived=true) أو إلغاء أرشفتها — البيانات التاريخية لا تُمس */
export async function setGroupArchived(
  teacherId: string,
  groupId: string,
  archived: boolean,
): Promise<void> {
  const before = await fetchGroup(teacherId, groupId).catch(() => null)
  const { error } = await db()
    .from('groups')
    .update({ archived_at: archived ? new Date().toISOString() : null })
    .eq('teacher_id', teacherId)
    .eq('id', groupId)
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  void logActivity(teacherId, {
    event_type: archived ? 'group_archived' : 'group_unarchived',
    entity_type: 'group',
    entity_id: groupId,
    entity_label: before?.name ?? null,
    details: {},
  })
}

/**
 * حذف نهائي لمجموعة فارغة تماماً. وجود فاتورة يمنعه بقيد restrict في
 * القاعدة فيظهر سبب واضح؛ وبقية الروابط (انتظار فقط عملياً عند هذه النقطة)
 * تُحذف cascade.
 */
export async function deleteGroup(teacherId: string, groupId: string): Promise<void> {
  const before = await fetchGroup(teacherId, groupId).catch(() => null)
  const { error } = await db()
    .from('groups')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', groupId)
  if (error) throw friendlyDbError(error, t('groups.apiDeleteGroupError'))
  void logActivity(teacherId, {
    event_type: 'group_deleted',
    entity_type: 'group',
    entity_id: groupId,
    entity_label: before?.name ?? null,
    details: {},
  })
}

/** عدّاد طلاب كل مجموعة (لبطاقات القائمة وشريط السعة) */
export function countByGroup(enrollments: EnrollmentRow[]): Map<string, number> {
  const map = new Map<string, number>()
  for (const e of enrollments) map.set(e.group_id, (map.get(e.group_id) ?? 0) + 1)
  return map
}

/**
 * عدّاد الطلاب النشطين لكل مجموعة (نقي — MR-D32): التسجيلات المرتبطة
 * بطالب موقوف (مؤرشف) لا تُحسب — الكرسي يتحرّر بالأرشفة. مدخلاته
 * صفوف تسجيل تحمل حالة إيقاف الطالب (كما يرجعها
 * ‏fetchActiveEnrollmentCounts).
 */
export function countActiveByGroup(
  rows: { group_id: string; student_paused: boolean }[],
): Map<string, number> {
  const map = new Map<string, number>()
  for (const r of rows) {
    if (r.student_paused) continue
    map.set(r.group_id, (map.get(r.group_id) ?? 0) + 1)
  }
  return map
}

/**
 * عدّاد الطلاب النشطين لكل مجموعة من الخادم (MR-D32): استعلام واحد
 * يجلب التسجيلات مع حالة إيقاف الطالب، والعدّ النقي أعلاه يستثني
 * الموقوفين — فبطاقات المجموعات وشريط السعة يعرضان الكراسي المشغولة
 * فعلاً. مجموعة بلا طلاب نشطين لا تظهر في الخريطة (القارئ يستخدم
 * ‏counts.get(id) ?? 0).
 */
export async function fetchActiveEnrollmentCounts(teacherId: string): Promise<Map<string, number>> {
  const { data, error } = await db()
    .from('enrollments')
    .select('group_id, students!inner(paused)')
    .eq('teacher_id', teacherId)
  if (error) throw error
  return countActiveByGroup(
    (data ?? []).map((row) => ({
      group_id: row.group_id,
      student_paused: Boolean(row.students?.paused),
    })),
  )
}
