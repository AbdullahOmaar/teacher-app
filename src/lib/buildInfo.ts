import { t } from '../i18n'

/**
 * سطر ختم الإصدار الموحّد (قاعدة المالك 2026-11-25): «الإصدار X — نُشر
 * [التاريخ والوقت]» مبني من بيانات البناء نفسه — رقم الإصدار من
 * package.json ووقت البناء محقونان عبر define في vite.config.ts
 * (__APP_VERSION__ / __BUILD_TIME__). لا قيمة مكتوبة يدوياً في أي موضع
 * عرض: السبلاش وقسم «حول التطبيق» في الإعدادات بس يمرّا من هنا —
 * قرار المالك 2026-12-02 حصَر السطر فيهما وأزاله من كل الشاشات
 * الأخرى (كان في قشرة التطبيق وفوتر الدخول ولوحة الأدمن قبل كده).
 */

/**
 * تنسيق لحظة البناء (ISO) بتوقيت Africa/Cairo حصراً: لحظة النشر واقعة
 * واحدة، وعرضها بتوقيت جهاز القارئ كان سيُظهر أوقاتاً مختلفة لنفس
 * النشر. الصيغة هي نفس صيغة formatDateTimeAr المعتمدة في التطبيق
 * (ar-EG — تاريخ متوسط + وقت قصير) مع تثبيت المنطقة الزمنية.
 * عند قيمة غير صالحة يُعاد النص كما هو (سلوك formatDateTimeAr نفسه).
 */
export function formatBuildTime(buildTimeIso: string): string {
  const d = new Date(buildTimeIso)
  if (Number.isNaN(d.getTime())) return buildTimeIso
  return new Intl.DateTimeFormat('ar-EG', {
    dateStyle: 'medium',
    timeStyle: 'short',
    timeZone: 'Africa/Cairo',
  }).format(d)
}

/** بناء سطر الختم من قيم صريحة — قابلة للاختبار بلا ثوابت بناء */
export function buildVersionLine(version: string, buildTimeIso: string): string {
  return t('common.versionStamp', {
    version,
    publishedAt: formatBuildTime(buildTimeIso),
  })
}

/** سطر ختم هذا البناء الجاري — المصدر الوحيد لكل مواضع العرض */
export function versionStampLine(): string {
  return buildVersionLine(__APP_VERSION__, __BUILD_TIME__)
}

/**
 * هل يظهر سطر الإصدار في السبلاش؟ (طلب المالك 2026-12-12): ممنوع
 * يظهر وقت النشر على البرودكشن. يُبقى على الديمو والمعاينة والمحلي
 * لأنه مفيد للتشخيص هناك.
 */
const PRODUCTION_HOSTS = ['mister-app.pages.dev']

export function showVersionStamp(host?: string): boolean {
  const h =
    host ?? (typeof window !== 'undefined' ? window.location.hostname : '')
  return !PRODUCTION_HOSTS.includes(h)
}

// build marker for the SW auto-update proof (2026-12-12)
