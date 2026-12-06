import { db } from '../../lib/supabase'
import { shortTime } from '../../lib/format'
import {
  generationWindowMonths,
  monthEndStr,
  parseDate,
  resetGenerationCache,
  todayStr,
} from '../schedule/api'
import { ensureSessionsGenerated } from '../schedule/api'
import { groupSlotsOf } from './slots'
import type { GroupRow, GroupSlot } from '../../types/database'

/**
 * (MR-D126) تعديل أيام/مواعيد مجموعة كان بيضيف الحصص الجديدة على الأيام
 * الجديدة وبيسيب القديمة زي ما هي — فالمجموعة تبقى عليها حصص في أيام
 * مش موجودة في جدولها، وبتظهر في الجدول والحضور كأنها حصص حقيقية.
 *
 * المزامنة دي بتشتغل بعد حفظ تعديل المواعيد:
 * 1) كل حصة قادمة منتظمة على يوم/وقت مش من المواعيد الجديدة تتشال — بس
 *    لو مالهاش أي أثر (حضور، إشعار وصول، حالة مش «مجدولة»، ملاحظة، أو
 *    أصل حصة منقولة).
 * 2) الحصص اللي عليها أثر مابتتمسحش خالص، وبترجع في قايمة عشان الشاشة
 *    تقول للمدرس بالاسم والتاريخ.
 * 3) بعد المسح يتولّد من جديد على المواعيد الجديدة (نفس مولّد الشهر).
 */

export type KeptWhy = 'attendance' | 'notification' | 'status' | 'note' | 'origin'

export interface ResyncKept {
  date: string
  time: string
  why: KeptWhy
}

export interface ResyncResult {
  deleted: number
  created: number
  kept: ResyncKept[]
}

interface SessionLite {
  id: string
  session_date: string
  start_time: string
  duration_minutes: number
  status: string
  note: string | null
  origin_session_id: string | null
}

const SESSION_COLS =
  'id, session_date, start_time, duration_minutes, status, note, origin_session_id'

/** هل الحصة دي على واحد من مواعيد المجموعة (نفس اليوم ونفس وقت البدء)؟ */
export function sessionMatchesSlots(
  session: Pick<SessionLite, 'session_date' | 'start_time'>,
  slots: GroupSlot[],
): boolean {
  const day = parseDate(session.session_date).getDay()
  const time = shortTime(session.start_time)
  return slots.some((s) => s.day === day && s.start_time === time)
}

/** الموعد المطابق ليوم الحصة (أول موعد بنفس اليوم) — للمدة الصحيحة */
function slotForDate(date: string, slots: GroupSlot[]): GroupSlot | null {
  const day = parseDate(date).getDay()
  return slots.find((s) => s.day === day) ?? null
}

export async function resyncGroupSessions(
  teacherId: string,
  group: GroupRow,
): Promise<ResyncResult> {
  const slots = groupSlotsOf(group)
  if (slots.length === 0 || group.archived_at) return { deleted: 0, created: 0, kept: [] }

  const today = todayStr()
  const months = generationWindowMonths(today)
  const windowEnd = monthEndStr(months[months.length - 1])

  const { data, error } = await db()
    .from('sessions')
    .select(SESSION_COLS)
    .eq('teacher_id', teacherId)
    .eq('group_id', group.id)
    .eq('kind', 'regular')
    .gte('session_date', today)
    .lte('session_date', windowEnd)
  if (error) throw error
  const rows = (data ?? []) as SessionLite[]

  const stale = rows.filter((r) => !sessionMatchesSlots(r, slots))
  const kept: ResyncKept[] = []
  const untouched: SessionLite[] = []

  if (stale.length > 0) {
    const ids = stale.map((r) => r.id)
    const [attendance, notifications] = await Promise.all([
      db().from('attendance').select('session_id').in('session_id', ids),
      db().from('guardian_notifications').select('session_id').in('session_id', ids),
    ])
    // لو أي استعلام أثر فشل، منمسحش حاجة خالص — الحذف من غير التأكد
    // من الأثر خطر أكبر من سيبانة حصة قديمة
    if (attendance.error) throw attendance.error
    if (notifications.error) throw notifications.error
    const withAttendance = new Set(
      ((attendance.data ?? []) as { session_id: string }[]).map((x) => x.session_id),
    )
    const withNotification = new Set(
      ((notifications.data ?? []) as { session_id: string }[]).map((x) => x.session_id),
    )
    for (const r of stale) {
      const why: KeptWhy | null = withAttendance.has(r.id)
        ? 'attendance'
        : withNotification.has(r.id)
          ? 'notification'
          : r.status !== 'scheduled'
            ? 'status'
            : r.note
              ? 'note'
              : r.origin_session_id
                ? 'origin'
                : null
      if (why) kept.push({ date: r.session_date, time: shortTime(r.start_time), why })
      else untouched.push(r)
    }
    if (untouched.length > 0) {
      const { error: delError } = await db()
        .from('sessions')
        .delete()
        .in(
          'id',
          untouched.map((r) => r.id),
        )
      if (delError) throw delError
    }
  }

  // نفس اليوم ونفس الوقت لكن المدة اتغيرت: تتحدّث في مكانها (مفيش أثر بيضيع)
  for (const r of rows) {
    if (!sessionMatchesSlots(r, slots)) continue
    const slot = slotForDate(r.session_date, slots)
    if (slot && slot.duration_minutes !== r.duration_minutes) {
      const { error: updError } = await db()
        .from('sessions')
        .update({ duration_minutes: slot.duration_minutes })
        .eq('id', r.id)
      if (updError) throw updError
    }
  }

  const remaining = rows.length - untouched.length
  resetGenerationCache()
  await ensureSessionsGenerated(teacherId, [group], months)

  const { count } = await db()
    .from('sessions')
    .select('id', { count: 'exact', head: true })
    .eq('teacher_id', teacherId)
    .eq('group_id', group.id)
    .eq('kind', 'regular')
    .gte('session_date', today)
    .lte('session_date', windowEnd)

  return {
    deleted: untouched.length,
    created: Math.max(0, (count ?? remaining) - remaining),
    kept,
  }
}
