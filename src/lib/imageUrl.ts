// ===========================================================================
// روابط الصور المُدخلة من المدرّس (MR-D52 — أمان)
// ----------------------------------------------------------------------------
// قاعدة واحدة لكل رابط صورة يكتبه المدرّس (أفاتار `teachers.avatar_url`
// وغلاف `teacher_profiles.cover_image_url`): رابط مطلق http/https بنطاق
// حقيقي، بلا فراغات. أي مخطط آخر (`javascript:` / `data:` / `vbscript:` /
// `file:`) أو رابط نسبي أو نسبي-المخطط (`//host/x`) مرفوض — فلا يُحفظ
// ولا يُعرض أبداً. القاعدة مطابقة عمداً لقاعدة الروابط الخارجية القائمة
// (`isValidExternalUrl` في `features/profile/api.ts`) حتى لا ينكسر رابط
// غلاف/محتوى محفوظ سليم — والفرق الوحيد أن هذه النسخة تقبل القيم
// الغائبة (null/undefined) لأنها تُستدعى أيضاً عند العرض.
// ===========================================================================

const MAX_IMAGE_URL_LENGTH = 1000

/** رابط صورة خارجي آمن: http/https فقط، بصيغة URL حقيقية، بلا فراغات */
export function isSafeImageUrl(raw: unknown): boolean {
  if (typeof raw !== 'string') return false
  const v = raw.trim()
  if (v === '' || v.length > MAX_IMAGE_URL_LENGTH || /\s/.test(v)) return false
  if (!/^https?:\/\//i.test(v)) return false
  try {
    const u = new URL(v)
    return (u.protocol === 'http:' || u.protocol === 'https:') && u.hostname.includes('.')
  } catch {
    return false
  }
}

/**
 * رابط الصورة الآمن نفسه بعد التقليم، أو null عندما يكون غير آمن/غائباً —
 * للعرض: القيمة غير الآمنة تسقط على البديل المصمّم (أفاتار الأحرف /
 * تدرّج الغلاف) ولا تُمرَّر لـ `<img src>` أبداً.
 */
export function safeImageUrl(raw: string | null | undefined): string | null {
  if (typeof raw !== 'string') return null
  const v = raw.trim()
  return isSafeImageUrl(v) ? v : null
}
