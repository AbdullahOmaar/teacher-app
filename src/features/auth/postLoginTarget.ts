/**
 * وجهة ما بعد تسجيل الدخول (3A-949 بند 6 — قرار المالك: «تسجيل
 * الدخول يفتح على الهوم دايمًا، مش آخر صفحة كان واقف فيها»).
 *
 * القاعدة: الهبوط الافتراضي بعد أي دخول هو الرئيسية `/` — حتى لو
 * حفظ الحارس مساراً مطلوباً (`from`). الاستثناء الوحيد: دخول
 * التطبيق من رابط عميق خارجي (إشعار Push يُفتح على مسار بعينه،
 * أو رابط مباشر) — الحارس يعلّم هذه الحالة بـ `deepLink: true`
 * (فتح بارد للتطبيق على المسار = تنقّل POP الأول)، فيُحترم
 * المسار المطلوب حتى لا تنكسر روابط الإشعارات والبوابات.
 * تنقّل داخلي (PUSH) أوصل للحارس — كجلسة منتهية أثناء التصفح —
 * لا يحمل العلم، فيهبط الدخول على الرئيسية كما طلب المالك.
 *
 * الحارس الآخر (RequirePlatformAdmin) ينتج الحالة بنفس العقد.
 */
export function postLoginTarget(state: unknown): string {
  const s = (state ?? null) as { from?: unknown; deepLink?: unknown } | null
  const from = typeof s?.from === 'string' ? s.from : null
  if (
    s?.deepLink === true &&
    from !== null &&
    from.startsWith('/') &&
    !from.startsWith('//') &&
    from !== '/login'
  ) {
    return from
  }
  return '/'
}
