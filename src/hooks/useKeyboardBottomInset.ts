import { useEffect, useState } from 'react'

/**
 * ارتفاع الشريط المخفي أسفل نافذة التخطيط بسبب لوحة مفاتيح الموبايل
 * (بالبكسل) — أو 0 عندما لا توجد لوحة مفاتيح مفتوحة.
 *
 * لماذا: ‏`position: sticky/fixed; bottom: X`‏ يُحسَب ضد نافذة التخطيط
 * (layout viewport)، بينما لوحة المفاتيح على الموبايل تصغّر نافذة العرض
 * المرئية (visual viewport) فقط — الـmeta في ‏index.html‏ بلا
 * ‏`interactive-widget`‏ فالسلوك الافتراضي ‏`resizes-visual`‏ هو السائد
 * على أندرويد، وعلى iOS اللوحة تطفو فوق الصفحة أصلاً. فحين تفتح اللوحة
 * يبقى أسفل نافذة التخطيط مدفوناً تحتها، والعنصر «اللاصق» لا يجلس على
 * حافة اللوحة بل يتحرك مع إزاحة/تمرير المتصفح للمنطقة المرئية.
 *
 * الحل: الجزء المخفي أسفل نافذة العرض المرئية =
 * ‏`innerHeight - visualViewport.height - visualViewport.offsetTop`‏
 * وهو ارتفاع اللوحة بالضبط حين تكون مفتوحة، فيُستخدَم كإزاحة سفلية
 * للعنصر اللاصق فيجلس على الحافة العليا للوحة ويرافقها أثناء حركتها
 * (أحداث resize/scroll على visualViewport تتوالى أثناء الأنيميشن).
 * أقل من 60px ضوضاء قياس/أشرطة متصفح — لا تُعدّ لوحة مفاتيح (اللوحات
 * الحقيقية أطول بكثير)، فيبقى السلوك المصمم كما هو بلا أي إزاحة.
 * بلا ‏visualViewport‏ (متصفحات قديمة جداً) يبقى الرقم 0 دائماً.
 */
export function useKeyboardBottomInset(): number {
  const [inset, setInset] = useState(0)

  useEffect(() => {
    const vv = window.visualViewport
    if (!vv) return
    const update = () => {
      const hidden = window.innerHeight - vv.height - vv.offsetTop
      setInset(hidden > 60 ? Math.round(hidden) : 0)
    }
    update()
    vv.addEventListener('resize', update)
    vv.addEventListener('scroll', update)
    return () => {
      vv.removeEventListener('resize', update)
      vv.removeEventListener('scroll', update)
    }
  }, [])

  return inset
}
