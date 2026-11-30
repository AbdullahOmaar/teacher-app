import { useCallback, useSyncExternalStore } from 'react'
import {
  getLocale,
  setLocale as setStoredLocale,
  subscribeLocale,
  type Locale,
} from '../i18n/locale'

export type { Locale }

/**
 * إدارة لغة العرض (MR-D65): عربي/إنجليزي — مرآة useTheme في الشكل.
 *
 * التبديل يعيد تحميل التطبيق كاملاً بعد الحفظ والتطبيق، بقرار واعٍ:
 * ثوابت نصية على مستوى الوحدات (TITLES وTABS في AppShell،
 * THEME_MODES/REMINDER_OPTIONS في الإعدادات…) مبنية بـ t() عند
 * استيراد وحداتها، فإعادة التصيير وحدها لا تصل إليها وتبقى بلغة
 * الإقلاع. إعادة التحميل تبني كل شيء بالقاموس الجديد من أول رسم
 * (وسكربت تهيئة index.html يضبط lang/dir قبل الرسم)، فلا سلسلة
 * واحدة بلغة سابقة في أي سطح — وهو نمط تبديل اللغة الشائع.
 */
export function useLocale() {
  const locale = useSyncExternalStore(subscribeLocale, getLocale, getLocale)

  const setLocale = useCallback((next: Locale) => {
    if (next === getLocale()) return
    setStoredLocale(next)
    window.location.reload()
  }, [])

  /** تبديل سريع عربي↔إنجليزي من الشريط العلوي (بجانب تبديل المظهر) */
  const toggle = useCallback(() => {
    setLocale(getLocale() === 'ar' ? 'en' : 'ar')
  }, [setLocale])

  return { locale, setLocale, toggle }
}
