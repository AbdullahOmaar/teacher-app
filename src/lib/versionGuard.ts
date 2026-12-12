/**
 * حارس النسخة (3A-903 — شفاء ذاتي للعملاء القدامى): نسخة مثبتة قديمة
 * قد تظل تخدم قشرة/حزمة ما قبل أي هجرة (عامل الخدمة الأول كان يرجع
 * للقشرة المخزنة عند أي فشل شبكة ويخدم الأصول Stale-While-Revalidate،
 * فتُبعث الحزمة القديمة كاملة في أي فتح متعثر). هذا الحارس يقارن ختم
 * بناء العميل الجاري (__BUILD_TIME__) بختم ما يخدمه الخادم فعلاً
 * (version.json يولّده البناء نفسه — انظر vite.config.ts)، وعند
 * الاختلاف يمسح كل الكاشات ويلغي تسجيل عمال الخدمة ويعيد التحميل
 * مرة واحدة فقط لكل زوج نسخ — فلا حلقة أبداً.
 *
 * حدوده الصادقة: عميل أقدم من هذا الحارس نفسه لا يحتويه، فلا يشفى
 * إلا يدوياً — ورسالة «نسختك قديمة» المصممة في translateAuthError
 * (features/auth/api) هي شبكة الأمان التي تشرح له الحل.
 *
 * طبقة الألرت (مطلب المالك 2026-11-26 20:06): إن بقي البناء مختلفاً
 * بعد إعادة التحميل الشافية الواحدة (الشفاء الصامت لم يأخذ)، يرفع
 * الحارس إشارة «عميل قديم» (lib/staleClient) فيعرض مكوّن UpdateAlert
 * ألرتاً ثابتاً بزر تحديث فعلي — لا خطأ خام ولا سكوت.
 *
 * إصلاح حلقة التحديث الحابسة (MR-D34 — لقطة المالك الحية 2026-11-28
 * 19:55): زر التحديث القديم كان يمسح الكاشات ويلغي التسجيل ثم يتنقل
 * لرابط كاسر للكاش فقط؛ فإذا بقيت القشرة المخدومة أقدم من
 * version.json (انحراف نشر أثناء تزامن الحواف، أو طبقة تخزين وسيطة
 * تخدم القشرة القديمة)، عاد الألرت بعد كل ضغطة بلا أي مخرج — حلقة
 * مقفولة تحبس مدرّساً حقيقياً خارج تطبيقه. الإصلاح بثلاث طبقات:
 *  ١) الزر يقود بروتوكول عامل الخدمة نفسه أولاً: update() ثم
 *     SKIP_WAITING لعامل منتظر ثم انتظار controllerchange قبل التنقل.
 *  ٢) عند تعذّر ذلك يبقى المسار النووي (مسح + إلغاء + تنقّل كاسر).
 *  ٣) كل ضغطة تُسجَّل في تخزين الجلسة مربوطة بالبناء البعيد؛ فإن عاد
 *     الحارس بعدها والبناء ما زال مختلفاً، رفع «فشل التحديث القسري»
 *     فيعرض الألرت مخرج «المتابعة بهذه النسخة» — الحارس يحمي من
 *     القدم، ولا يتحول أبداً إلى جدار.
 */
import { markStaleClient, markUpdateFailed } from './staleClient'

export type VersionAction = 'reload' | 'none'

/**
 * قرار الحارس النقي: إعادة تحميل شافية فقط عندما يوجد ختم بعيد
 * صالح ويختلف عن ختمنا ولم نعد التحميل لهذا الزوج من قبل.
 */
export function decideVersionAction(
  localBuild: string,
  remoteBuild: string | null | undefined,
  alreadyReloaded: boolean,
): VersionAction {
  if (alreadyReloaded) return 'none'
  if (!localBuild || !remoteBuild) return 'none'
  return remoteBuild !== localBuild ? 'reload' : 'none'
}

/** مفتاح علامة «أعدنا التحميل لهذا الزوج» — sessionStorage يعيش عبر إعادة التحميل داخل نفس جلسة التبويب فيمنع أي حلقة */
export const VERSION_RELOAD_MARK_KEY = 'mister.versionGuard.reloadedFor'

/** مفتاح علامة «جرّبنا التحديث القسري لهذا البناء البعيد» — sessionStorage لنفس سبب العلامة أعلاه */
export const VERSION_FORCE_MARK_KEY = 'mister.versionGuard.forceAttemptedFor'

