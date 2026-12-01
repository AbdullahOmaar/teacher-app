// ===========================================================================
// مساعدات عرض المحتوى الغني (بند مالك 2026-12-01 15:31): كل عنصر
// محتوى بيعرض محتواه نفسه في الكارت مش عنوانًا بس. دوال نقية:
// كشف روابط الـPDF ومعاينة الروابط العامة (أيقونة الموقع + نطاقه —
// جلب بيانات وصفية من العميل مش متاح بسبب CORS فده النمط الأمين
// البسيط اللي بتستخدمه أدوات صفحات الروابط).
// ===========================================================================

/** هل الرابط ملف PDF؟ (المسار بينتهي بـ.pdf — بأي حالة أحرف) */
export function isPdfUrl(raw: string | null | undefined): boolean {
  if (!raw) return false
  try {
    return new URL(raw.trim()).pathname.toLowerCase().endsWith('.pdf')
  } catch {
    return false
  }
}

export interface LinkPreview {
  /** اسم النطاق المعروض (من غير www) */
  host: string
  /** أيقونة الموقع من أصله نفسه */
  faviconUrl: string
}

/** أجزاء معاينة رابط عام — أو null لأي رابط غير سليم/غير ويب */
export function linkPreviewParts(raw: string | null | undefined): LinkPreview | null {
  if (!raw) return null
  try {
    const u = new URL(raw.trim())
    if (u.protocol !== 'http:' && u.protocol !== 'https:') return null
    return {
      host: u.hostname.replace(/^www\./, ''),
      faviconUrl: `${u.origin}/favicon.ico`,
    }
  } catch {
    return null
  }
}
