import { useEffect } from 'react'

/**
 * التعافي الذاتي عند الرجوع من الخلفية (MR-D70 — بند مالك 2026-12-01):
 * الرجوع للتطبيق بعد الخلفية (فتح واتساب من رابط wa.me مثلاً) كان
 * يطلع أحياناً شاشة «حصلت مشكلة غير متوقعة» أو تحميلاً معلّقاً لا
 * يفكّ إلا بتحديث يدوي. طبقتا إصلاح هنا:
 *
 * ١) حدّ الخطأ الجذري (ErrorBoundary) يعيد التحميل تلقائياً مرة
 *    واحدة عند أول انهيار — بحارس جلسة يمنع حلقات إعادة التحميل:
 *    انهيار ثانٍ خلال النافذة يبقى على البطاقة اليدوية كما هو.
 * ٢) حارس الرجوع (useResumeRecovery في قشرة التطبيق): بعد إخفاء
 *    طويل (≥ ٢٠ ثانية) والجهاز متصل، يختبر مسار تقديم التطبيق
 *    نفسه بطلب خفيف بلا كاش وبمهلة ١٢ ثانية — نجاحه = المسار حي
 *    فلا شيء يحدث؛ فشله/انتهاء مهلته = المسار معلّق فيُعاد التحميل
 *    مرة واحدة بحارس ٥ دقائق. بلا اتصال لا إعادة تحميل أبداً
 *    (التحميل المعلّق أوفلاين سلوك متوقع، والريلود لن يصلحه).
 */

const CRASH_KEY = 'app-crash-auto-reload-at'
const RESUME_KEY = 'app-resume-auto-reload-at'

/** نافذة حارس انهيار الحدّ: انهيار آخر خلالها لا يعيد التحميل */
export const CRASH_RELOAD_WINDOW_MS = 60_000
/** أقل إخفاء يستحق فحص الرجوع */
export const RESUME_HIDDEN_MIN_MS = 20_000
/** مهلة اختبار مسار التقديم عند الرجوع */
export const RESUME_PROBE_TIMEOUT_MS = 12_000
/** نافذة حارس إعادة تحميل الرجوع */
export const RESUME_RELOAD_WINDOW_MS = 5 * 60_000

function guardedReloadStamp(key: string, windowMs: number, now: number): boolean {
  try {
    const last = Number(sessionStorage.getItem(key) ?? 0)
    if (Number.isFinite(last) && now - last < windowMs) return false
    sessionStorage.setItem(key, String(now))
    return true
  } catch {
    // بلا تخزين جلسة (وضع مقيد): لا إعادة تحميل تلقائية أبداً —
    // الحارس نفسه هو حماية الحلقات، وغيابه يلغي الميزة لا يحرّرها
    return false
  }
}

/** هل يعيد حدّ الخطأ التحميل تلقائياً لهذا الانهيار؟ (يسجّل المحاولة) */
export function claimCrashAutoReload(now: number = Date.now()): boolean {
  return guardedReloadStamp(CRASH_KEY, CRASH_RELOAD_WINDOW_MS, now)
}

/** هل يعيد حارس الرجوع التحميل لهذا الرجوع الفاشل الفحص؟ (يسجّل المحاولة) */
export function claimResumeAutoReload(now: number = Date.now()): boolean {
  return guardedReloadStamp(RESUME_KEY, RESUME_RELOAD_WINDOW_MS, now)
}

/** اختبار مسار تقديم التطبيق: طلب خفيف لنفس الأصل بلا كاش وبمهلة. */
export async function probeAppShell(timeoutMs: number = RESUME_PROBE_TIMEOUT_MS): Promise<boolean> {
  const ctrl = new AbortController()
  const timer = setTimeout(() => ctrl.abort(), timeoutMs)
  try {
    const res = await fetch('/', { method: 'GET', cache: 'no-store', signal: ctrl.signal })
    return res.ok
  } catch {
    return false
  } finally {
    clearTimeout(timer)
  }
}

/**
 * حارس الرجوع من الخلفية — يُركَّب مرة واحدة في قشرة التطبيق.
 * لا يفعل شيئاً إلا عند: إخفاء ≥ الحد + رجوع + اتصال + فشل الفحص.
 */
export function useResumeRecovery(): void {
  useEffect(() => {
    let hiddenAt: number | null = null
    let probing = false

    const onVisibility = () => {
      if (document.visibilityState === 'hidden') {
        hiddenAt = Date.now()
        return
      }
      if (hiddenAt == null) return
      const hiddenFor = Date.now() - hiddenAt
      hiddenAt = null
      if (hiddenFor < RESUME_HIDDEN_MIN_MS) return
      if (typeof navigator !== 'undefined' && navigator.onLine === false) return
      if (probing) return
      probing = true
      void probeAppShell().then((ok) => {
        probing = false
        if (!ok && claimResumeAutoReload()) window.location.reload()
      })
    }

    document.addEventListener('visibilitychange', onVisibility)
    return () => document.removeEventListener('visibilitychange', onVisibility)
  }, [])
}