/** معرّف زوج النسخ (محلي ← بعيد) الذي تُحفظ به علامة إعادة التحميل */
export function versionPairKey(localBuild: string, remoteBuild: string): string {
  return `${localBuild}->${remoteBuild}`
}

/**
 * جلب ختم البناء الذي يخدمه الخادم فعلاً (version.json بـ no-store
 * حتى لا يُقرأ ختم مخزن) — أي فشل يرجع null بلا أي أثر جانبي.
 */
export async function fetchRemoteBuildTime(): Promise<string | null> {
  try {
    const res = await fetch('/version.json', { cache: 'no-store' })
    if (!res.ok) return null
    const data: unknown = await res.json()
    const remoteRaw =
      typeof data === 'object' && data !== null
        ? (data as { buildTime?: unknown }).buildTime
        : undefined
    return typeof remoteRaw === 'string' ? remoteRaw : null
  } catch {
    return null
  }
}

/** تسجيل أن المستخدم ضغط «تحديث التطبيق» بينما البناء البعيد هو هذا */
export function markForceAttempted(remoteBuild: string): void {
  try {
    window.sessionStorage.setItem(VERSION_FORCE_MARK_KEY, remoteBuild)
  } catch {
    // تخزين جلسة غير متاح: بلا علامة يبقى سلوك ما قبل MR-D34 (لا مخرج) — لا كسر للإجراء
  }
}

/** هل سُجّلت محاولة تحديث قسرية لهذا البناء البعيد بعينه؟ */
export function wasForceAttemptedFor(remoteBuild: string): boolean {
  try {
    return window.sessionStorage.getItem(VERSION_FORCE_MARK_KEY) === remoteBuild
  } catch {
    return false
  }
}

/**
 * تشغيل الحارس عند بدء التطبيق (إنتاج فقط من المتصل في main.tsx).
 * فشل صامت موثّق: الجلب بـ no-store حتى لا يقرأ ختماً مخزناً؛ أي فشل
 * (شبكة/JSON/تخزين جلسة/مسح) يترك التطبيق كما هو تماماً — الحارس
 * تحسين شفاء اختياري، وكسر بدء التشغيل بسببه ممنوع، ورسالة النسخة
 * القديمة المصممة هي المسار عندها.
 */
export async function runVersionGuard(): Promise<void> {
  try {
    const remoteBuild = await fetchRemoteBuildTime()
    if (!remoteBuild) return
    const pair = versionPairKey(__BUILD_TIME__, remoteBuild)
    const alreadyReloaded =
      window.sessionStorage.getItem(VERSION_RELOAD_MARK_KEY) === pair
    if (decideVersionAction(__BUILD_TIME__, remoteBuild, alreadyReloaded) !== 'reload') {
      // بناء مختلف وبقينا عليه بعد إعادة التحميل الشافية لهذا الزوج:
      // الشفاء الصامت لم يأخذ — ارفع إشارة الألرت (مطلب المالك 20:06)
      if (remoteBuild !== __BUILD_TIME__ && alreadyReloaded) {
        markStaleClient()
        // وإن كان المستخدم قد ضغط التحديث القسري لهذا البناء البعيد
        // بعينه وبقي مختلفاً، فالقشرة الجديدة غير قابلة للتحصيل الآن:
        // ارفع «فشل التحديث» فيعرض الألرت مخرج المتابعة (MR-D34)
        if (wasForceAttemptedFor(remoteBuild)) markUpdateFailed()
      }
      return
    }
    // لا نقطع الكتابة: لو مؤشر المستخدم داخل حقل، نرفع الألرت بدل
    // إعادة التحميل الآن — والفحص القادم يعيد المحاولة.
    if (isTypingTarget()) {
      markStaleClient()
      return
    }
    // العلامة قبل إعادة التحميل حتماً — وإلا صارت الحلقة ممكنة
    window.sessionStorage.setItem(VERSION_RELOAD_MARK_KEY, pair)
    await purgeShellCaches()
    window.location.reload()
  } catch {
    // إسقاط صامت مقصود وموثّق أعلاه: لا إعادة محاولة ولا كسر تشغيل
  }
}

/** مسح كاشات القشرة كلها + إلغاء تسجيل عمال الخدمة كلهم — خطوة التهيئة المشتركة بين الشفاء الصامت وزر التحديث */
export async function purgeShellCaches(): Promise<void> {
  if ('caches' in window) {
    const keys = await caches.keys()
    await Promise.all(keys.map((k) => caches.delete(k)))
  }
  if ('serviceWorker' in navigator) {
    const registrations = await navigator.serviceWorker.getRegistrations()
    await Promise.all(registrations.map((r) => r.unregister()))
  }
}

