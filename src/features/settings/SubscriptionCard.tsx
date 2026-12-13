import { Check, Crown, Lock } from 'lucide-react'
import { Link } from 'react-router-dom'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { LoadingState } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { FEATURE_LIST } from '../../lib/features/registry'
import { parseFeatureStates } from '../../lib/features/states'
import { PlanBadge } from '../../lib/features/PlanBadge'
import {
  useEffectiveEntitlements,
  useSubscription,
  useUsageSummary,
} from '../platform-admin/hooks'
import {
  usageEntryFor,
  type UsageEntry,
  type UsageKey,
} from '../platform-admin/usage'
import { t } from '../../i18n'
import { planDisplayLabel } from '../../lib/planDisplay'

/**
 * بطاقة «باقتك الحالية» في صفحة الباقة (مهمة 19 — 0058؛ إعادة صياغة
 * بند المالك 2026-12-01 رقم 32): الباقة وحالتها أولاً، ثم استخدام
 * المدرّس مقابل حدوده بأشرطة تقدّم، ثم المزايا، ثم طريق الترقية
 * الواضح (عن طريق إدارة المنصة — زر للدعم). قراءة فقط: لا دفع ولا
 * تغيير باقة من هنا. مالك فقط.
 * حتى تُطبَّق 0058 عند بوابة تجميد فيز 2 ترجع الدالة null فتُخفى
 * البطاقة بأدب — لا باقة افتراضية مخترعة ولا رسالة خطأ مزعجة.
 * وأثناء الجلب تظهر حالة التحميل الموحّدة (دوفي) بدل غياب البطاقة
 * ثم ظهورها فجأة (بند المالك 28 — تحميل الإعدادات الموحّد).
 */
