import { Crown } from 'lucide-react'
import { t } from '../../i18n'

/**
 * اسم عرض باقة الفتح لشارة القفل وصفحة القفل: نفس مفاتيح قاموس
 * `planLabel` في لوحة الأدمن حرفياً — لكن بسويتش محلي صغير هنا
 * عمداً: استيراد وحدة تسميات الأدمن كلها إلى حزمة القشرة الأولية
 * (الشارة تُرسم في التنقّل) يكسر ميزانية الحزمة (حارس test:bundle)،
 * فتبقى التسميات الكاملة للوحة في شريحتها الكسولة وحدها.
 */
export function unlockPlanLabel(slug: string): string {
  switch (slug) {
    case 'basic':
      return t('platformAdmin.planBasic')
    case 'pro':
      return t('platformAdmin.planPro')
    case 'pilot':
      return t('platformAdmin.planPilot')
    case 'trial':
      return t('platformAdmin.planTrial')
    case 'free':
      return t('platformAdmin.planFree')
    case 'center':
      return t('platformAdmin.planCenter')
    default:
      return t('platformAdmin.noPlan')
  }
}

/**
 * شارة قفل الباقة (0100): علامة «الفيتشر دي لباقة أعلى» الموحّدة —
 * نفس لغة شارة «برو» القائمة في بطاقة الصفحة الشخصية (قرص warn +
 * تاج). باسم الباقة التي تفتح الفيتشر عند معرفتها من الخادم، وإلا
 * «باقة أعلى» العامة. تُستخدم في التنقّل وفهرس الإعدادات وبطاقة
 * الباقة وصفحة القفل — مكوّن واحد فلا نسخ بصرية موازية.
 */
export function PlanBadge({
  plan,
  className,
}: {
  /** سلاج الباقة التي تفتح الفيتشر — null/غائب = باقة أعلى غير مسمّاة */
  plan?: string | null
  className?: string
}) {
  return (
    <span
      data-plan-badge
      className={`inline-flex items-center gap-1 text-[12px] font-bold bg-warn/15 text-warn-text rounded-full px-2 py-0.5 shrink-0 ${className ?? ''}`}
    >
      <Crown size={13} />
      {plan ? unlockPlanLabel(plan) : t('planFeatures.badgeHigherPlan')}
    </span>
  )
}
