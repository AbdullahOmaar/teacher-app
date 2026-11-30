import { planTierBadgeSrc, planTierFor } from '../../lib/planTier'

/**
 * شارة دوفي المصغّرة (~20px) بجانب اسم المدرّس — تجربة مالك
 * 2026-11-30. تُرسم لباقتَي «سنتر» (جولد) و«برو» فقط؛ المجاني
 * وغياب مصدر الباقة = لا شارة إطلاقاً. الشارة زخرفية بجانب نصّ
 * الباقة القائم أصلاً في كل سطح (شارة النص في الترويسة / نص
 * «الباقة» في صف الأدمن) فهي aria-hidden بلا نص بديل مكرّر.
 */
export function PlanTierBadge({
  planSlug,
  size = 20,
}: {
  planSlug: string | null | undefined
  size?: number
}) {
  const tier = planTierFor(planSlug)
  const src = tier ? planTierBadgeSrc(tier) : null
  if (!src) return null
  return (
    <img
      src={src}
      alt=""
      aria-hidden="true"
      className="shrink-0 rounded-full object-cover select-none"
      style={{ width: size, height: size }}
    />
  )
}
