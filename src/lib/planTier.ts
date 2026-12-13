import goldBadge from '../assets/mascot/doffy-gold-badge.webp'
import { effectivePlanSlug } from './planDisplay'
import proBadge from '../assets/mascot/doffy-pro-badge.webp'

// ===========================================================================
// مستويات دوفي للباقات (تجربة مالك 2026-11-30): شارة مصغّرة بجانب اسم
// المدرّس بحسب باقته الحالية — الشارة هي الباقي الوحيد من التجربة.
//
// الربط الافتراضي (يُصحَّح من هنا فقط — مكان واحد):
//   center (أعلى باقة مدفوعة) ← جولد · pro ← برو · أي باقة أخرى ← مجاني.
// المجاني لا شارة مصغّرة له.
// (الصورة الافتراضية بحسب المستوى أُحيلت للتقاعد في إصلاح بند 19 —
// 2026-12-03: بديل غياب الصورة الشخصية موحّد في كل الأسطح على
// DEFAULT_TEACHER_AVATAR_SRC، فلا مصدر صورة هنا بعد اليوم.)
// الأصول ملفات ثابتة يصدرها البناء كما هي — لا تُضمَّن في JS أبداً.
// ===========================================================================

export type PlanTier = 'gold' | 'pro' | 'free'

/** مفتاح الباقة ← مستوى دوفي. غياب المفتاح = المستوى المجاني. */
export const PLAN_TIER_BY_SLUG: Readonly<Record<string, PlanTier>> = {
  center: 'gold',
  pro: 'pro',
}

/**
 * مستوى دوفي لباقة ما. بلا مفتاح باقة (null/undefined/فارغ) ← null:
 * لا مصدر فلا شارة — نفس قاعدة «ما لا مصدر له يُخفى لا يُخترع»
 * في بقية أسطح الملف.
 */
export function planTierFor(planSlug: string | null | undefined): PlanTier | null {
  if (!planSlug) return null
  // الباقة الفعلية (trial = احترافي — MR-D116): مساحة تجريبية كانت
  // تطلع «مجاني» بلا شارة هنا بينما لوحة الأدمن تقول «احترافي».
  return PLAN_TIER_BY_SLUG[effectivePlanSlug(planSlug) ?? ''] ?? 'free'
}

/** مصدر الشارة المصغّرة للمستوى — المجاني بلا شارة (null). */
export function planTierBadgeSrc(tier: PlanTier): string | null {
  if (tier === 'gold') return goldBadge
  if (tier === 'pro') return proBadge
  return null
}


