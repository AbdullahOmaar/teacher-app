import {
  clearLoginThrottle,
  getLoginThrottle,
  saveLoginFailure,
  throttleWaitSeconds,
} from '../../lib/loginThrottle'

/**
 * منطق تدفق الدخول/التسجيل برقم الهاتف عبر SMS النقي (بند المالك
 * 10 — 2026-12-02): تشكيل الكود + خنق محاولات التحقق في العميل.
 * النداءات الشبكية نفسها في api.ts (requestPhoneSmsOtp /
 * verifyPhoneSmsOtp) والمكوّن في PhoneSmsAuth.tsx.
 *
 * الخنق: مرآة نمط F2 للدخول بالبريد (lib/loginThrottle) حرفياً —
 * نفس التخزين والسياسة التصاعدية (أول فشلين بلا انتظار، ثم قفل
 * 15ث → 30ث → … بسقف 240ث، ونسيان بعد 24 ساعة)، لكن المفتاح هو
 * الرقم بصيغة E.164 بدل البريد: تخمين كود من 6 أرقام من الواجهة
 * نفسها يصير مكلفاً تصاعدياً على نفس الجهاز، فوق حدود GoTrue
 * الخادمية لمحاولات التحقق. النجاح يصفّر العدّاد.
 */

interface StorageLike {
  getItem(key: string): string | null
  setItem(key: string, value: string): void
  removeItem(key: string): void
}

/** كود تحقق مكتمل الشكل: 6 أرقام لاتينية بعد القصّ */
export function isCompleteOtpCode(code: string): boolean {
  return /^\d{6}$/.test(code.trim())
}

/** الثواني المتبقية من قفل التحقق لهذا الرقم (0 = غير مقفل) */
export function phoneVerifyWaitSeconds(
  storage: StorageLike,
  phoneE164: string,
  now: number,
): number {
  return throttleWaitSeconds(getLoginThrottle(storage, phoneE164, now), now)
}

/** تسجيل محاولة تحقق فاشلة للرقم → ثواني القفل الجديدة (0 = لا قفل بعد) */
export function recordPhoneVerifyFailure(
  storage: StorageLike,
  phoneE164: string,
  now: number,
): number {
  const next = saveLoginFailure(storage, phoneE164, now)
  return throttleWaitSeconds(next, now)
}

/** نجاح التحقق يصفّر عدّاد الرقم نهائياً */
export function clearPhoneVerifyFailures(
  storage: StorageLike,
  phoneE164: string,
): void {
  clearLoginThrottle(storage, phoneE164)
}
