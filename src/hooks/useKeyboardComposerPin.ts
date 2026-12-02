import { useEffect, type RefObject } from 'react'

/**
 * تثبيت ملحّن المساعد على الحافة العليا للوحة مفاتيح الموبايل
 * (MR-D74 — الإصلاح الثاني، بعد #235).
 *
 * لماذا لم يكفِ #235: أبقى الملّحن عنصرًا لاصقًا (sticky) داخل تدفق
 * الرسائل وكتب إزاحته السفلية عبر حالة React محسوبة من
 * visualViewport. موضع العنصر اللاصق داخل التدفق تحكمه حالة التمرير
 * وارتفاع المحتوى لا نافذة العرض المرئية، وكل إزاحة عرض (offsetTop)
 * يقوم بها المتصفح لإظهار حقل الكتابة المركّز كانت تغيّر القيمة
 * المقاسة، فتُعاد كتابة الإزاحة بحالة جديدة، فيعيد المتصفح الإزاحة
 * من جديد — حلقة تغذية راجعة بين حالة React وإزاحة المتصفح ظهرت
 * على هاتف حقيقي قفزًا فوق وتحت (تحقق مالك حي 2026-12-02 على بناء
 * فيه #235). وفي الهندسة التي تصغر فيها نافذة التخطيط مع المرئية
 * معًا تبقى القيمة المقاسة صفرًا فلا يعمل التعويض أصلًا.
 *
 * هذا الخطاف يفترض أن الملّحن خارج التدفق (fixed تحت lg — من
 * كلاسات الصفحة) ويكتب `style.bottom` على العقدة مباشرة بلا أي
 * حالة React: لا إعادة تصيير، ولا إعادة تخطيط للصفحة، فلا حلقة.
 * القيمة هي الجزء المخفي من نافذة التخطيط أسفل المرئية
 * (innerHeight - visualViewport.height - visualViewport.offsetTop)
 * وهو ارتفاع اللوحة بالضبط حين تكون مفتوحة، فيجلس الملّحن على
 * حافتها العليا ويرافق أنيميشن فتحها وإغلاقها. عتبتا اشتباك/فكّ
 * (120/40px) بهستيريسيس: تمنعان الرفرفة عند حدّ واحد وتمنعان
 * اعتبار ضوضاء أشرطة المتصفح (~52px) لوحة مفاتيح. التحديثات
 * مُجمَّعة بـ requestAnimationFrame. على الشاشات ≥1024px لا يعمل
 * الخطاف — يبقى سلوك sticky المصمم على الديسكتوب كما هو.
 */
export function useKeyboardComposerPin(ref: RefObject<HTMLElement | null>): void {
  useEffect(() => {
    const el = ref.current
    const vv = window.visualViewport
    if (!el || !vv) return
    const mq =
      typeof window.matchMedia === 'function'
        ? window.matchMedia('(max-width: 1023px)')
        : null
    let raf = 0
    let engaged = false

    const apply = () => {
      raf = 0
      if (mq && !mq.matches) {
        if (engaged) {
          engaged = false
          el.style.bottom = ''
        }
        return
      }
      const hidden = Math.max(0, window.innerHeight - vv.height - vv.offsetTop)
      if (!engaged && hidden > 120) engaged = true
      else if (engaged && hidden < 40) engaged = false
      el.style.bottom = engaged ? `${Math.round(hidden)}px` : ''
    }
    const schedule = () => {
      if (!raf) raf = requestAnimationFrame(apply)
    }
    apply()
    vv.addEventListener('resize', schedule)
    vv.addEventListener('scroll', schedule)
    if (mq) mq.addEventListener('change', schedule)
    return () => {
      vv.removeEventListener('resize', schedule)
      vv.removeEventListener('scroll', schedule)
      if (mq) mq.removeEventListener('change', schedule)
      if (raf) cancelAnimationFrame(raf)
      el.style.bottom = ''
    }
  }, [ref])
}
