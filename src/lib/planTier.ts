import goldAvatar from '../assets/mascot/doffy-gold-avatar.webp'
import goldBadge from '../assets/mascot/doffy-gold-badge.webp'
import proAvatar from '../assets/mascot/doffy-pro-avatar.webp'
import proBadge from '../assets/mascot/doffy-pro-badge.webp'
import freeAvatar from '../assets/mascot/icon.webp'

// ===========================================================================
// مستويات دوفي للباقات (تجربة مالك 2026-11-30): شارة مصغّرة بجانب اسم
// المدرّس + صورة افتراضية لمن لا صورة شخصية له — بحسب باقته الحالية.
//
// الربط الافتراضي (يُصحَّح من هنا فقط — مكان واحد):
//   center (أعلى باقة مدفوعة) ← جولد · pro ← برو · أي باقة أخرى ← مجاني.
// المجاني لا شارة مصغّرة له، وصورته الافتراضية هي أيقونة دوفي الأصلية
// القائمة (assets/mascot/icon.webp — نفس أيقونة شاشات الدخول).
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
 * لا مصدر فلا شارة ولا صورة افتراضية (يبقى بديل الأحرف القائم) —
 * نفس قاعدة «ما لا مصدر له يُخفى لا يُخترع» في بقية أسطح الملف.
 */
export function planTierFor(planSlug: string | null | undefined): PlanTier | null {
  if (!planSlug) return null
  return PLAN_TIER_BY_SLUG[planSlug] ?? 'free'
}

/** مصدر الشارة المصغّرة للمستوى — المجاني بلا شارة (null). */
export function planTierBadgeSrc(tier: PlanTier): string | null {
  if (tier === 'gold') return goldBadge
  if (tier === 'pro') return proBadge
  return null
}

/** مصدر الصورة الافتراضية للمستوى — المجاني = أيقونة دوفي الأصلية. */
export function planTierAvatarSrc(tier: PlanTier): string {
  if (tier === 'gold') return goldAvatar
  if (tier === 'pro') return proAvatar
  return freeAvatar
}