/**
 * رابط إعادة التحميل كاسر الكاش: يضيف/يستبدل وسم `__v` بختم فريد فيبقى
 * أحدث طلب تنقّل خارج أي كاش HTTP وسيط، مع حفظ باقي الاستعلام والهاش.
 */
export function cacheBustedUrl(href: string, stamp: string): string {
  const url = new URL(href)
  url.searchParams.set('__v', stamp)
  return url.toString()
}

/** مهلة انتظار تفعيل عامل الخدمة الجديد قبل السقوط للمسار النووي */
const SW_ACTIVATION_TIMEOUT_MS = 4000

/** انتظار عامل يُثبَّت حتى يصل حالة «مُثبَّت» (منتظر) — null عند الفشل/المهلة */
function waitForInstalledWorker(
  installing: ServiceWorker,
  timeoutMs: number,
): Promise<ServiceWorker | null> {
  return new Promise((resolve) => {
    const timer = setTimeout(() => resolve(null), timeoutMs)
    installing.addEventListener('statechange', () => {
      if (installing.state === 'installed') {
        clearTimeout(timer)
        resolve(installing)
      } else if (installing.state === 'redundant') {
        clearTimeout(timer)
        resolve(null)
      }
    })
  })
}

/** انتظار حدث controllerchange مرة واحدة — false عند انقضاء المهلة */
function waitForControllerChange(timeoutMs: number): Promise<boolean> {
  return new Promise((resolve) => {
    let timer: ReturnType<typeof setTimeout>
    const onChange = () => {
      clearTimeout(timer)
      resolve(true)
    }
    timer = setTimeout(() => {
      navigator.serviceWorker.removeEventListener('controllerchange', onChange)
      resolve(false)
    }, timeoutMs)
    navigator.serviceWorker.addEventListener('controllerchange', onChange, { once: true })
  })
}

/**
 * مسار عامل الخدمة الصحيح في زر التحديث (MR-D34): فحص تحديث صريح
 * (update)، فإن وُجد عامل منتظر (أو قيد التثبيت) أرسلنا له
 * SKIP_WAITING وانتظرنا controllerchange — فيحل العامل الجديد فعلياً
 * قبل أي تنقّل. يرجع false عند: لا عامل خدمة/لا تسجيل/لا عامل جديد/
 * فشل أو مهلة — فيسقط الزر للمسار النووي.
 */
export async function tryActivateWaitingServiceWorker(
  timeoutMs: number = SW_ACTIVATION_TIMEOUT_MS,
): Promise<boolean> {
  if (!('serviceWorker' in navigator)) return false
  try {
    const registration = await navigator.serviceWorker.getRegistration()
    if (!registration) return false
    await registration.update()
    let waiting = registration.waiting
    if (!waiting && registration.installing) {
      waiting = await waitForInstalledWorker(registration.installing, timeoutMs)
    }
    if (!waiting) return false
    const changed = waitForControllerChange(timeoutMs)
    waiting.postMessage({ type: 'SKIP_WAITING' })
    return await changed
  } catch {
    return false
  }
}

/**
 * إجراء زر «تحديث التطبيق» في ألرت النسخة القديمة (3A-903 + MR-D34):
 * بضغطة واحدة —
 *  ٠) تسجيل المحاولة مربوطة بالبناء البعيد الحالي (حتى يعرف الحارس
 *     عند عودته أن القسري جُرّب لهذا البناء بعينه فيعرض المخرج).
 *  ١) مسار عامل الخدمة الصحيح: update + SKIP_WAITING +
 *     controllerchange، ثم تنقّل كاسر للكاش على البناء الجديد.
 *  ٢) عند تعذّره: المسار النووي — مسح الكاشات وإلغاء تسجيل عمال
 *     الخدمة ثم التنقّل الكاسر، فلا يبقى بين المستخدم وأحدث بناء
 *     أي طبقة تخزين.
 * التنقّل قابل للحقن لاختبار الإجراء بلا تنقّل فعلي.
 */
