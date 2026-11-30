/**
 * لغة العرض (MR-D65): مخزن وحدة واحد بنمط hooks/useTheme حرفياً —
 * حالة مشتركة واحدة يقرأها ويكتبها كل مستدعٍ عبر اشتراك خارجي،
 * والاختيار تفضيل جهاز يُحفظ في localStorage (نفس تصنيف
 * `teacher-app-theme` في جرد lib/logoutCleanup: يبقى بعد تسجيل
 * الخروج فيعود المستخدم للغته عند إعادة الدخول).
 *
 * الافتراضي «ar» — سلوك التطبيق قبل هذه الخاصية حرفياً.
 */

export type Locale = 'ar' | 'en'

export const LOCALE_STORAGE_KEY = 'teacher-app-locale'

export function isLocale(v: unknown): v is Locale {
  return v === 'ar' || v === 'en'
}

/** اتجاه المستند لكل لغة: العربية RTL والإنجليزية LTR */
export function dirFor(locale: Locale): 'rtl' | 'ltr' {
  return locale === 'ar' ? 'rtl' : 'ltr'
}

function readStoredLocale(): Locale {
  try {
    const saved = localStorage.getItem(LOCALE_STORAGE_KEY)
    return isLocale(saved) ? saved : 'ar'
  } catch {
    // تخزين محظور (WebView مقيّد/وضع خاص): الافتراضي الآمن «ar» ولا
    // ينهار استيراد الوحدة (نفس معالجة useTheme — 3A-384)
    return 'ar'
  }
}

/**
 * هل اختار المستخدم لغة صراحةً على هذا الجهاز؟ وجود مفتاح التخزين =
 * اختيار صريح (كل setLocale يكتب المفتاح). مرآة hasExplicitThemeChoice
 * — تُستخدم عند أي مزامنة إعدادات مستقبلية: اختيار الجهاز الصريح يسود.
 */
export function hasExplicitLocaleChoice(): boolean {
  try {
    return localStorage.getItem(LOCALE_STORAGE_KEY) != null
  } catch {
    return false
  }
}

let currentLocale: Locale = readStoredLocale()
const listeners = new Set<() => void>()

function emit() {
  for (const l of listeners) l()
}

export function subscribeLocale(cb: () => void): () => void {
  listeners.add(cb)
  return () => {
    listeners.delete(cb)
  }
}

export function getLocale(): Locale {
  return currentLocale
}

/** تطبيق اللغة على المستند: lang + dir على <html> (السبلاش والبوابات العامة خارج React أيضاً) */
export function applyLocale(locale: Locale) {
  if (typeof document === 'undefined') return
  document.documentElement.lang = locale
  document.documentElement.dir = dirFor(locale)
}

export function setLocale(next: Locale) {
  try {
    localStorage.setItem(LOCALE_STORAGE_KEY, next)
  } catch {
    // كتابة محظورة: اللغة تُطبَّق داخل الجلسة من الذاكرة ولا ينهار
    // المستدعي (نفس معالجة useTheme)
  }
  currentLocale = next
  applyLocale(next)
  emit()
}

// تطبيق أولي عند استيراد الوحدة (يصحّح أي انحراف بين المخزّن والمستند)
applyLocale(currentLocale)
