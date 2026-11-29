import { useQuery } from '@tanstack/react-query'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/ui/toast'
import {
  guardWrite,
  resolveActivationState,
  type ActivationState,
} from '../lib/activationGate'
import { useCurrentTeacher } from './useCurrentTeacher'

/**
 * حالة تفعيل مساحة العمل النشطة + حارس كتابة جاهز للاستدعاء من أزرار
 * الإنشاء/الحفظ (0091 — 3A-956).
 *
 * المالك: التفعيل من صف مدرّسه المحلّل أصلاً في useCurrentTeacher —
 * بلا طلب إضافي. المساعد: صف مضيفه لا يُقرأ بـRLS، فيُسأل الخادم عبر
 * RPC ‏workspace_activated (محروس: مالك أو عضو نشط فقط) ويُخزّن مؤقتاً.
 *
 * guard(): تُرجع true فينفّذ الزر إجراءه، أو false فلا ينفّذ شيئاً
 * وتظهر رسالة التصميم الواحدة. الإنفاذ الحقيقي خادمي (تريجر 0091)؛
 * هذا الحارس يمنع فتح النماذج أصلاً لحساب غير مفعّل.
 */
export function useActivationGate(): ActivationState & { guard: () => boolean } {
  const resolution = useCurrentTeacher()
  const toast = useToast()

  const isAssistant = resolution.status === 'ready' && resolution.role === 'assistant'
  const teacherId = resolution.status === 'ready' ? resolution.teacherId : null

  const hostQ = useQuery({
    queryKey: ['workspace-activated', teacherId],
    enabled: Boolean(supabase && isAssistant && teacherId),
    staleTime: 60_000,
    queryFn: async (): Promise<boolean> => {
      const { data, error } = await supabase!.rpc('workspace_activated', {
        p_teacher_id: teacherId!,
      })
      if (error) throw error
      return data
    },
  })

  const state: ActivationState =
    resolution.status !== 'ready'
      ? { known: false, activated: false }
      : resolveActivationState({
          role: resolution.role,
          ownAccountActivated: resolution.teacher?.account_activated ?? null,
          hostActivated: hostQ.data ?? null,
        })

  return {
    ...state,
    guard: () => guardWrite(state, (message) => toast(message, 'error')),
  }
}
