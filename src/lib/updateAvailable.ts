/**
 * إشارة «نسخة جديدة جاهزة» المشتركة (التحديث الذاتي للتطبيق المثبّت
 * — أمر المالك 2026-12-01): مخزن وحدوي صغير بنمط lib/staleClient —
 * يرفعه مراقب التحديث (lib/versionGuard — startUpdateWatcher) حين
 * يكتشف أثناء الجلسة أن بناء الخادم أحدث من البناء الجاري، فيعرض
 * مكوّن UpdateBanner شريط «في نسخة جديدة جاهزة — حدّث».
 *
 * مختلفة عن إشارة «عميل قديم» (staleClient) في الشدة والمصير:
 *  - هذه استباقية: بناء جديد وصل أثناء جلسة سليمة — الشريط قابل
 *    للتأجيل («لاحقًا»)، وإن تُرك يتطبق التحديث تلقائيًا عند أول
 *    فتح بارد تالٍ عبر حارس الإقلاع — فلا إلحاح ولا حبس.
 *  - «عميل قديم» حالة فشل شفاء عند الإقلاع — ألرت ثابت بلا إغلاق.
 * إن اجتمعت الحالتان يعرض الألرت الأقوى ويختفي الشريط (المكوّن
 * نفسه يتحقق من إشارة القدم).
 *
 * «تم التأجيل» (dismissed) لجلسة الصفحة فقط: إعادة تحميل كاملة
 * تعيد التقييم من الصفر.
 */

let available = false
let dismissed = false
const listeners = new Set<() => void>()

function notify(): void {
  for (const l of listeners) l()
}

/** رفع إشارة «نسخة جديدة جاهزة» (لا أثر عند التكرار) وإشعار المشتركين */
export function markUpdateAvailable(): void {
  if (available) return
  available = true
  notify()
}

/** تأجيل الشريط لبقية جلسة الصفحة — التحديث يبقى واجبًا عند أول فتح بارد */
export function dismissUpdateAvailable(): void {
  if (dismissed) return
  dismissed = true
  notify()
}

/** لقطة المخزن لـ useSyncExternalStore — مرجع ثابت (قيمة بدائية) */
export function getUpdateAvailableSnapshot(): boolean {
  return available
}

/** لقطة «تم التأجيل» لـ useSyncExternalStore */
export function getUpdateDismissedSnapshot(): boolean {
  return dismissed
}

export function subscribeUpdateAvailable(onChange: () => void): () => void {
  listeners.add(onChange)
  return () => {
    listeners.delete(onChange)
  }
}

/** تصفير صريح لدعم الاختبارات فقط — لا يُستدعى من كود الإنتاج أبداً */
export function resetUpdateAvailableForTests(): void {
  available = false
  dismissed = false
  notify()
}
