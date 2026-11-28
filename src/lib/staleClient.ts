/**
 * إشارة «عميل قديم» المشتركة (3A-903 — طبقة ألرت التحديث، مطلب
 * المالك 2026-11-26 20:06): مخزن وحدوي صغير بنمط useOfflineSync —
 * يُقرأ من مكوّن الألرت بـ useSyncExternalStore ويُغذّى من مصدرين
 * قائمين أصلاً بلا تكرار منطق:
 *  ١) حارس النسخة (lib/versionGuard): بناء الخادم مختلف وبقي مختلفاً
 *     بعد إعادة التحميل الشافية الواحدة — الشفاء الصامت لم يأخذ،
 *     فالكلمة الآن للمستخدم عبر الألرت.
 *  ٢) مترجم أخطاء المصادقة (features/auth/api): خطأ من فئة المفتاح
 *     القديم (isStaleClientError) — الخادم نفسه يقول إن النسخة أقدم
 *     من هجرة المفاتيح.
 * حالة «قديم» أحادية الاتجاه داخل الجلسة: لا تُصفَّر أبداً — الخروج
 * منها الوحيد هو إعادة تحميل كاملة تأتي بالبناء الجديد (عندها لا
 * تُرفع من الأساس)، فلا وميض ولا إخفاء ممكن.
 *
 * حالتان مرافقتان لجلسة الصفحة (MR-D34 — حلقة التحديث الحابسة):
 *  - «فشل التحديث القسري» (updateFailed): تُرفع من الحارس فقط حين
 *    يكون المستخدم قد ضغط «تحديث التطبيق» فعلاً لهذا البناء البعيد
 *    بعينه (علامة الجلسة في versionGuard) وبقي البناء مختلفاً بعدها
 *    — أي إن القشرة الجديدة غير قابلة للتحصيل الآن (انحراف نشر/كاش
 *    وسيط)، فعندها فقط يعرض الألرت مخرج «المتابعة بهذه النسخة» حتى
 *    لا يُحبَس مستخدم خارج تطبيق يعمل.
 *  - «تمت المتابعة» (dismissed): اختيار المستخدم للمخرج — يخفي
 *    الألرت لبقية جلسة الصفحة مهما تكرر رفع الإشارة، وإعادة التحميل
 *    الكاملة تعيد التقييم من الصفر (عندها يظهر المخرج فوراً ما دامت
 *    علامة المحاولة القسرية محفوظة في تخزين الجلسة).
 */

let stale = false
let updateFailed = false
let dismissed = false
const listeners = new Set<() => void>()

function notify(): void {
  for (const l of listeners) l()
}

/** رفع الإشارة (لا أثر عند تكرار الرفع) وإشعار المشتركين */
export function markStaleClient(): void {
  if (stale) return
  stale = true
  notify()
}

/** رفع «فشل التحديث القسري» — لا أثر عند التكرار */
export function markUpdateFailed(): void {
  if (updateFailed) return
  updateFailed = true
  notify()
}

/** اختيار المستخدم المتابعة بهذه النسخة — يخفي الألرت لجلسة الصفحة */
export function dismissStaleClient(): void {
  if (dismissed) return
  dismissed = true
  notify()
}

/** لقطة المخزن لـ useSyncExternalStore — مرجع ثابت (قيمة بدائية) */
export function getStaleClientSnapshot(): boolean {
  return stale
}

/** لقطة «فشل التحديث القسري» لـ useSyncExternalStore */
export function getUpdateFailedSnapshot(): boolean {
  return updateFailed
}

/** لقطة «تمت المتابعة» لـ useSyncExternalStore */
export function getStaleDismissedSnapshot(): boolean {
  return dismissed
}

export function subscribeStaleClient(onChange: () => void): () => void {
  listeners.add(onChange)
  return () => {
    listeners.delete(onChange)
  }
}

/** تصفير صريح لدعم الاختبارات فقط — لا يُستدعى من كود الإنتاج أبداً */
export function resetStaleClientForTests(): void {
  stale = false
  updateFailed = false
  dismissed = false
  notify()
}