export function SubscriptionCard() {
  const teacher = useCurrentTeacher()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : ''
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const subQ = useSubscription(teacherId || undefined, isOwner)
  // الاستحقاقات الفعّالة (0059): سطر واحد «تفعيل خاص» عند وجود تجاوز
  // نشط — تُخفى تماماً قبل تطبيق المهاجرة (الدالة غائبة → null).
  const entQ = useEffectiveEntitlements(teacherId || undefined, isOwner)
  // استخدام الشهر الحالي (0062 — الخطوة 5): يُخفى تماماً قبل تطبيق
  // المهاجرة (الدالة غائبة → null) فتبقى الحدود وحدها معروضة.
  const usageQ = useUsageSummary(teacherId || undefined, isOwner)

  if (!isOwner) return null
  if (subQ.isPending) {
    return (
      <Card>
        <LoadingState label={t('settings.planCardTitle')} />
      </Card>
    )
  }
  const sub = subQ.data
  if (!sub) {
    // حالة التحميل الموحدة (بند المالك 28): البطاقة كانت ترجع null
    // أثناء التحميل فتومض الصفحة بلا أي حالة — دلوقتي دوفي الموحد.
    // الخطأ/غياب البيانات بيضل null زي النهاردة (سلوك بلا تغيير).
    if (subQ.isPending) {
      return (
        <Card>
          <div className="flex items-center gap-2 mb-1">
            <Crown size={20} className="text-primary" />
            <span className="type-section">{t('settings.planCardTitle')}</span>
          </div>
          <LoadingState />
        </Card>
      )
    }
    return null
  }
  const usage = usageQ.data ?? null
  // حالات الفيتشرز المحسومة (0100): تُقرأ من نفس حمولة الاستحقاقات
  // المجلوبة أعلاه (لا نداء إضافي) — قسم المزايا لا يُرسم إلا عندما
  // تحمل الحمولة حقل states فعلياً (0100 مطبّقة)؛ قبلها البطاقة كما
  // هي حرفياً، والمخفي من المزايا لا يُذكر أصلاً (طبقة عرض فقط).
  const parsedFeatures = parseFeatureStates(entQ.data)
  const visibleFeatures = parsedFeatures.statesAvailable
    ? FEATURE_LIST.filter(
        (def) => parsedFeatures.states[def.key] !== 'hidden',
      )
    : []
  const anyAtLimit =
    usage !== null &&
    [
      usage.students,
      usage.messagesMonth,
      usage.storageMb,
      usage.teamMembers,
      usage.aiMessagesMonth,
    ].some((e) => e.atLimit)
  const hasOverride =
    (entQ.data?.overridesApplied.length ?? 0) > 0
  // الحدود المعروضة هي الفعّالة (باقة ⊕ تجاوز) عند توفرها — وإلا
  // حدود الباقة نفسها؛ فلا تُعرض أرقام تجاوزها التجاوز.
  const limits = entQ.data?.limits ?? sub.limits

  const statusLabel =
    sub.status === 'active'
      ? t('settings.planStatusActive')
      : sub.status === 'past_due'
        ? t('settings.planStatusPastDue')
        : sub.status === 'cancelled'
          ? t('settings.planStatusCancelled')
          : t('settings.planStatusTrial')

  const trialDaysLeft = sub.trialEndsAt
    ? Math.ceil(
        (new Date(sub.trialEndsAt).getTime() - Date.now()) / 86_400_000,
      )
    : null

  const rows: Array<{
    label: string
    limit: number | null
    usageKey: UsageKey
    unit?: string
  }> = [
    {
      label: t('settings.planLimitStudents'),
      limit: limits.maxStudents,
      usageKey: 'max_students',
    },
    {
      label: t('settings.planLimitMessages'),
      limit: limits.maxMessagesMonth,
      usageKey: 'max_messages_month',
    },
    {
      label: t('settings.planLimitStorage'),
      limit: limits.maxStorageMb,
      usageKey: 'max_storage_mb',
      unit: t('settings.planUnitMb'),
    },
    {
      label: t('settings.planLimitTeam'),
      limit: limits.maxTeamMembers,
      usageKey: 'max_team_members',
    },
    {
      label: t('settings.planLimitAi'),
      limit: limits.maxAiMessagesMonth,
      usageKey: 'max_ai_messages_month',
    },
  ]

  const formatLimit = (limit: number | null, unit?: string): string => {
    if (limit === null) return t('settings.planUnlimited')
    return unit ? `${limit.toLocaleString('ar-EG')} ${unit}` : limit.toLocaleString('ar-EG')
  }

  /** «المستخدم / الحد» عند توفر الملخص — وإلا الحد وحده كما كان */
  const formatUsage = (entry: UsageEntry, unit?: string): string => {
    const used = entry.used.toLocaleString('ar-EG')
    if (entry.limit === null) {
      return `${used} / ${t('settings.planUnlimited')}`
    }
    const limit = unit
      ? `${entry.limit.toLocaleString('ar-EG')} ${unit}`
      : entry.limit.toLocaleString('ar-EG')
    return `${used} / ${limit}`
  }

  return (
    <Card>
      {/* ترويسة الباقة: الاسم والحالة أول ما تقع عليه العين — عنوان
          «باقتك الحالية» نفسه في ترويسة الصفحة فلا يتكرر هنا */}
      <div className="flex items-center gap-2 flex-wrap">
        <Crown size={22} className="text-primary shrink-0" />
        {/* اسم الباقة من planDisplayLabel وحده — اسم الكتالوج «تجريبي»
            في trial كان بيخالف لوحة الأدمن («احترافي»)، وحالة التجربة
            بتظهر في الشيب المجاور أصلاً */}
        <span className="font-bold text-[17px]">{planDisplayLabel(sub.planSlug)}</span>
        <span className="text-[12px] font-semibold text-primary-d bg-soft rounded-full px-2 py-0.5">
          {statusLabel}
        </span>
        {sub.isPilot && (
          <span className="text-[12px] font-semibold text-primary-d bg-soft rounded-full px-2 py-0.5">
            {t('settings.planPilotBadge')}
          </span>
        )}
      </div>
      <p className="text-muted text-[13.5px] mt-1 mb-3">{t('settings.planCardIntro')}</p>

      {sub.trialEndsAt && (
        <p className="text-[13.5px] font-semibold mb-3">
          {t('settings.planTrialEnds')}:{' '}
          {new Date(sub.trialEndsAt).toLocaleDateString('ar-EG')}
          {trialDaysLeft !== null && trialDaysLeft >= 0 && (
            <span className="text-muted font-normal">
              {' '}
              ({t('settings.planTrialDaysLeft', { days: trialDaysLeft })})
            </span>
          )}
        </p>
      )}

      {hasOverride && (
        <p className="text-primary text-[13.5px] font-semibold mb-3">
          {t('settings.planOverrideNote')}
        </p>
      )}

      {/* الاستخدام مقابل الحدود: شريط تقدّم لكل بند له استخدام وحدّ */}
      <div className="type-section mb-2">{t('settings.planUsageTitle')}</div>
      <div className="flex flex-col gap-3">
        {rows.map((row) => {
          const entry = usage ? usageEntryFor(usage, row.usageKey) : null
          const pct =
            entry && entry.limit !== null && entry.limit > 0
              ? Math.min(100, Math.round((entry.used / entry.limit) * 100))
              : null
          return (
            <div key={row.label}>
              <div className="flex items-baseline justify-between gap-2">
                <span className="text-muted text-[13px]">{row.label}</span>
                <span className="text-[14.5px] font-semibold">
                  {entry
                    ? formatUsage(entry, row.unit)
                    : formatLimit(row.limit, row.unit)}
                </span>
              </div>
              {pct !== null && (
                <div className="h-1.5 rounded-full bg-soft mt-1 overflow-hidden">
                  <div
                    className={`h-full rounded-full ${entry?.atLimit ? 'bg-warn' : 'bg-primary'}`}
                    style={{ width: `${pct}%` }}
                  />
                </div>
              )}
            </div>
          )
        })}
      </div>

      {anyAtLimit && (
        <p className="text-warn-text text-[13.5px] font-semibold mt-3 mb-0">
          {t('settings.planUsageReached')}
        </p>
      )}

      {parsedFeatures.statesAvailable && (
        <div className="mt-4">
          <div className="type-section mb-1">
            {t('planFeatures.cardFeaturesTitle')}
          </div>
          <p className="text-muted text-[13.5px] mb-2">
            {t('planFeatures.cardFeaturesIntro')}
          </p>
          <ul className="flex flex-col gap-1.5 mb-0 ps-0 list-none">
            {visibleFeatures.map((def) => {
              const state = parsedFeatures.states[def.key]
              return (
                <li
                  key={def.key}
                  className="flex items-center gap-2 text-[14px]"
                >
                  {state === 'working' ? (
                    <Check size={16} className="text-primary shrink-0" />
                  ) : (
                    <Lock size={16} className="text-warn-text shrink-0" />
                  )}
                  <span className="flex-1">{t(def.labelKey)}</span>
                  {state === 'plan_locked' && (
                    <PlanBadge plan={parsedFeatures.unlockPlans[def.key]} />
                  )}
                </li>
              )
            })}
          </ul>
        </div>
      )}

      {/* طريق الترقية: واضح ومباشر — التفعيل عند إدارة المنصة عبر
          الدعم (لا دفع داخل التطبيق في v1)؛ أعلى باقة بلا قسم ترقية */}
      {sub.planSlug !== 'center' && (
        <div className="mt-5 border-t border-border pt-4">
          <div className="type-section mb-1">{t('settings.planUpgradeTitle')}</div>
          <p className="text-muted text-[13.5px] mb-0">
            {t('settings.planUpgradeBody')}
          </p>
          <Link to="/support">
            <Button className="mt-3">{t('settings.planUpgradeCta')}</Button>
          </Link>
        </div>
      )}
    </Card>
  )
}
