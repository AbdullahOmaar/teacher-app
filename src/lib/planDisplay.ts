import { t } from '../i18n'

/**
 * اسم الباقة الواحد لكل الشاشات — مصدر حقيقة واحد (شكوى المالك
 * 2026-12-13: نفس الحساب ظهر «مجاني» في الصفحة الشخصية و«احترافي» في
 * لوحة الأدمن). السبب كان خريطتين منفصلتين: لوحة الأدمن بتمرّر الباقة
 * على effectivePlanSlug (trial ← pro — MR-D116) قبل التسمية، وشارة
 * الصفحة الشخصية كانت تعرف pro/center فقط وترمي أي مفتاح تاني على
 * «مجاني». أي سطح بيعرض اسم باقة لازم يمرّ من هنا.
 */

/**
 * الباقة الفعلية المعروضة: «التجريبي» عندنا هو الاحترافي مجاناً 30
 * يوماً (MR-D116 — ملاحظة مالك 2026-12-04)، فمساحة على trial اسم
 * باقتها الحقيقي «احترافي»، وكلمة «تجريبي» شارةُ فترةٍ لا اسمَ باقة.
 */
export function effectivePlanSlug(
  slug: string | null | undefined,
): string | null {
  if (!slug) return null
  return slug === 'trial' ? 'pro' : slug
}

/** اسم الباقة المعروض — نفس النص في كل الشاشات، وأي مفتاح مجهول «بدون باقة» */
export function planDisplayLabel(slug: string | null | undefined): string {
  switch (effectivePlanSlug(slug)) {
    case 'free':
      return t('platformAdmin.planFree')
    case 'basic':
      return t('platformAdmin.planBasic')
    case 'pro':
      return t('platformAdmin.planPro')
    case 'pilot':
      return t('platformAdmin.planPilot')
    case 'center':
      return t('platformAdmin.planCenter')
    default:
      return t('platformAdmin.noPlan')
  }
}
