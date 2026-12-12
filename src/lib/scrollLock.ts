/**
 * قفل تمرير الصفحة بعدّاد مرجعي (عيب المالك 2026-12-11 3:25: «لما اعمل
 * تكبير الفيديو واقفل بيعمل مشكلة في سكرول الأبلكيشن كله»).
 *
 * السبب: كل مكوّن (Sheet / مشغّل الفيديو المكبّر / صفحة الدروس) كان
 * بيحفظ `document.body.style.overflow` ويرجّعه في التنظيف. لما اتنين
 * بيتقفلوا مع بعض، ترتيب التنظيف بيخلي واحد يرجّع «hidden» بعد ما
 * التاني رجّع القيمة الأصلية — فيفضل الجسم مقفول والصفحة مش بتتحرك.
 *
 * الحل: عدّاد واحد + قيمة أصلية واحدة محفوظة عند أول قفل، والقفل
 * بيتفكّ لما آخر حامل يحرّر. كل مستدعٍ بياخد دالة تحرير ويستدعيها
 * في تنظيفه (والاستدعاء المكرر آمن).
 */
let locks = 0
let savedOverflow: string | null = null

export function lockBodyScroll(): () => void {
  if (typeof document === 'undefined') return () => {}
  if (locks === 0) {
    savedOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
  }
  locks += 1
  let released = false
  return () => {
    if (released) return
    released = true
    locks = Math.max(0, locks - 1)
    if (locks === 0) {
      document.body.style.overflow = savedOverflow ?? ''
      savedOverflow = null
    }
  }
}

/** للاختبارات فقط: عدد الحوامل الحالي */
export function bodyScrollLockCount(): number {
  return locks
}
