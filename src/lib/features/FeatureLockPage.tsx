import { useNavigate } from 'react-router-dom'
import { Lock } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { t } from '../../i18n'
import { FEATURE_REGISTRY, type PageFeatureKey } from './registry'
import { PlanBadge, unlockPlanLabel } from './PlanBadge'

/**
 * صفحة قفل الفيتشر المصممة (0100 — حالة «مقفولة بخطة»): تحل محل
 * محتوى الفيتشر عند فتح مسارها مباشرة — اسم الفيتشر + شارة الباقة
 * التي تفتحها + شرح الترقية + سطر التواصل مع إدارة المنصة (نفس
 * صياغة حاجز الترقية الناعم UsageBarrier) + زر رجوع للرئيسية.
 * لا محتوى فعلي للفيتشر ولا خطأ خام ولا طريق مسدود — وبعرض حاوية
 * القشرة نفسه فتناسب 375px بلا تمرير أفقي. التخطيط بلغة EmptyState
 * البصرية نفسها (دائرة أيقونة + عنوان + إرشاد + زر) لكن بتركيب
 * مباشر بلا مكوّن الفراغ الكامل — حتى لا يسحب سلسلة الماسكوت إلى
 * حزمة القشرة الأولية (حارس حجم الحزمة test:bundle).
 */
export function FeatureLockPage({
  feature,
  unlockPlan,
}: {
  feature: PageFeatureKey
  unlockPlan?: string | null
}) {
  const navigate = useNavigate()
  const def = FEATURE_REGISTRY[feature]
  const body = unlockPlan
    ? t('planFeatures.lockedBodyPlan', { plan: unlockPlanLabel(unlockPlan) })
    : t('planFeatures.lockedBody')
  return (
    <div className="rise-in" data-feature-lock={feature}>
      <div className="flex justify-center pt-6">
        <PlanBadge plan={unlockPlan} />
      </div>
      <div className="text-center py-10 px-4">
        <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
          <Lock size={28} />
        </div>
        <div className="type-section mb-1">{t(def.labelKey)}</div>
        <div className="text-muted type-secondary">{body}</div>
        <div className="mt-4">
          <Button onClick={() => navigate('/')}>
            {t('common.notFoundHome')}
          </Button>
        </div>
      </div>
      <p className="text-center text-muted text-[13.5px] -mt-4 mb-0 px-4">
        {t('settings.usageBarrierContact')}
      </p>
    </div>
  )
}
