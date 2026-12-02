import { useState } from 'react'

/**
 * أفاتار المدرّس في القشرة (الشريط العلوي + الشريط الجانبي) — MR-D79:
 * رابط الصورة قد يكون سليم الشكل (يعدّي safeImageUrl) لكنه ميت فعلياً
 * (404 / ملف فاسد / نطاق انتهى) — بلا معالجة كان المتصفح يرسم أيقونة
 * صورة مكسورة داخل الدائرة ولا يظهر البديل المصمّم (حرف الاسم) أبداً.
 * هنا: فشل التحميل يسقط العرض على حرف الاسم فوراً.
 *
 * حالة الفشل مفتاحها الرابط نفسه (failedUrl) لا علم عام: فعند تغيّر
 * الرابط (صورة جديدة حُفظت) تُجرَّب الصورة الجديدة من جديد تلقائياً
 * بلا أي تصفير يدوي للحالة.
 */
export function TeacherAvatar({
  avatarUrl,
  avatarLetter,
  className,
}: {
  avatarUrl: string | null | undefined
  avatarLetter: string
  /** كلاسات دائرة الحاوية — يحدّدها كل سطح (حجم/انكماش) كما كانت قبل الاستخراج */
  className: string
}) {
  const [failedUrl, setFailedUrl] = useState<string | null>(null)
  const showImage = avatarUrl != null && avatarUrl !== '' && failedUrl !== avatarUrl
  return (
    <span className={className}>
      {showImage ? (
        <img
          src={avatarUrl}
          alt=""
          className="w-full h-full object-cover"
          onError={() => setFailedUrl(avatarUrl)}
        />
      ) : (
        avatarLetter
      )}
    </span>
  )
}
