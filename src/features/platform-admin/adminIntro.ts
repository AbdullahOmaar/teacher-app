// ===========================================================================
// كارت «أول زيارة» في منطقة الأدمن (التصميم أ — قرار المالك 2026-12-12):
// شرح اللوحة بقى كارتاً قابلاً للإغلاق داخل المحتوى بدل سطرين في الترويسة.
// الإغلاق تفضيل جهاز (زي الثيم) يُحفظ في التخزين المحلي فيرجع الشرح من
// زر المعلومات (ⓘ) في البار دائماً، ولا يعود الكارت بعد أول إغلاق.
// ===========================================================================

export const ADMIN_INTRO_KEY = 'teacher-app-admin-intro-dismissed-v1'

function storage(): Storage | null {
  try {
    return typeof localStorage === 'undefined' ? null : localStorage
  } catch {
    // التخزين المحلي محجوب (وضع خاص/سياسة متصفح) — نعمل بلا حفظ
    return null
  }
}

/** هل أغلق الأدمن كارت الشرح على هذا الجهاز؟ */
export function isAdminIntroDismissed(): boolean {
  return storage()?.getItem(ADMIN_INTRO_KEY) === '1'
}

/** تثبيت الإغلاق — فشل الكتابة (حصة ممتلئة/حجب) لا يكسر الصفحة */
export function dismissAdminIntro(): void {
  try {
    storage()?.setItem(ADMIN_INTRO_KEY, '1')
  } catch {
    // الهدف تفضيل عرض فقط؛ الكارت يُخفى في الجلسة الحالية على أي حال
  }
}
