import type { ReactNode } from 'react'

/**
 * صف القائمة القياسي (بحث §5): عنصر قيادي 40px + اسم 15/600 + ثانوي 13.5
 * + عنصر ذيلي، والفاصل بين الصفوف يبدأ من محاذاة النص (حشوة 16 + قيادي 40
 * + فجوة 12 = 68px) لا من حافة البطاقة. يُستخدم داخل بطاقة `p-0 overflow-hidden`.
 *
 * النمط المضغوط `dense` (3A-949 بند 8 — قرار المالك: تقليل حشوة
 * الكروت للنص): الحشوة مناصفة (8 أفقياً + 6 رأسياً بدل 16/12)
 * وفاصل بمحاذاة 60px (8 + 40 + 12) — معتمد في كروت الطلاب
 * والفواتير تحديداً، وباقي مستخدمي الصف على الحشوة القياسية.
 */
export function ListRow({
  leading,
  title,
  secondary,
  trailing,
  first = false,
  dense = false,
  className = '',
  titleClassName,
  secondaryClassName,
}: {
  leading?: ReactNode
  title: ReactNode
  secondary?: ReactNode
  trailing?: ReactNode
  first?: boolean
  /** حشوة مناصفة (3A-949 بند 8) — لكروت الطلاب/الفواتير */
  dense?: boolean
  className?: string
  /** تجاوز تنسيق العنوان لسياقات بعينها (3A-384: قاعدة المالك الصريحة
   *  «الاسم الطويل يكمل بنقط …» في صفوف الحضور/الواجبات/الفواتير) —
   *  الافتراضي يبقى الالتفاف الكامل (3A-331 عائلة ب) */
  titleClassName?: string
  /** تجاوز تنسيق السطر الثانوي لنفس السياقات */
  secondaryClassName?: string
}) {
  return (
    <div className={className}>
      {!first && (
        <div
          className={`${dense ? 'ms-[60px]' : 'ms-[68px]'} border-t border-border`}
          aria-hidden="true"
        />
      )}
      <div
        className={`flex items-center gap-3 min-h-[64px] ${dense ? 'px-2 py-1.5' : 'px-4 py-3'}`}
      >
        {leading}
        <div className="flex-1 min-w-0">
          {/* (3A-331 عائلة ب): العنوان يلتف كاملاً بدل truncate — القصّ كان
              يخفي أسماء طلاب عند 360px («منى يوسف بر…»)، والالتفاف يحافظ
              على بنية الصف (القيادي/الذيلي ثابتان والبطاقة تتمدد رأسياً) */}
          <div
            className={
              titleClassName ??
              'font-semibold text-[15px] leading-[1.6] break-words'
            }
          >
            {title}
          </div>
          {secondary != null && (
            /* (3A-331 عائلة ب): الثانوي يلتف كاملاً بلا line-clamp — التثبيت
               بسطرين كان يقصّ سطر بيانات الفاتورة/الطالب منتصف السنة
               («نوفمبر 026…») عند 360–390px؛ الالتفاف الكامل يعرضه كله */
            <div
              className={
                secondaryClassName ??
                'text-muted text-[13.5px] leading-[1.7] break-words'
              }
            >
              {secondary}
            </div>
          )}
        </div>
        {trailing}
      </div>
    </div>
  )
}
