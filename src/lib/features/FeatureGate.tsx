import { Suspense, lazy, type ReactNode } from 'react'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import type { PageFeatureKey } from './registry'
import { useFeatureStates } from './states'
import { FeatureLockPage } from './FeatureLockPage'

// صفحة 404 تُحمَّل كسولة كما في بوابتها الأصلية (NotFoundGate) حتى
// لا يسحب الاستيراد الثابت وحدتها إلى حزمة القشرة الرئيسية
const NotFoundPage = lazy(() =>
  import('../../features/notfound/NotFoundPage').then((m) => ({
    default: m.NotFoundPage,
  })),
)

/**
 * حارس مسار الفيتشر (0100 — خطوة 2): يغلّف محتوى المسارات المسجّلة
 * في سجل الفيتشرز (عبر القشرة التي تحسم مفتاح المسار من السجل)
 * ويطبّق الحالة المحسومة خادمياً كما هي:
 * - شغالة ← الصفحة كما هي حرفياً.
 * - مقفولة بخطة ← صفحة القفل المصممة (FeatureLockPage) بدل المحتوى.
 * - مخفية خالص ← صفحة 404 المصممة القائمة داخل القشرة — كأن المسار
 *   غير موجود أصلاً (الإخفاء طبقة عرض: لا حذف ولا تعطيل بيانات).
 * قبل حلّ حمولة الاستحقاقات (أو لغير المالك الذي لا تُجلب له)
 * تُرسم الصفحة كما هي — فالأسطح القديمة وحرّاسها القائمون يعملون
 * بلا أي تغيير حتى تصل حمولة محسومة فعلية.
 */
export function FeatureGate({
  feature,
  children,
}: {
  feature: PageFeatureKey
  children: ReactNode
}) {
  const teacher = useCurrentTeacher()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const { states, unlockPlans, resolved } = useFeatureStates(teacherId, isOwner)
  const state = states[feature]
  if (!resolved) return <>{children}</>
  if (state === 'hidden') {
    return (
      <Suspense fallback={null}>
        <NotFoundPage />
      </Suspense>
    )
  }
  if (state === 'plan_locked') {
    return (
      <FeatureLockPage feature={feature} unlockPlan={unlockPlans[feature]} />
    )
  }
  return <>{children}</>
}
