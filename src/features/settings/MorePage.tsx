import { useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { prefetchRoute, prefetchRoutesIdle } from '../../lib/routePrefetch'
import {
  BookOpen,
  BookOpenCheck,
  CalendarDays,
  ChartColumn,
  ChevronLeft,
  Landmark,
  Megaphone,
  NotebookPen,
  Settings,
  Sparkles,
  Users,
  UserSquare2,
  type LucideIcon,
} from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { t } from '../../i18n'
import { useNewFeatures } from '../newFeatures/hooks'
import { NewBadge } from '../newFeatures/NewBadge'
import { featureForPath } from '../newFeatures/registry'
import { featureKeyForPath } from '../../lib/features/registry'
import { canViewMoneyNav, isMoneyNavPath } from '../../components/layout/navModel'
import { useFeatureStates } from '../../lib/features/states'
import { PlanBadge } from '../../lib/features/PlanBadge'

/**
 * قائمة «المزيد» — 10 صفوف شغل يومي (3A-955، خطة معتمدة
 * 2026-11-29) + صفّ «الحفظ والقرآن» (قرار مالك 2026-11-30 —
 * صفحة «قريبًا» مصممة): بنود البيانات والدعم (استيراد/سجل نشاط/نسخ
 * احتياطي/تصدير/دعم وملاحظات) انتقلت لمجموعة «البيانات والدعم»
 * في فهرس الإعدادات؛ فهرس الإعدادات نفسه آخر صف هنا.
 */
const MENU: { icon: LucideIcon; label: string; path: string }[] = [
  { icon: CalendarDays, label: t('settings.moreSchedule'), path: '/schedule' },
  { icon: Users, label: t('settings.moreGroups'), path: '/groups' },
  { icon: NotebookPen, label: t('settings.moreGrades'), path: '/grades' },
  { icon: BookOpenCheck, label: t('settings.moreHomework'), path: '/homework' },
  { icon: BookOpen, label: t('settings.moreQuran'), path: '/quran' },
  { icon: Sparkles, label: t('settings.moreAssistant'), path: '/assistant' },
  { icon: Landmark, label: t('settings.moreMoney'), path: '/money' },
  { icon: ChartColumn, label: t('settings.moreAnalytics'), path: '/analytics' },
  { icon: UserSquare2, label: t('settings.morePortal'), path: '/portal-links' },
  // إعلانات المنصة (مهمة 17/23 — 0065): حتى تطبيق 0065 تعرض
  // «قريباً» مصممة لا خطأ خام
  { icon: Megaphone, label: t('settings.moreAnnouncements'), path: '/announcements' },
  { icon: Settings, label: t('settings.moreSettings'), path: '/settings' },
]

/** قائمة «المزيد» — صفوف تنقّل لبقية الأقسام (المرجع: renderMore) */
export function MorePage() {
  const navigate = useNavigate()
  const teacher = useCurrentTeacher()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const canViewMoney = canViewMoneyNav(teacher.status === 'ready' ? teacher.role : null, teacher.status === 'ready' ? teacher.permissions : null)
  // حالات الفيتشرز (0100): صف مخفي يغيب من القائمة، وصف مقفول
  // بباقة يبقى ظاهراً بشارة باقته (فتحه يعرض صفحة القفل المصممة
  // من حارس المسار). قبل حلّ الحالات كل شيء «شغالة» كما هو اليوم.
  const feat = useFeatureStates(teacherId, isOwner)
  const visibleMenu = MENU.map((item) => {
    const key = featureKeyForPath(item.path)
    return { item, state: key ? feat.states[key] : ('working' as const), key }
  }).filter(({ state }) => state !== 'hidden')
    // حساب مساعد بلا can_view_money لا يرى مسارات المال في «المزيد»
    // (طلب المالك 2026-12-13) — نفس قاعدة الشريط الجانبي.
    .filter(({ item }) => canViewMoney || !isMoneyNavPath(item.path))
  // شارات نظام «جديد» (المهمة 24): صف خاصية مسجلة غير مشاهَدة يحمل
  // الشارة حتى أول فتح لها — الحالة من useNewFeatures (فشل جلبها =
  // لا شارات، انظر hooks.ts)
  const { isUnseen } = useNewFeatures(teacherId)
  // تسخين وجهات القائمة عند الخمول (3A-312 — بند ٢): أول ضغطة على أي
  // صف كانت تدفع ثمن جلب حزمة الوجهة وتحليلها بعد الضغطة (مقاساً حتى
  // 1207ms للتحليلات)؛ الآن تُسخَّن الحزم تسلسلياً أثناء وقوف المستخدم
  // على هذه الصفحة، وبدء لمس أي صف يُسخّن وجهته فوراً احتياطاً
  // مفاتيح سجل الجلب المسبق بلا باراميترات (مسار الحزمة فقط)
  // قائمة الوجهات الظاهرة فقط — صف مخفي لا تُسخَّن وجهته أصلاً
  const visiblePathsKey = visibleMenu.map(({ item }) => item.path).join('|')
  useEffect(
    () => prefetchRoutesIdle(visiblePathsKey.split('|').map((p) => p.split('?')[0])),
    [visiblePathsKey],
  )
  return (
    <Card className="p-0 overflow-hidden">
      {visibleMenu.map(({ item, state, key }, i) => {
        const Icon = item.icon
        const newDef = featureForPath(item.path)
        return (
          <button
            key={item.path}
            onClick={() => navigate(item.path)}
            onPointerDown={() => prefetchRoute(item.path.split('?')[0])}
            style={{ animationDelay: `${Math.min(i, 8) * 35}ms` }}
            className={`rise-in w-full flex items-center gap-3 px-4 min-h-[64px] bg-transparent border-0 cursor-pointer text-text text-start hover:bg-soft active:bg-soft ${
              i < visibleMenu.length - 1 ? 'border-b border-border' : ''
            }`}
          >
            <span className="w-10 h-10 rounded-xl bg-soft text-primary flex items-center justify-center shrink-0">
              <Icon size={24} />
            </span>
            <span className="flex-1 font-semibold text-[15px]">{item.label}</span>
            {state === 'plan_locked' && key ? (
              <PlanBadge plan={feat.unlockPlans[key]} />
            ) : null}
            {newDef && isUnseen(newDef.id) ? <NewBadge /> : null}
            <ChevronLeft size={20} className="text-muted" />
          </button>
        )
      })}
    </Card>
  )
}
