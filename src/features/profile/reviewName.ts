/**
 * اسم المقيّم على الصفحة العامة (قرار المالك 2026-12-07): الزائر
 * مايشوفش اسم طالب كامل أبداً — الاسم الأول بس، ولو مفيش اسم
 * تفضل التسمية العامة («طالب» / «ولي أمر»).
 *
 * المصدر الأساسي هو الخادم (0137 — public_teacher_profile بيرجّع
 * الاسم الأول)، والدالة دي دفاع تاني في الواجهة لو الحمولة رجعت
 * باسم كامل من نسخة أقدم، وأيضاً تنظيف للمسافات الزايدة.
 */
export function firstNameOnly(name: string | null | undefined): string {
  if (!name) return ''
  const trimmed = name.trim()
  if (trimmed === '') return ''
  // أول مقطع غير فارغ — يفصل على أي نوع مسافة (عادي/غير فاصل/nbsp)
  const parts = trimmed.split(/[\s\u00a0\u200f\u200e]+/).filter(Boolean)
  return parts[0] ?? ''
}
