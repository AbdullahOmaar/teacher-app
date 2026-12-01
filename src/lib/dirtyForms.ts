/**
 * سجلّ النماذج المعدّلة (حماية التحديث — التحديث الذاتي للتطبيق
 * المثبّت — أمر المالك 2026-12-01: «ممنوع إعادة تحميل في نص تعديل
 * نموذج»).
 *
 * أي نموذج مفتوح فيه تعديلات لم تُحفظ يسجّل نفسه هنا عبر خاصية
 * dirty في مكوّن Sheet، فيسأل شريط التحديث قبل إعادة التحميل من
 * ضغطة «حدّث»: إن وُجد تعديل مفتوح يتحول الشريط لتأكيد صريح
 * («عندك تعديلات لم تُحفظ — حدّث على أي حال؟») بدل التنفيذ
 * الفوري — فلا ضغطة عابرة تدمّر إدخالًا جاريًا.
 *
 * المسارات التلقائية لا تحتاج هذا السجل أصلًا: مراقب التحديث لا
 * يعيد التحميل أثناء الجلسة أبدًا (يرفع الشريط فقط)، وحارس
 * الإقلاع يعمل قبل أي تعديل. السجل يحمي مسار الضغطة الواعية.
 */
import { useEffect } from 'react'

const dirtyFormIds = new Set<string>()

/** تسجيل نموذج فيه تعديلات غير محفوظة */
export function registerDirtyForm(id: string): void {
  dirtyFormIds.add(id)
}

/** إلغاء تسجيل نموذج (حُفظ أو أُغلق أو لم يعد معدّلًا) */
export function unregisterDirtyForm(id: string): void {
  dirtyFormIds.delete(id)
}

/** هل يوجد أي نموذج مفتوح بتعديلات غير محفوظة الآن؟ */
export function hasDirtyForms(): boolean {
  return dirtyFormIds.size > 0
}

/**
 * خطاف التسجيل: يسجّل النموذج كمعدّل ما دامت القيمة true ويزيله
 * عند زوال التعديل أو التفكيك. يستدعيه مكوّن Sheet من خاصيته
 * dirty فتتصل النماذج بالسجل بسطر واحد عند الاستخدام.
 */
export function useDirtyForm(id: string, dirty: boolean): void {
  useEffect(() => {
    if (!dirty) return
    registerDirtyForm(id)
    return () => unregisterDirtyForm(id)
  }, [id, dirty])
}

/** تصفير صريح لدعم الاختبارات فقط — لا يُستدعى من كود الإنتاج أبداً */
export function resetDirtyFormsForTests(): void {
  dirtyFormIds.clear()
}
