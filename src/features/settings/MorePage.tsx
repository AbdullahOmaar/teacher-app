import { useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { prefetchRoute, prefetchRoutesIdle } from '../../lib/routePrefetch'
import {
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

/**
 * قائمة «المزيد» — 10 صفوف شغل يومي فقط (3A-955، خطة معتمدة
 * 2026-11-29): بنود البيانات والدعم (استيراد/سجل نشاط/نسخ
 * احتياطي/تصدير/دعم وملاحظات) انتقلت لمجموعة «البيانات والدعم»
 * في فهرس الإعدادات؛ فهرس الإعدادات نفسه آخر صف هنا.
 */
const MENU: { icon: LucideIcon; label: string; path: string }[] = [
  { icon: CalendarDays, label: t('settings.moreSchedule'), path: '/schedule' },
  { icon: Users, label: t('settings.moreGroups'), path: '/groups' },
  { icon: NotebookPen, label: t('settings.moreGrades'), path: '/grades' },
  { icon: BookOpenCheck, label: t('settings.moreHomework'), path: '/homework' },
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
  // شارات نظام «جديد» (المهمة 24): صف خاصية مسجلة غير مشاهَدة يحمل
  // الشارة حتى أول فتح لها — الحالة من useNewFeatures (فشل جلبها =
  // لا شارات، انظر hooks.ts)
  const { isUnseen } = useNewFeatures(teacherId)
  // تسخين وجهات القائمة عند الخمول (3A-312 — بند ٢): أول ضغطة على أي
  // صف كانت تدفع ثمن جلب حزمة الوجهة وتحليلها بعد الضغطة (مقاساً حتى
  // 1207ms للتحليلات)؛ الآن تُسخَّن الحزم تسلسلياً أثناء وقوف المستخدم
  // على هذه الصفحة، وبدء لمس أي صف يُسخّن وجهته فوراً احتياطاً
  // مفاتيح سجل الجلب المسبق بلا باراميترات (مسار الحزمة فقط)
  useEffect(() => prefetchRoutesIdle(MENU.map((m) => m.path.split('?')[0])), [])
  return (
    <Card className="p-0 overflow-hidden">
      {MENU.map((item, i) => {
        const Icon = item.icon
        const newDef = featureForPath(item.path)
        return (
          <button
            key={item.path}
            onClick={() => navigate(item.path)}
            onPointerDown={() => prefetchRoute(item.path.split('?')[0])}
            style={{ animationDelay: `${Math.min(i, 8) * 35}ms` }}
            className={`rise-in w-full flex items-center gap-3 px-4 min-h-[64px] bg-transparent border-0 cursor-pointer text-text text-start hover:bg-soft active:bg-soft ${
              i < MENU.length - 1 ? 'border-b border-border' : ''
            }`}
          >
            <span className="w-10 h-10 rounded-xl bg-soft text-primary flex items-center justify-center shrink-0">
              <Icon size={24} />
            </span>
            <span className="flex-1 font-semibold text-[15px]">{item.label}</span>
            {newDef && isUnseen(newDef.id) ? <NewBadge /> : null}
            <ChevronLeft size={20} className="text-muted" />
          </button>
        )
      })}
    </Card>
  )
}
