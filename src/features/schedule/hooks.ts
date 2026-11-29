import { useMutation, useQuery } from '@tanstack/react-query'
import type { ExtraSessionInput, GroupRow, HolidayRow, SessionRow } from '../../types/database'
import { INVALIDATION_SETS, useInvalidatePrefixes } from '../../lib/invalidate'
import {
  addHolidayDates,
  createExtraSession,
  deleteHoliday,
  ensureSessionsGenerated,
  fetchHolidays,
  fetchSessionsInRange,
  moveSession,
  setSessionStatus,
} from './api'

/** كل مفاتيح وحدة الجدول تبدأ بـ 'schedule' */
export const SCHED = 'schedule'

/**
 * ضمان التوليد: يستدعي دالة المخطط لكل (مجموعة × شهر) مطلوب.
 * المفتاح يشمل معرفات المجموعات والشهور — مجموعة جديدة أو شهر جديد
 * يعيد التشغيل، وداخل api طبقة ذاكرة تمنع تكرار RPC لنفس الثلاثية.
 */
export function useGeneration(
  teacherId: string | undefined,
  groups: GroupRow[] | undefined,
  monthStarts: string[],
) {
  const groupsKey = groups ? groups.map((g) => g.id).sort().join(',') : ''
  const monthsKey = [...monthStarts].sort().join(',')
  return useQuery({
    queryKey: [SCHED, 'gen', teacherId, groupsKey, monthsKey],
    enabled: Boolean(teacherId && groups),
    staleTime: Infinity,
    // 3 محاولات (MR-D57): ردّ واحد مقطوع في المنتصف (IncompleteRead)
    // كان يستنفد المحاولة الوحيدة فيعلّق السلسلة كلها — قراءة اليوم
    // تظل معطّلة بانتظار نجاح التوليد فلا تستقر قائمة الحصص أبداً.
    // إعادة المحاولة آمنة ورخيصة: ensureSessionsGenerated لا تُعلّم
    // أي شهر مضموناً عند الخطأ فتُعاد الدعوة كاملة، وعند النجاح
    // تُحفظ الشهور المضمونة فلا يتكرر RPC لها.
    retry: 3,
    queryFn: async () => {
      await ensureSessionsGenerated(teacherId!, groups!, monthStarts)
      return true
    },
  })
}

/** حصص مدى زمني حقيقية من sessions — تُفعَّل بعد اكتمال توليد شهور المدى */
export function useScheduleSessions(
  teacherId: string | undefined,
  from: string,
  to: string,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [SCHED, 'sessions', teacherId, from, to],
    enabled: Boolean(teacherId) && enabled,
    queryFn: () => fetchSessionsInRange(teacherId!, from, to),
  })
}

export function useHolidays(teacherId: string | undefined) {
  return useQuery({
    queryKey: [SCHED, 'holidays', teacherId],
    enabled: Boolean(teacherId),
    queryFn: () => fetchHolidays(teacherId!),
  })
}

/**
 * أي تعديل في الجدول يبطل كاش الجدول والرئيسية معاً (تقرأ نفس الجدول)،
 * والحضور أيضاً: قوائم حضور اليوم تُشتق من sessions مباشرة فنقل حصة
 * أو إلغاؤها يغيّرها (3A-377). المجموعة في INVALIDATION_SETS.schedule.
 */
function useInvalidateSchedule() {
  return useInvalidatePrefixes(INVALIDATION_SETS.schedule)
}

export function useAddHolidays(teacherId: string) {
  const invalidate = useInvalidateSchedule()
  return useMutation({
    mutationFn: ({ dates, name }: { dates: string[]; name: string | null }) =>
      addHolidayDates(teacherId, dates, name),
    onSuccess: invalidate,
  })
}

export function useDeleteHoliday(teacherId: string) {
  const invalidate = useInvalidateSchedule()
  return useMutation({
    mutationFn: (holiday: HolidayRow) => deleteHoliday(teacherId, holiday),
    onSuccess: invalidate,
  })
}

export function useCreateExtraSession(teacherId: string) {
  const invalidate = useInvalidateSchedule()
  return useMutation({
    mutationFn: (input: ExtraSessionInput) => createExtraSession(teacherId, input),
    onSuccess: invalidate,
  })
}

export function useMoveSession(teacherId: string) {
  const invalidate = useInvalidateSchedule()
  return useMutation({
    mutationFn: ({ session, date, time }: { session: SessionRow; date: string; time: string }) =>
      moveSession(teacherId, session, date, time),
    onSuccess: invalidate,
  })
}

export function useSetSessionStatus(teacherId: string) {
  const invalidate = useInvalidateSchedule()
  return useMutation({
    mutationFn: ({ sessionId, status }: { sessionId: string; status: 'scheduled' | 'cancelled' }) =>
      setSessionStatus(teacherId, sessionId, status),
    onSuccess: invalidate,
  })
}