export async function forceClientUpdate(
  navigate: (url: string) => void = (url) => window.location.replace(url),
): Promise<void> {
  const remoteBuild = await fetchRemoteBuildTime()
  if (remoteBuild) markForceAttempted(remoteBuild)
  if (await tryActivateWaitingServiceWorker()) {
    navigate(cacheBustedUrl(window.location.href, String(Date.now())))
    return
  }
  await purgeShellCaches()
  navigate(cacheBustedUrl(window.location.href, String(Date.now())))
}

/**
 * تحديث عامل الخدمة في الخلفية (التحديث الذاتي الصامت — قرار
 * المالك 2026-12-01 ~14:13): يطلب من المتصفح فحص نص العامل
 * وتنزيل أي نسخة جديدة (registration.update) — فتُثبَّت النسخة
 * الجديدة في الخلفية (تخزين القشرة عند التثبيت) وتُفعَّل عند
 * الفتح البارد التالي، والجلسة الجارية لا تُلمس أبدًا: لا إعادة
 * تحميل ولا أي واجهة مستخدم — المستخدم يفتح فيجد الجديد جاهزًا.
 * كشف الإقلاع نفسه (version.json) مسؤولية حارس النسخة أعلاه —
 * صامت أيضًا (شفاء داخل الإقلاع). يرجع true إن وُجد تسجيل
 * وطُلب تحديثه. فشل صامت كليًا كعادة هذا الملف.
 */
export async function refreshServiceWorker(): Promise<boolean> {
  try {
    if (!('serviceWorker' in navigator)) return false
    const registration = await navigator.serviceWorker.getRegistration()
    if (!registration) return false
    await registration.update()
    return true
  } catch {
    return false
  }
}

/** فترة فحص التحديث أثناء الجلسة (2026-12-12: خمس دقائق بدل ساعة —
 * المالك: إصلاح منشور لازم يوصل للمدرس اللي فاتح التطبيق، مش يستنى ساعة) */
export const UPDATE_CHECK_INTERVAL_MS = 5 * 60 * 1000

/**
 * مراقب التحديث الصامت أثناء الجلسة (يُستدعى من main.tsx في
 * الإنتاج فقط): تنزيل خلفي لعامل خدمة جديد كل ساعة + عند عودة
 * التبويب/التطبيق للواجهة — النسخ المثبتة تُستأنف من الخلفية
 * أكثر مما تُفتح باردة، فنشرٌ أثناء الغياب يُنزَّل عند أول عودة
 * ويُفعَّل عند الفتح البارد التالي. لا واجهة ولا إعادة تحميل
 * أثناء الجلسة أبدًا (قرار المالك ~14:13). يرجع دالة إيقاف
 * (للاختبارات والتنظيف).
 */
export function startUpdateWatcher(
  intervalMs: number = UPDATE_CHECK_INTERVAL_MS,
): () => void {
  const timer = setInterval(() => {
    // 2026-12-12: الفحص الدوري يشمل حارس النسخة نفسه، لا تحديث العامل
    // وحده — وإلا بقي التاب المفتوح على بناء قديم لساعات (شهادة وكيل
    // الفحص: تاب عمره ٤ ساعات والنطاق يخدم بناء أحدث).
    void refreshServiceWorker().catch(() => {})
    void runVersionGuard()
  }, intervalMs)
  const onVisibility = () => {
    if (document.visibilityState !== 'visible') return
    // تحديث العامل ثم حارس النسخة: عميل فضل مفتوحاً عبر نشر لا يكفيه
    // تحديث العامل — الحارس هو ما يعيد التحميل مرة واحدة على البناء
    // الجديد (وإلا بقي يخدم قشرة قديمة حتى أول تنقّل يدوي)
    // مستقلّان عن بعض: حارس النسخة لا يجوز أن يتوقف على نجاح تحديث
    // العامل (فشل أو تعليق navigator.serviceWorker.ready كان يمنعه)
    void refreshServiceWorker().catch(() => {})
    void runVersionGuard()
  }
  document.addEventListener('visibilitychange', onVisibility)
  return () => {
    clearInterval(timer)
    document.removeEventListener('visibilitychange', onVisibility)
  }
}

/** هل المؤشر داخل حقل كتابة؟ (نحمي إدخال الدرجة/الاسم من إعادة تحميل تقطعه) */
export function isTypingTarget(doc?: Document): boolean {
  const d = doc ?? (typeof document !== 'undefined' ? document : null)
  if (!d) return false
  const el = d.activeElement as HTMLElement | null
  if (!el) return false
  const tag = el.tagName
  if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return true
  return el.isContentEditable === true
}
