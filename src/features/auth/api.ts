import { authSettingsTarget, db } from '../../lib/supabase'
import { markStaleClient } from '../../lib/staleClient'
import { handleCandidates, isAvailableReason, normalizeHandleInput } from '../../lib/handle'
import { isSafeImageUrl } from '../../lib/imageUrl'
import type { HandleAvailabilityReason } from '../../lib/handle'
import {
  toLatinDigits,
  validateEgyptianMobile,
} from '../../lib/phone'
import { t } from '../../i18n'
import type { Tables, TeacherMemberRow, TeacherRow, TeacherSettingsRow } from '../../types/database'
import { logActivity } from '../activity/api'

/**
 * هل رسالة الخادم من فئة «عميل قديم»؟ (3A-903): رفض بسبب مفتاح API —
 * مفتاح تراثي معطّل (صيغة GoTrue عند تعطيل المفاتيح القديمة:
 * «Legacy API keys are disabled»)، أو مفتاح غير صالح/ملغي، أو غياب
 * المفتاح من الطلب أصلاً. كلها تعني شيئاً واحداً للمستخدم: النسخة
 * التي بين يديه أقدم من هجرة المفاتيح، وحلّها التحديث لا إعادة المحاولة.
 */
export function isStaleClientError(message: string): boolean {
  const m = message.toLowerCase()
  if (m.includes('legacy api keys')) return true
  if (m.includes('no api key found')) return true
  const mentionsKey = m.includes('api key') || m.includes('apikey')
  const rejected = m.includes('invalid') || m.includes('disabled') || m.includes('revoked')
  return mentionsKey && rejected
}

/** ترجمة أخطاء Supabase Auth الشائعة لرسائل عربية واضحة */
export function translateAuthError(message: string): string {
  const m = message.toLowerCase()
  // فئة «عميل قديم» أولاً (3A-903 — تصعيد المالك 2026-11-26 ~18:27):
  // الخادم يرد بنص إنجليزي خام، وقاعدة المالك (18:06) أن لا نص خام
  // يصل للمستخدم أبداً — الرسالة المصممة تسمّي المشكلة وحلّها.
  // وطبقة الألرت (مطلب المالك 20:06): نفس الكشف يرفع إشارة «عميل
  // قديم» المشتركة فيظهر ألرت التحديث الثابت فوق الرسالة المضمّنة.
  if (isStaleClientError(m)) {
    markStaleClient()
    return `${t('auth.errStaleVersion')} ${t('auth.errStaleVersionHint')}`
  }
  // حساب محذوف ناعماً (0075 — F1): GoTrue يرفض دخول المحظور بـ
  // banned_until برسالة «User is banned» — تُترجم لرسالة الحذف
  // المصممة بدل أي نص خام (قاعدة المالك 18:06 + F6).
  if (m.includes('banned')) return t('auth.errAccountDeleted')
  // مزوّد OAuth غير مفعّل على المشروع (3A-931): GoTrue يرفض بـ
  // «Unsupported provider: provider is not enabled» قبل أي تحويل —
  // رسالة مصممة تقول للمستخدم إن الدخول بجوجل لم يُفعَّل بعد وإن
  // الإيميل طريقه الشغال، لا نص خام ولا طريق مسدود.
  if (m.includes('provider is not enabled') || m.includes('unsupported provider'))
    return t('auth.errGoogleNotEnabled')
  if (m.includes('invalid login credentials')) return t('auth.authApiInvalidCredentials')
  if (m.includes('already registered') || m.includes('already exists'))
    return t('auth.authApiAlreadyRegistered')
  if (m.includes('email not confirmed'))
    return t('auth.errEmailNotConfirmed')
  // أخطاء مسار الهاتف/OTP (P5-3): صيغة الرقم، فشل الإرسال عبر الـ Hook،
  // وكود منتهٍ أو غير صحيح عند التحقق
  if (m.includes('invalid phone number') || m.includes('phone number format'))
    return t('auth.errInvalidPhone')
  if (m.includes('expired or is invalid')) return t('auth.errOtpInvalid')
  if (m.includes('token has expired') || m.includes('otp expired'))
    return t('auth.errOtpExpired')
  if (m.includes('sending') && m.includes('sms')) return t('auth.errOtpSendFailed')
  // رقم غير مربوط بأي حساب (shouldCreateUser=false في نموذج 0026):
  // لا حسابات تُنشأ من مسار الهاتف إطلاقاً
  if (m.includes('signups not allowed')) return t('auth.errPhoneNotLinked')
  if (m.includes('password should be at least')) return t('auth.passwordTooShort')
  if (m.includes('for security purposes'))
    return t('auth.authApiSecurityWait') // حد تكرار البريد (60 ثانية)
  if (m.includes('weak password') || m.includes('password is too weak'))
    return t('auth.authApiWeakPassword')
  // كلمة جديدة مطابقة للحالية (MR-D84 — بلاغ مالك حي 2026-12-03):
  // ‏updateUser يرفضها GoTrue بـ 422 ‏error_code=same_password
  // («New password should be different from the old password» —
  // مُتحقق حياً على مشروع الديمو بجلسة الحساب التجريبي نفسه)؛
  // بلا هذا الربط سقط الرفض في العام «حصل خطأ غير متوقع» فبدا
  // الحفظ مكسوراً وهو رفض مفهوم له رسالته المصممة.
  if (m.includes('should be different from the old password'))
    return t('auth.authApiSamePassword')
  // فئات أحرف مطلوبة من إعداد المشروع (تحقق GoTrue عند تعيين أي
  // كلمة): رسالته «Password should contain at least one character
  // of each: …» — من عائلة الضعف نفسها فتأخذ رسالتها المصممة.
  if (m.includes('password should contain')) return t('auth.authApiWeakPassword')
  if (m.includes('invalid email') || m.includes('unable to validate email'))
    return t('auth.authApiInvalidEmail')
  if (m.includes('rate limit') || m.includes('too many requests'))
    return t('auth.authApiRateLimited')
  // جلسة استعادة غائبة/منتهية عند الحفظ (MR-D84): ‏updateUser بلا
  // جلسة حية يرفضه العميل بـ «Auth session missing!» وجلسة محذوفة
  // خادمياً بـ «Session not found» — على مسار إعادة التعيين معناهما
  // واحد: جلسة الاسترداد لم تعد صالحة، فيأخذان رسالة الرابط المصممة
  // الجاهزة بدل السقوط في العام.
  if (m.includes('auth session missing') || m.includes('session not found'))
    return t('auth.resetLinkInvalid')
  if (m.includes('network') || m.includes('fetch'))
    return t('auth.authApiNetworkError')
  // احتياطي آمن (قاعدة المالك 2026-11-26 ~18:06 + 3A-903): خطأ غير
  // معروف يرجع لرسالة عامة مهذبة — نص الخادم الخام لا يصل للمستخدم
  // أبداً، أياً كانت صيغته.
  return t('auth.authApiUnexpected')
}

/** ترجمة أخطاء قاعدة البيانات (قيود/RLS) لرسائل عربية */
export function translateDbError(error: { code?: string; message?: string }): string {
  const code = error.code ?? ''
  const msg = error.message ?? ''
  if (code === '23505') return t('auth.authApiDbDuplicate')
  if (code === '23503')
    return t('auth.authApiDbMissingRelated')
  if (code === '42501' || msg.toLowerCase().includes('row-level security'))
    return t('auth.authApiDbForbidden')
  // حدّ الفريق (تريجر 0064 — T21): الرسالة الخام لا تظهر أبداً.
  if (msg.includes('limit_reached:max_team_members'))
    return t('auth.authApiTeamLimitReached')
  // نفس قاعدة عدم النص الخام (3A-903): كود/رسالة غير معروفين يرجعان
  // للعام المهذب — رسالة PostgREST الخام لا تظهر للمستخدم أبداً.
  return t('auth.authApiDbUnexpected')
}

// ---------------------------------------------------------------------------
// Supabase Auth — بريد + كلمة مرور
// ---------------------------------------------------------------------------

export interface SignUpInput {
  email: string
  password: string
  displayName: string
  phone?: string
  /**
   * توكن CAPTCHA اختياري (F5 — lib/captcha): يُمرَّر لـ Supabase Auth
   * كما هو عندما تكون الحماية مفعّلة في بيئة البناء؛ غيابه = السلوك
   * الحالي حرفياً (الحماية مطفأة افتراضياً — انظر docs/SECURITY-F1-F6.md).
   */
  captchaToken?: string
}

export interface SignUpResult {
  /** true إن وُجدت جلسة فوراً (تأكيد البريد غير مطلوب) */
  hasSession: boolean
  userId: string | null
}

export async function signUpWithEmail(input: SignUpInput): Promise<SignUpResult> {
  const { data, error } = await db().auth.signUp({
    email: input.email.trim(),
    password: input.password,
    options: {
      // رابط التأكيد يرجع لصفحة الدخول في نفس الأصل (ضمن uri_allow_list).
      // القالب الحي اليوم رابط فقط، فالمعامل ده هو المسار الفعلي؛ ولو
      // القالب بقى فيه كود ({{ .Token }}) يفضل شغّال زي ما هو
      emailRedirectTo: `${window.location.origin}/login`,
      data: {
        display_name: input.displayName.trim(),
        phone: input.phone?.trim() || null,
      },
      // F5: لا يُرسَل المفتاح أصلاً عندما لا يوجد توكن — عقد Supabase
      // يرفض captchaToken فارغاً، والحماية المطفأة تعني غيابه التام.
      ...(input.captchaToken ? { captchaToken: input.captchaToken } : {}),
    },
  })
  if (error) throw new Error(translateAuthError(error.message))
  // Supabase يرجع مستخدماً بلا جلسة عند تفعيل تأكيد البريد،
  // ويرجع identities فارغة عند تكرار بريد مسجل أصلاً
  if (data.user && (data.user.identities?.length ?? 0) === 0) {
    throw new Error(t('auth.authApiAlreadyRegistered'))
  }
  return { hasSession: Boolean(data.session), userId: data.user?.id ?? null }
}

/**
 * دخول بالبريد وكلمة المرور. توكن CAPTCHA اختياري (F5 — lib/captcha):
 * عند تفعيل الحماية في اللوحة يرفض الخادم أي دخول بلا توكن، فيُمرَّر
 * كما هو عندما يكون موجوداً. غيابه = السلوك الحالي حرفياً.
 */
export async function signInWithEmail(
  email: string,
  password: string,
  captchaToken?: string,
): Promise<void> {
  // حارس محاولات الدخول (0170 — طلب مالك 2026-12-18): ٥ محاولات فاشلة
  // لكل حساب و٢٠ لكل IP في ١٥ دقيقة. الفحص قبل المحاولة، والتسجيل بعدها.
  // لو الدالة مش موجودة (قاعدة قديمة) أو فشل النداء، الدخول بيكمل زي ما هو:
  // الحارس مايستخدمش كحاجز يمنع دخول مشروع لسه مطبّقش الميجريشن.
  const guard = await loginGuardCheck(email)
  if (guard && guard.allowed === false) {
    throw new LoginRateLimitError(guard.retry_after_seconds ?? 900)
  }
  const { error } = await db().auth.signInWithPassword({
    email: email.trim(),
    password,
    ...(captchaToken ? { options: { captchaToken } } : {}),
  })
  await loginGuardRecord(email, !error)
  if (error) throw new Error(translateAuthError(error.message))
}

type LoginGuardState = { allowed: boolean; retry_after_seconds?: number }

/** فحص حارس المحاولات — null يعني «مش متاح» فيكمل الدخول عادي */
async function loginGuardCheck(email: string): Promise<LoginGuardState | null> {
  try {
    const { data, error } = await db().rpc('login_guard_check', { p_email: email.trim() })
    if (error) return null
    const row = Array.isArray(data) ? data[0] : data
    if (!row || typeof row !== 'object') return null
    const allowed = (row as { allowed?: unknown }).allowed
    if (typeof allowed !== 'boolean') return null
    const retry = (row as { retry_after_seconds?: unknown }).retry_after_seconds
    return { allowed, retry_after_seconds: typeof retry === 'number' ? retry : undefined }
  } catch {
    return null
  }
}

/** تسجيل نتيجة المحاولة — فشل التسجيل مايوقفش الدخول */
async function loginGuardRecord(email: string, ok: boolean): Promise<void> {
  try {
    await db().rpc('login_guard_record', { p_email: email.trim(), p_ok: ok })
  } catch {
    /* الحارس مساعد مش حاجز */
  }
}

/** خطأ «محاولات كتير» من حارس الدخول — بيحمل الثواني الباقية */
export class LoginRateLimitError extends Error {
  readonly retryAfterSeconds: number
  constructor(retryAfterSeconds: number) {
    super('too_many_login_attempts')
    this.name = 'LoginRateLimitError'
    this.retryAfterSeconds = retryAfterSeconds
  }
}

/**
 * إعادة إرسال رسالة تأكيد البريد (SEC-1 — مسار إغلاق autoconfirm):
 * لازمة بعد تفعيل تأكيد البريد حتى لا يعلق مستخدم لم تصله الرسالة.
 * حد الإرسال من الخادم: رسالة كل 60 ثانية وحد إرسال البريد العام.
 */
export async function resendConfirmation(email: string): Promise<void> {
  const { error } = await db().auth.resend({
    type: 'signup',
    email: email.trim(),
    options: { emailRedirectTo: `${window.location.origin}/login` },
  })
  if (error) throw new Error(translateAuthError(error.message))
}

/**
 * طلب استعادة كلمة المرور (SEC-5 جزئي — لم يكن موجوداً أصلاً):
 * يرسل إيميل استعادة. القالب الحي على المشروع رابط فقط (إنجليزي،
 * بلا كود) لأن تعديل القوالب مقفول لحد تركيب SMTP خارجي؛ فالمستخدم
 * يفتح الرابط أو يلصقه في /reset-password فتنشئ جلسة الاستعادة.
 * ولو القالب بقى فيه {{ .Token }}، نفس النداء يوصّل كوداً يُتحقق منه
 * بـ verifyOtp (confirmRecoveryWithCode). redirectTo يوجه الرابط
 * للصفحة نفسها. الرد محايد دائماً من الخادم (لا يكشف تسجيل البريد).
 */
export async function requestPasswordReset(
  email: string,
  captchaToken?: string,
): Promise<void> {
  const { error } = await db().auth.resetPasswordForEmail(email.trim(), {
    redirectTo: `${window.location.origin}/reset-password`,
    ...(captchaToken ? { captchaToken } : {}),
  })
  if (error) throw new Error(translateAuthError(error.message))
}

/**
 * تأكيد بريد التسجيل بكود OTP (3A-904): verifyOtp بنوع signup يفعّل
 * الحساب ويصدر الجلسة فوراً، فيكمل المتصل عقد ما بعد التسجيل (ادعاء
 * دعوات/إنشاء ملف) كما في مسار الجلسة الفورية تماماً. الكود ده مسار
 * تاني جانب الرابط: القالب الحي اليوم رابط بس، فالمستخدم بيدخل من
 * الرابط (هبوط /login بجلسة)، والكود يشتغل أول ما القالب يبقى فيه
 * {{ .Token }}.
 */
export async function confirmSignUpWithCode(
  email: string,
  token: string,
): Promise<{ userId: string | null }> {
  const { data, error } = await db().auth.verifyOtp({
    email: email.trim(),
    token: token.trim(),
    type: 'signup',
  })
  if (error) throw new Error(translateAuthError(error.message))
  return { userId: data.user?.id ?? null }
}

/**
 * تأكيد كود استعادة كلمة المرور (3A-904): verifyOtp بنوع recovery
 * ينشئ جلسة الاستعادة نفسها التي كان ينشئها رابط البريد، فتعرض
 * صفحة /reset-password نموذج تعيين كلمة جديدة داخل الجلسة.
 */
export async function confirmRecoveryWithCode(email: string, token: string): Promise<void> {
  const { error } = await db().auth.verifyOtp({
    email: email.trim(),
    token: token.trim(),
    type: 'recovery',
  })
  if (error) throw new Error(translateAuthError(error.message))
}

/**
 * تبنّي رابط استعادة ملصوق (OS-19): قالب الاستعادة الحي على المشروع يبعت
 * رابطاً لا كوداً، فلو المستخدم لصق الرابط هنا نستخرج منه جلسة الاستعادة
 * نفسها التي كان سينشئها فتح الرابط — فيصل لنفس نموذج كلمة المرور الجديدة
 * بدل ما يتوه. نقبل الشكلين: implicit (#access_token&refresh_token) وPKCE
 * (?code)، ونرفض رابطاً منتهياً أو غير صالح برسالة عربية صريحة.
 */
export async function adoptRecoveryLink(raw: string): Promise<void> {
  const text = raw.trim()
  if (!text) throw new Error(t('auth.resetLinkInvalid'))
  const withScheme = /^https?:\/\//i.test(text) ? text : `https://${text}`
  let url: URL
  try {
    url = new URL(withScheme)
  } catch {
    throw new Error(t('auth.resetLinkInvalid'))
  }
  const hash = new URLSearchParams(url.hash.replace(/^#/, ''))
  const errText =
    hash.get('error_description') ?? url.searchParams.get('error_description')
  const errCode = hash.get('error') ?? url.searchParams.get('error')
  if (errText || errCode) throw new Error(t('auth.resetLinkInvalid'))
  const accessToken =
    hash.get('access_token') ?? url.searchParams.get('access_token')
  const refreshToken =
    hash.get('refresh_token') ?? url.searchParams.get('refresh_token')
  if (accessToken && refreshToken) {
    const { error } = await db().auth.setSession({
      access_token: accessToken,
      refresh_token: refreshToken,
    })
    if (error) throw new Error(translateAuthError(error.message))
    return
  }
  const code = url.searchParams.get('code') ?? hash.get('code')
  if (code) {
    const { error } = await db().auth.exchangeCodeForSession(code)
    if (error) throw new Error(translateAuthError(error.message))
    return
  }
  throw new Error(t('auth.resetLinkInvalid'))
}

/** لقطة مستخدم Auth التي تحتاجها بطاقة تأكيد البريد في الإعدادات */
export interface AuthUserSnapshot {
  email: string | null
  email_confirmed_at: string | null
}

/**
 * قراءة مستخدم Auth الطازج من الخادم (getUser) — بطاقة تأكيد البريد
 * في الإعدادات لا تثق بنسخة الجلسة المحلية وحدها: التأكيد قد يكون
 * حدث من جهاز/متصفح آخر فتبقى النسخة المحلية «غير مؤكَّد» كذباً.
 * مصير فشل القراءة صريح: null، والمتصل يسقط لنسخة الجلسة.
 */
export async function fetchAuthUser(): Promise<AuthUserSnapshot | null> {
  const { data, error } = await db().auth.getUser()
  if (error || !data.user) return null
  return {
    email: data.user.email ?? null,
    email_confirmed_at: data.user.email_confirmed_at ?? null,
  }
}

/**
 * هل بريد المستخدم غير مؤكَّد بعد؟ (3A-904): مصدر الحقيقة هو
 * email_confirmed_at عند GoTrue؛ غيابه أو فراغه = لم يُؤكَّد. بلا
 * مستخدم أصلاً = false (لا بطاقة ولا مطالبة). البطاقة في الإعدادات
 * هي مسار إكمال التحقق المطلوب للحسابات غير المؤكَّدة متى كان نظام
 * التأكيد مفعّلاً من إدارة المنصة.
 */
export function isEmailUnconfirmed(
  user: { email_confirmed_at?: string | null } | null | undefined,
): boolean {
  if (!user) return false
  return !user.email_confirmed_at
}

/**
 * بوابة الدخول بجوجل (إصلاح العيب الحي — بلاغ المالك 2026-11-28):
 * الزر موجود في الكود منذ 3A-931، لكن تفعيل المزود إعداد خادم
 * منفصل؛ وبدء signInWithOAuth والمزود مطفأ يحوّل المتصفح إلى
 * صفحة خطأ GoTrue الخام ({"code":400,"msg":"Unsupported
 * provider..."}) بلا أي رسالة مصممة — خرق مباشر لقاعدة «لا خطأ
 * خام». البوابة تقرأ إعداد المشروع نفسه من /auth/v1/settings قبل
 * أي تحويل: جوجل مفعّل صراحةً (external.google === true) = الباب
 * مفتوح، وأي شيء آخر — مطفأ، رد غير سليم، فشل شبكة، مهلة — =
 * الباب مقفول (fail-closed) ويرى المستخدم رسالة
 * errGoogleNotEnabled المصممة. ولأن المصدر إعداد الخادم نفسه
 * تشفى البوابة ذاتياً: لحظة تفعيل المزود على المشروع يعمل الزر
 * بلا إعادة نشر ولا قلب علم يدوي.
 */
const GOOGLE_SETTINGS_TIMEOUT_MS = 4000

/** تفسير جسم إعدادات GoTrue: جوجل متاح فقط بقول صريح true */
export function googleEnabledFromSettings(body: unknown): boolean {
  if (typeof body !== 'object' || body === null) return false
  const external = (body as { external?: unknown }).external
  if (typeof external !== 'object' || external === null) return false
  return (external as { google?: unknown }).google === true
}

/**
 * فحص حي واحد لإتاحة الدخول بجوجل — true فقط بإثبات صريح من
 * إعدادات المشروع. كل فشل (لا بيئة، HTTP غير ناجح، JSON فاسد،
 * شبكة/مهلة) مصيره المعلن false: القفل الآمن لا التخمين المفتوح.
 */
export async function probeGoogleProviderEnabled(
  fetchFn: typeof fetch = fetch,
): Promise<boolean> {
  const target = authSettingsTarget()
  if (!target) return false
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), GOOGLE_SETTINGS_TIMEOUT_MS)
  const probeHeaders: Record<string, string> = {}
  probeHeaders['apikey'] = target.anonKey
  try {
    const res = await fetchFn(target.settingsUrl, {
      headers: probeHeaders,
      signal: controller.signal,
    })
    if (!res.ok) return false
    return googleEnabledFromSettings(await res.json())
  } catch {
    // مصير واضح: فشل الفحص = «غير متاح» فيُعرض التصميم المهذب —
    // لا ابتلاع صامت، ولا زر يرمي بالمستخدم إلى صفحة خام.
    return false
  } finally {
    clearTimeout(timer)
  }
}

let googleGatePromise: Promise<boolean> | null = null

/**
 * نتيجة البوابة مخزّنة لعمر الصفحة (فحص واحد عند أول حاجة):
 * النتيجة نفسها تحكم زر الواجهة ومسار بدء التحويل معاً.
 */
export function googleProviderEnabled(): Promise<boolean> {
  googleGatePromise ??= probeGoogleProviderEnabled()
  return googleGatePromise
}

/**
 * الدخول بجوجل (3A-931 — قرار مالك 2026-11-28): زر واحد للدخول
 * والتسجيل معاً عبر Supabase OAuth. signInWithOAuth يحوّل المتصفح
 * لجوجل، والرجوع يهبط على /login بنفس الأصل (ضمن uri_allow_list)
 * حيث يلتقط AuthProvider الجلسة من الرابط (detectSessionInUrl) —
 * فلا مسار مصادقة موازٍ إطلاقاً: مستخدم جوجل الجديد يمرّ بنفس
 * حلّ الهوية (useCurrentTeacher) ويسقط لنفس شاشة إكمال الحساب
 * (Onboarding) عند غياب ملف المدرس، كمسجّل الإيميل تماماً.
 * بوابة الإعداد فوق تسبق التحويل دائماً؛ وفشل بدء التحويل رغم
 * بوابة مفتوحة (سباق إعداد/شبكة) يُترجم في translateAuthError
 * لرسالة مصممة — انظر errGoogleNotEnabled.
 */
export async function signInWithGoogle(): Promise<void> {
  if (!(await googleProviderEnabled())) {
    throw new Error(t('auth.errGoogleNotEnabled'))
  }
  const { error } = await db().auth.signInWithOAuth({
    provider: 'google',
    options: { redirectTo: `${window.location.origin}/login` },
  })
  if (error) throw new Error(translateAuthError(error.message))
}

/**
 * رسالة خطأ رجوع OAuth المصممة (3A-931): عند إلغاء المستخدم عند
 * جوجل أو فشل المزود يرجع المتصفح إلى /login حاملاً معاملات خطأ —
 * في الاستعلام (?error=access_denied&error_description=...) مع
 * PKCE أو في المقطع (#error=...) مع الضمني. نقرأ المعاملين من
 * الموضعين ونرجع رسالة عربية مصممة بحسب النوع (إلغاء/فشل عام) —
 * نص error_description الخام لا يُعرض أبداً (قاعدة المالك)،
 * وغياب أي خطأ يرجع null فلا رسالة.
 */
export function googleReturnErrorMessage(search: string, hash: string): string | null {
  const readError = (raw: string): string | null => {
    const params = new URLSearchParams(raw.replace(/^[?#]/, ''))
    return params.get('error') ?? params.get('error_code')
  }
  const err = readError(search) ?? readError(hash)
  if (!err) return null
  return err === 'access_denied' ? t('auth.errGoogleCancelled') : t('auth.errGoogleFailed')
}

/**
 * تعبئة شاشة إكمال الحساب (Onboarding) من بيانات الحساب (3A-931):
 * مسجّل الإيميل يحمل display_name من نموذج التسجيل، بينما يضع
 * GoTrue اسم حساب جوجل في full_name/name بلا display_name —
 * فبلا هذا السقوط كان مستخدم جوجل يرى حقل اسم فارغاً في نفس
 * الشاشة. الأولوية: display_name ثم full_name ثم name، والهاتف
 * من البيانات الوصفية أو رقم الحساب نفسه (حسابات الهاتف P5-3).
 * دالة صافية بلا أي مسار موازٍ: نفس الشاشة ونفس الإنشاء.
 */
export function onboardingPrefill(
  user: {
    user_metadata?: Record<string, unknown> | null
    phone?: string | null
  } | null | undefined,
): { displayName: string; phone: string } {
  const meta = user?.user_metadata ?? {}
  const str = (v: unknown): string => (typeof v === 'string' ? v : '')
  return {
    displayName: str(meta.display_name) || str(meta.full_name) || str(meta.name),
    phone: str(meta.phone) || user?.phone || '',
  }
}

/**
 * قرار شاشة ما بعد التسجيل (3A-904 — نموذج التأكيد بتصحيح المالك
 * 2026-11-26 ~17:19): نظام التأكيد مطفأ افتراضياً فيدخل المسجّل
 * فوراً (جلسة فورية أو دخول فوري ناجح بنفس البيانات) → 'enter'
 * فيكمل عقد ما بعد التسجيل؛ ومتى فعّلته إدارة المنصة يرفض الخادم
 * دخول غير المؤكَّدين فتسقط المحاولة → 'code' وتظهر شاشة إدخال
 * الكود إلزامية بلا أي تخطٍّ. لا طريق مسدود في أي حالة.
 */
export function signUpNextStep(
  hasSession: boolean,
  instantSignInOk: boolean,
): 'enter' | 'code' {
  return hasSession || instantSignInOk ? 'enter' : 'code'
}

// ---------------------------------------------------------------------------
// Supabase Auth — رقم الهاتف + OTP عبر واتساب (P5-3 / 3A-300)
// GoTrue يولّد الكود ويتحقق منه ويصدر الجلسة؛ التوصيل يتم عبر Send SMS
// Hook عندنا (دالة send-whatsapp-otp) بقالب Authentication على واتساب.
//
// النموذج الاختياري per-teacher (قرار 2026-11-21 ~12:25 — التصميم §٢/§٦):
// الإرسال يتم بأصول المدرس نفسه بعد حلّ قناته من user.id، فالدخول
// بالهاتف قناة لحساب قائم ربط رقمه من إعداداته (requestPhoneLink /
// confirmPhoneLink أدناه) وفعّل واتسابه. signInWithOtp برقم غير مربوط
// كان سينشئ حساب هاتف منفصلاً — والـ Hook يرفضه مضبوطاً قبل أي إرسال
// لأن المستخدم المؤقت لا يملك سنتراً ولا إعداداً (لا حسابات شبحية).
// إنشاء الحساب الأول يبقى بالبريد دائماً. الواجهة خلف علم العميل
// VITE_WHATSAPP_OTP_ENABLED — انظر lib/phone.ts والتصميم.
// ---------------------------------------------------------------------------

/**
 * طلب كود تحقق للرقم (E.164) — يُرسل عبر واتساب بقناة الـ Hook.
 * shouldCreateUser=false عمداً في النموذج الاختياري: مسار الهاتف
 * للدخول فقط لحساب قائم ربط رقمه من إعداداته؛ أي رقم غير مربوط
 * يرفضه GoTrue قبل الـ Hook أصلاً، فلا تُنشأ حسابات هاتف شبحية.
 */
export async function requestPhoneOtp(
  phoneE164: string,
  captchaToken?: string,
): Promise<void> {
  const { error } = await db().auth.signInWithOtp({
    phone: phoneE164,
    options: {
      shouldCreateUser: false,
      ...(captchaToken ? { captchaToken } : {}),
    },
  })
  if (error) throw new Error(translateAuthError(error.message))
}

/** التحقق من الكود وإصدار الجلسة — يعيد معرّف المستخدم الجديد/القائم */
export async function verifyPhoneOtp(
  phoneE164: string,
  token: string,
): Promise<{ userId: string | null }> {
  const { data, error } = await db().auth.verifyOtp({
    phone: phoneE164,
    token: token.trim(),
    type: 'sms',
  })
  if (error) throw new Error(translateAuthError(error.message))
  return { userId: data.user?.id ?? null }
}

/**
 * ربط رقم هاتف بالحساب القائم (من إعدادات «واتساب» — تسلسل التهيئة
 * §٦-٩ في التصميم): updateUser يطلب كود تأكيد عبر نفس Send SMS Hook،
 * فيصله الكود من واتسابه المفعّل هو، وبالتأكيد يصير الرقم عامل هوية
 * ثانياً لنفس الحساب — وبعده فقط يعمل الدخول بالهاتف.
 */
export async function requestPhoneLink(phoneE164: string): Promise<void> {
  const { error } = await db().auth.updateUser({ phone: phoneE164 })
  if (error) throw new Error(translateAuthError(error.message))
}

/** تأكيد كود ربط الهاتف (نوع phone_change) — يكمل الربط لنفس الحساب */
export async function confirmPhoneLink(phoneE164: string, code: string): Promise<void> {
  const { error } = await db().auth.verifyOtp({
    phone: phoneE164,
    token: code.trim(),
    type: 'phone_change',
  })
  if (error) throw new Error(translateAuthError(error.message))
}

// ---------------------------------------------------------------------------
// الدخول/التسجيل برقم الهاتف عبر SMS — مصادقة هاتف Supabase الأصلية
// (بند المالك 10 — 2026-12-02؛ docs/PHONE-SIGNIN.md)
//
// مسار مستقل عن نموذج واتساب الاختياري فوق: هنا التوصيل عبر مزوّد
// SMS المضبوط على المشروع نفسه (Phone provider في إعدادات Auth)،
// وshouldCreateUser=true عمداً — الرقم الجديد يُنشئ حساباً ويسقط في
// نفس عقد ما بعد التسجيل الذي يسقط فيه مسجّل البريد وجوجل (ادعاء
// الدعوات ← شاشة الإكمال ← إنشاء الملف عبر RPC البوابة 0057 ←
// بوابة التفعيل 0091 ← تعيين الباقة من الأدمن). الواجهة خلف علم
// العميل VITE_PHONE_SIGNIN_ENABLED (lib/phone.ts) وبوابة إعداد
// حية تحت — فدمج هذا الكود لا يغيّر أي سلوك حي.
//
// ⚠️ تفاعل موثّق: إن كان Send SMS Hook مفعّلاً على المشروع يوجّه
// GoTrue كل إرسالات OTP الهاتفية للـ Hook لا للمزوّد — قرار
// المزوّد/الـ Hook خطوة تفعيل واحدة لاحقة (على الديمو: أرقام
// اختبار OTP الثابتة تتجاوز الإرسال أصلاً فالتحقق الكامل مجاني).
// ---------------------------------------------------------------------------

/** أنواع فشل مسار هاتف SMS كما تعرضها الواجهة برسائل مصممة */
export type PhoneOtpErrorKind =
  | 'provider_disabled'
  | 'invalid_phone'
  | 'invalid_code'
  | 'expired_code'
  | 'rate_limited'
  | 'send_failed'
  | 'network'
  | 'unknown'

/** خطأ مُصنّف من مسار هاتف SMS — الواجهة تترجم النوع لا النص الخام */
export class PhoneOtpError extends Error {
  readonly kind: PhoneOtpErrorKind
  constructor(kind: PhoneOtpErrorKind) {
    super(kind)
    this.name = 'PhoneOtpError'
    this.kind = kind
  }
}

/**
 * تصنيف رسالة خطأ GoTrue الخام في مسار الهاتف لأنواع الواجهة —
 * دالة نقية. الترتيب مقصود: «المزوّد غير مفعّل» أولاً (حالته
 * المصممة تختلف عن فشل إرسال عابر)، ثم حدود المعدّل (فيها صيغة
 * «for security purposes» الخاصة بفاصل إرسال SMS عند GoTrue)،
 * ثم صيغة الرقم، ثم فشل الإرسال، ثم أكواد التحقق.
 */
export function classifyPhoneOtpError(message: string): PhoneOtpErrorKind {
  const m = message.toLowerCase()
  if (
    m.includes('provider is not enabled') ||
    m.includes('unsupported provider') ||
    m.includes('phone signups are disabled') ||
    (m.includes('not enabled') &&
      (m.includes('sms') || m.includes('phone') || m.includes('provider')))
  ) {
    return 'provider_disabled'
  }
  if (
    m.includes('rate limit') ||
    m.includes('too many requests') ||
    m.includes('over request rate limit') ||
    m.includes('for security purposes')
  ) {
    return 'rate_limited'
  }
  if (m.includes('invalid phone number') || m.includes('phone number format')) {
    return 'invalid_phone'
  }
  if (
    m.includes('error sending') ||
    (m.includes('sending') && m.includes('sms'))
  ) {
    return 'send_failed'
  }
  // صيغة GoTrue للكود الخاطئ «Token has expired or is invalid» —
  // على اصطلاح translateAuthError القائم تُقرأ كوداً غير صحيح،
  // والانتهاء الصريح وحده هو «منتهٍ».
  if (m.includes('expired or is invalid')) return 'invalid_code'
  if (m.includes('token has expired') || m.includes('otp expired')) {
    return 'expired_code'
  }
  if (m.includes('invalid') && (m.includes('token') || m.includes('otp'))) {
    return 'invalid_code'
  }
  if (m.includes('network') || m.includes('fetch')) return 'network'
  return 'unknown'
}

/** رسالة الواجهة المصممة لنوع فشل — لا نص خام يصل للمستخدم أبداً */
export function phoneOtpErrorMessage(
  kind: PhoneOtpErrorKind,
  phase: 'send' | 'verify',
): string {
  switch (kind) {
    case 'provider_disabled':
      return t('auth.errPhoneSignInNotEnabled')
    case 'invalid_phone':
      return t('auth.errInvalidPhone')
    case 'rate_limited':
      return t('auth.errOtpRateLimited')
    case 'network':
      return t('auth.authApiNetworkError')
    case 'invalid_code':
      return t('auth.errOtpInvalid')
    case 'expired_code':
      return t('auth.errOtpExpired')
    case 'send_failed':
      return t('auth.errOtpSendFailed')
    case 'unknown':
      return phase === 'verify'
        ? t('auth.errOtpInvalid')
        : t('auth.errOtpSendFailed')
  }
}

/** تفسير جسم إعدادات GoTrue: الهاتف متاح فقط بقول صريح true */
export function phoneEnabledFromSettings(body: unknown): boolean {
  if (typeof body !== 'object' || body === null) return false
  const external = (body as { external?: unknown }).external
  if (typeof external !== 'object' || external === null) return false
  return (external as { phone?: unknown }).phone === true
}

const PHONE_SETTINGS_TIMEOUT_MS = 4000

/**
 * فحص حي واحد لإتاحة مصادقة الهاتف على المشروع — على نمط بوابة
 * جوجل حرفياً: true فقط بإثبات صريح من /auth/v1/settings، وكل
 * فشل (لا بيئة/HTTP/JSON/شبكة/مهلة) مصيره المعلن false — القفل
 * الآمن، فتعرض الواجهة الحالة المصممة بدل نموذج يرمي خطأً خاماً.
 */
export async function probePhoneProviderEnabled(
  fetchFn: typeof fetch = fetch,
): Promise<boolean> {
  const target = authSettingsTarget()
  if (!target) return false
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), PHONE_SETTINGS_TIMEOUT_MS)
  const probeHeaders: Record<string, string> = {}
  probeHeaders['apikey'] = target.anonKey
  try {
    const res = await fetchFn(target.settingsUrl, {
      headers: probeHeaders,
      signal: controller.signal,
    })
    if (!res.ok) return false
    return phoneEnabledFromSettings(await res.json())
  } catch {
    // مصير واضح: فشل الفحص = «غير متاح» والحالة المصممة تظهر.
    return false
  } finally {
    clearTimeout(timer)
  }
}

let phoneGatePromise: Promise<boolean> | null = null

/** نتيجة بوابة الهاتف مخزّنة لعمر الصفحة (فحص واحد عند أول حاجة) */
export function phoneProviderEnabled(): Promise<boolean> {
  phoneGatePromise ??= probePhoneProviderEnabled()
  return phoneGatePromise
}

/**
 * طلب كود تحقق برسالة SMS للرقم (E.164) — دخول وتسجيل معاً:
 * shouldCreateUser=true فينشئ GoTrue حساباً لرقم جديد، ويرجع
 * بجلسة قائمة لرقم مسجّل. الفشل يُرمى PhoneOtpError مصنّفاً.
 */
export async function requestPhoneSmsOtp(
  phoneE164: string,
  captchaToken?: string,
): Promise<void> {
  const { error } = await db().auth.signInWithOtp({
    phone: phoneE164,
    options: {
      shouldCreateUser: true,
      channel: 'sms',
      ...(captchaToken ? { captchaToken } : {}),
    },
  })
  if (error) throw new PhoneOtpError(classifyPhoneOtpError(error.message))
}

/**
 * التحقق من كود SMS وإصدار الجلسة — يعيد معرّف المستخدم.
 * بعد النجاح يكمل المتصل عقد ما بعد الدخول/التسجيل نفسه
 * (ادعاء دعوات + إبطال كاش الهوية)، والملف يُنشأ من شاشة
 * الإكمال للمستخدم الجديد كما في مسار جوجل تماماً.
 */
export async function verifyPhoneSmsOtp(
  phoneE164: string,
  token: string,
): Promise<{ userId: string | null }> {
  const { data, error } = await db().auth.verifyOtp({
    phone: phoneE164,
    token: token.trim(),
    type: 'sms',
  })
  if (error) throw new PhoneOtpError(classifyPhoneOtpError(error.message))
  return { userId: data.user?.id ?? null }
}

/** تعيين كلمة مرور جديدة داخل جلسة الاستعادة (أو من داخل الحساب) */
export async function updatePassword(newPassword: string): Promise<void> {
  const { error } = await db().auth.updateUser({ password: newPassword })
  if (error) throw new Error(translateAuthError(error.message))
}

// ---------------------------------------------------------------------------
// استرداد كلمة السر برمز واتساب — قناة المنصة (3A-927)
// لا مسار استرداد هاتفياً أصلياً في Supabase Auth (الاسترداد إيميل
// فقط)، فالدورة تديرها دالة send-whatsapp-recovery: كود من رقم
// المنصة (قرار المدير: المقفول بره قد لا تملك قناة مدرّسه عملاً)،
// يُخزَّن مجزّأً خادمياً، وبالتحقق منه تُعيَّن كلمة السر عبر Admin
// API في نفس الطلب — لا جلسة وسيطة. السطح خلف علم العميل
// VITE_WHATSAPP_RECOVERY_ENABLED والدالة خلف Kill switch خادمي؛
// التفعيل إعدادات وأسرار فقط (docs/WHATSAPP-RECOVERY.md).
// ---------------------------------------------------------------------------

/** شكل خطأ دالة Edge كما يصل من functions.invoke (context = الرد الخام) */
interface FunctionInvokeError {
  message?: string
  context?: Response
}

/** استدعاء دالة الاسترداد وترجمة حالتها لرسالة عربية مصممة */
async function invokeWhatsappRecovery(
  body: Record<string, unknown>,
  statusMessages: Record<number, string>,
  fallbackMessage: string,
): Promise<void> {
  const { error } = await db().functions.invoke('send-whatsapp-recovery', { body })
  if (!error) return
  const invokeErr = error as FunctionInvokeError
  let status = 0
  if (invokeErr.context) {
    status = invokeErr.context.status
    // استهلاك جسم الرد يمنع تسريب اتصال معلّق في بعض المتصفحات
    await invokeErr.context.text().catch(() => '')
  }
  throw new Error(statusMessages[status] ?? fallbackMessage)
}

/**
 * طلب كود استرداد واتساب للرقم (E.164). رد الدالة محايد: النجاح هنا
 * لا يؤكد أن الرقم مربوط بحساب (منع التعداد خادمي) — الواجهة تعرض
 * إشعاراً مشروطاً دائماً وتنتقل لإدخال الكود في كل الأحوال.
 */
export async function requestWhatsappRecoveryCode(phoneE164: string): Promise<void> {
  await invokeWhatsappRecovery(
    { action: 'request', phone: phoneE164 },
    {
      400: t('auth.errInvalidPhone'),
      429: t('auth.errWaRecoveryRate'),
      503: t('auth.errWaRecoveryOff'),
    },
    t('auth.errWaRecoverySendFailed'),
  )
}

/**
 * تأكيد كود الاسترداد + تعيين كلمة السر الجديدة في طلب واحد:
 * الدالة تتحقق من الكود (مجزّأ، بصلاحية وسقف محاولات) ثم تعيّن
 * السر عبر Admin API وتستهلك الكود. كل فشل تحقق يصل برسالة واحدة
 * عامة مصممة — لا تفصيل يفرّق بين كود خاطئ ومنتهٍ.
 */
export async function verifyWhatsappRecoveryCode(
  phoneE164: string,
  code: string,
  newPassword: string,
): Promise<void> {
  await invokeWhatsappRecovery(
    { action: 'verify', phone: phoneE164, code: code.trim(), new_password: newPassword },
    {
      400: t('auth.errWaRecoveryInvalid'),
      429: t('auth.errWaRecoveryRate'),
      503: t('auth.errWaRecoveryOff'),
    },
    t('auth.errWaRecoveryFailed'),
  )
}

// ---------------------------------------------------------------------------
// الحساب التجريبي — حساب مدرس مشترك هدفه تجربة التطبيق فوراً بدون تسجيل.
// بياناته معلنة عمداً (زرار ثابت في صفحة الدخول)، وبياناته معزولة بـ RLS
// عن أي مدرس حقيقي. لا تُدخل فيه بيانات حقيقية أبداً.
// ---------------------------------------------------------------------------

export const DEMO_EMAIL = 'demo@teacher-app.com'

/** هل هذا البريد هو الحساب التجريبي المشترك؟ (0081 — قفل التكاملات) */
export function isDemoEmail(email: string | null | undefined): boolean {
  return email === DEMO_EMAIL
}
const DEMO_PASSWORD = 'Demo123456'

export async function signInDemo(): Promise<void> {
  await signInWithEmail(DEMO_EMAIL, DEMO_PASSWORD)
}

// ---------------------------------------------------------------------------
// Onboarding — إنشاء صف المدرس + إعداداته الافتراضية
// المخطط 0001_init.sql لا يحتوي أي trigger على auth.users ينشئ صف teachers،
// فالإنشاء يتم من العميل: insert بملكية المستخدم الحالي فقط، وهو ما تسمح
// به سياسات RLS حرفياً (teachers_self_insert: owner_user_id = auth.uid()
// منذ 0016، والسنتر الأساسي يحتفظ بـ id = uid، وsettings_owner_all عبر
// is_teacher_owner). الدالة آمنة التكرار.
// ---------------------------------------------------------------------------

export const TEACHER_COLS_BASE =
  'id, owner_user_id, display_name, avatar_url, phone, created_at, updated_at'
export const TEACHER_COLS = `${TEACHER_COLS_BASE}, account_activated, deleted_at, handle`

/**
 * قراءة متسامحة لأعمدة account_activated (0055) وdeleted_at (0075)
 * وhandle (0085) — بوابة التجميد: على قاعدة بلا المهاجرة يرفض
 * PostgREST الـ select بـ PGRST204 — نرجع لقائمة الأعمدة القديمة
 * ونملأ الافتراضيات (account_activated: true = نفس افتراضي 0055:
 * كل الحسابات القائمة تبقى مفعّلة؛ deleted_at: null = حساب حي؛
 * handle: null = لسه ما اختارش اسماً). الرجوع لا يغيّر أي سلوك
 * على قاعدة بلا المهاجرات — والدخول يبقى شغالاً.
 */
export function isMissingAccountActivatedColumn(error: {
  code?: string
  message?: string
} | null): boolean {
  if (!error) return false
  const msg = error.message ?? ''
  return (
    error.code === 'PGRST204' ||
    msg.includes('account_activated') ||
    msg.includes('deleted_at') ||
    msg.includes('handle')
  )
}

export function withAccountActivatedDefault<T extends object>(
  row: T,
): T & {
  account_activated: boolean
  deleted_at: string | null
  handle: string | null
} {
  const existing = (row as { deleted_at?: unknown }).deleted_at
  const existingHandle = (row as { handle?: unknown }).handle
  return {
    ...row,
    account_activated: true,
    deleted_at: typeof existing === 'string' ? existing : null,
    handle: typeof existingHandle === 'string' ? existingHandle : null,
  }
}

// ---------------------------------------------------------------------------
// قفل التسجيل + قائمة السماح (مهاجرة 0057، بوابة التجميد):
// البوابة تُستدعى قبل signUp (بلا جلسة — الـ RPC منفَّذ لـ anon عمداً
// ويعيد بوليان فقط)، ونقطة الإنفاذ الحقيقية هي RPC إنشاء الملف
// ‏create_teacher_profile_for_self الذي يتحقق ببريد JWT نفسه.
// دالتا 0057 غائبتان قبل تطبيق المهاجرة: الغياب = الوضع الحالي
// (تسجيل مفتوح) فيُرجع للمسار القديم، لا قفل وهمي ولا كسر دخول.
// ---------------------------------------------------------------------------

/** خطأ «الدالة غير موجودة» من PostgREST (42883) = مهاجرة غير مطبّقة بعد */
export function isMissingRpcFunction(error: {
  code?: string
  message?: string
} | null): boolean {
  if (!error) return false
  return (
    error.code === '42883' ||
    error.code === 'PGRST202' ||
    (error.message ?? '').includes('does not exist')
  )
}

/**
 * هل التسجيل الذاتي مسموح لهذا البريد/الهاتف؟ (قبل signUp — بلا جلسة)
 * الدالة غائبة قبل 0057 → مسموح (التسجيل المفتوح الحالي).
 * أي خطأ آخر يصعد كما هو (فشل مغلق: لا تسجيل بلا قرار بوابة).
 */
export async function checkSelfRegistrationAllowed(
  email: string,
  phone?: string | null,
): Promise<boolean> {
  const { data, error } = await db().rpc('can_self_register', {
    p_email: email.trim(),
    p_phone: phone?.trim() || '',
  })
  if (error) {
    if (isMissingRpcFunction(error)) return true
    throw new Error(translateDbError(error))
  }
  return data === true
}

/**
 * إنشاء ملف المدرس عبر RPC البوابة (0057): يرجع صف المدرس، أو null
 * عندما تكون الدالة غائبة (قبل تطبيق المهاجرة — فيرجع المتصل للمسار
 * القديم). رفض البوابة ('registration closed') يُترجم لرسالة عربية
 * واضحة؛ أي خطأ آخر يصعد كما هو — لا رجوع صامت للمسار القديم عند
 * رفض صريح، وإلا صار القفل وهماً.
 */
export async function createTeacherProfileViaRpc(
  displayName: string,
  phone?: string | null,
  handle?: string | null,
): Promise<TeacherRow | null> {
  // (D121/0115) الاسم المختار بيتمرّر جوه RPC الإنشاء نفسه: بوابة التفعيل
  // بتمنع set_teacher_handle قبل التفعيل، والدالة دي مستثناة أصلاً — فالاسم
  // بيتحفظ مع الصف بدل ما يضيع على حساب لسه مااتفعّلش.
  const { data, error } = await db().rpc('create_teacher_profile_for_self', {
    p_display_name: displayName.trim(),
    p_phone: phone?.trim() || '',
    p_handle: handle?.trim() || null,
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    if ((error.message ?? '').includes('registration closed')) {
      throw new Error(t('auth.registrationInviteOnly'))
    }
    throw error
  }
  if (!data || typeof data !== 'object') return null
  return data as unknown as TeacherRow
}

// ---------------------------------------------------------------------------
// اسم المستخدم العام (Handle) — مهاجرة 0085 (قرار مالك 2026-11-28):
// الادعاء والفحص عبر دالتَي الخادم handle_availability /
// set_teacher_handle — الخادم هو الحاكم (التفرد + الشاهد الدائم +
// المحجوزات خادمياً)، والعميل يعرض الأسباب برسائل عربية محددة.
// الدالتان غائبتان قبل تطبيق 0085 عند بوابة التجميد: الغياب = الميزة
// نائمة — منتقي الاسم يختفي والعرض يرجع للكود القصير، بلا كسر دخول.
// ---------------------------------------------------------------------------

export interface HandleAvailability {
  available: boolean
  reason: HandleAvailabilityReason
  handle: string
}

const HANDLE_REASONS: readonly string[] = [
  'ok',
  'own_current',
  'own_released',
  'taken',
  'reserved',
  'invalid',
]

/** محلّل صارم لحمولة handle_availability — أي تشوّه يرجع null */
export function parseHandleAvailability(data: unknown): HandleAvailability | null {
  if (typeof data !== 'object' || data === null) return null
  const r = data as Record<string, unknown>
  if (typeof r.available !== 'boolean') return null
  if (typeof r.reason !== 'string' || !HANDLE_REASONS.includes(r.reason)) return null
  if (typeof r.handle !== 'string') return null
  return {
    available: r.available,
    reason: r.reason as HandleAvailabilityReason,
    handle: r.handle,
  }
}

/**
 * فحص إتاحة اسم عند الخادم. يرجع null عندما تكون الدالة غائبة
 * (0085 غير مطبّقة بعد) — المتصل يخفي المنتقي بدل عرض حالة كاذبة.
 * أي خطأ آخر يصعد كما هو.
 */
export async function checkHandleAvailability(
  handle: string,
): Promise<HandleAvailability | null> {
  const { data, error } = await db().rpc('handle_availability', {
    p_handle: normalizeHandleInput(handle),
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseHandleAvailability(data)
}

/** ترجمة أسباب رفض الادعاء الخادمية لرسائل عربية محددة — لا نص خام */
export function translateHandleError(error: { message?: string }): string {
  const msg = error.message ?? ''
  // 0091: الحساب الجديد غير مفعّل — رسالة التفعيل نفسها بدل «خطأ غير متوقع»
  if (msg.includes('account_not_activated')) return t('common.accountNotActivated')
  if (msg.includes('handle_taken')) return t('auth.handleTaken')
  if (msg.includes('handle_reserved')) return t('auth.handleReserved')
  if (msg.includes('handle_invalid')) return t('auth.handleInvalid')
  if (msg.includes('not authorized')) return t('auth.authApiDbForbidden')
  // سباق تفرد على القيد (23505) = الاسم اتّخد بين الفحص والادعاء
  if (msg.includes('duplicate') || msg.includes('teachers_handle_uq')) {
    return t('auth.handleTaken')
  }
  return t('auth.authApiDbUnexpected')
}

/**
 * ادعاء/تغيير/استرجاع اسم مستخدم لسنتر يملكه المستخدم الحالي عبر
 * set_teacher_handle. يرجع الاسم المُدّعى. غياب الدالة (قبل 0085)
 * يرمي خطأ «غير موجودة» — المتصل يميّزه بـ isMissingRpcFunction
 * ويعرض حالة «قريباً» المصممة بدل أي خطأ خام.
 */
export async function setTeacherHandle(
  teacherId: string,
  handle: string,
): Promise<string> {
  const { data, error } = await db().rpc('set_teacher_handle', {
    p_teacher_id: teacherId,
    p_handle: normalizeHandleInput(handle),
  })
  if (error) {
    if (isMissingRpcFunction(error)) throw error
    throw new Error(translateHandleError(error))
  }
  const claimed =
    typeof data === 'object' && data !== null
      ? (data as Record<string, unknown>).handle
      : null
  return typeof claimed === 'string' ? claimed : normalizeHandleInput(handle)
}

// ---------------------------------------------------------------------------
// حلّ اسم مستخدم لحسابه (0104 — بند مالك 2026-12-01): «معرّف حسابي»
// هو الـ@handle نفسه، وإضافة مساعد للفريق بقت باسم المستخدم لا
// بالـUUID. الدالة find_account_by_handle ترجع حساب صاحب الاسم.
// غياب الدالة (قبل تطبيق 0104 عند بوابة التجميد) يرجع null —
// المتصل يعرض الحالة المصممة «لسه مش مفعّلة» بدل أي خطأ خام.
// ---------------------------------------------------------------------------

export interface FoundAccount {
  found: boolean
  accountId: string | null
  displayName: string | null
  handle: string | null
}

/** محلّل صارم لحمولة find_account_by_handle — أي تشوّه يرجع null */
export function parseFindAccountByHandle(data: unknown): FoundAccount | null {
  if (typeof data !== 'object' || data === null) return null
  const r = data as Record<string, unknown>
  if (typeof r.found !== 'boolean') return null
  if (!r.found) {
    return { found: false, accountId: null, displayName: null, handle: null }
  }
  if (typeof r.account_id !== 'string' || typeof r.handle !== 'string') return null
  return {
    found: true,
    accountId: r.account_id,
    displayName: typeof r.display_name === 'string' ? r.display_name : null,
    handle: r.handle,
  }
}

/**
 * حلّ اسم مستخدم (بـ@ أو من غيرها) لحساب صاحبه عبر
 * find_account_by_handle. يرجع null عندما تكون الدالة غائبة
 * (0104 غير مطبّقة بعد) — المتصل يعرض الحالة المصممة بدل خطأ خام.
 * أي خطأ آخر يصعد كما هو.
 */
export async function findAccountByHandle(
  handle: string,
): Promise<FoundAccount | null> {
  const { data, error } = await db().rpc('find_account_by_handle', {
    p_handle: normalizeHandleInput(handle),
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseFindAccountByHandle(data)
}

/**
 * تطبيع رقم تليفون مصري لصيغة وطنية (01xxxxxxxxx): أرقام عربية/
 * مشرقية → لاتينية، حذف غير الأرقام، شيل بادئة 0020/20، وإرجاع
 * الصفر الأول. مرآة تطبيع مهاجرة 0109 الخادمي — التحقق من الشكل
 * هنا ودود، والحلّ نفسه خادمي دائماً.
 */
export function normalizeEgPhoneInput(raw: string): string {
  let d = toLatinDigits(raw ?? '')
  d = d.replace(/\D/g, '')
  if (d.startsWith('0020')) d = d.slice(4)
  else if (d.startsWith('20') && d.length === 12) d = d.slice(2)
  if (d.length === 10 && d.startsWith('1')) d = `0${d}`
  return d
}

/** رقم موبايل مصري صحيح الشكل بعد التطبيع (01[0125] + 8 أرقام) */
export function isValidEgPhone(raw: string): boolean {
  return /^01[0125]\d{8}$/.test(normalizeEgPhoneInput(raw))
}

/**
 * حلّ حساب برقم التليفون (0109 — بند المالك 24): نفس عقد 0104
 * بالضبط ({found, account_id, display_name, handle} — يُعاد استخدام
 * محلّلها)، والحلّ داخلي: الـUUID لا يصل لأي واجهة أبداً.
 * غياب الدالة (قبل تطبيق 0109) يرجع null = حالة «لسه مش مفعّلة».
 */
export async function findAccountByPhone(
  phone: string,
): Promise<FoundAccount | null> {
  const { data, error } = await db().rpc('find_account_by_phone', {
    p_phone: normalizeEgPhoneInput(phone),
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseFindAccountByHandle(data)
}
const SETTINGS_COLS =
  'teacher_id, whatsapp_template, center_share_percent, reminder_minutes, theme, brand_name, brand_logo_path, brand_accent, push_daily_digest_enabled, push_daily_digest_time, push_daily_digest_last_sent_on, mascot_accessory, show_mascot, portal_link_ttl_days, portal_guardian_show_attendance, portal_guardian_show_scores, portal_guardian_show_notes, portal_guardian_show_money, portal_guardian_show_groups, portal_student_show_schedule, portal_student_show_homework, portal_student_show_grades, portal_student_show_money, portal_student_show_content, last_export_at, created_at, updated_at, print_font'
const MEMBER_COLS =
  'id, teacher_id, user_id, invited_email, role, permissions, status, created_at, updated_at'

/**
 * صف عضو من العميل الم typed: ‏permissions jsonb شكله خريطة صلاحيات
 * بتصميم كاتبه الوحيد — التضييق الموثّق في types/database.ts يتحقق هنا.
 */
export function toMemberRow(r: Tables<'teacher_members'>): TeacherMemberRow {
  return { ...r, permissions: r.permissions as Record<string, unknown> }
}

async function fetchOwnTeacher(userId: string): Promise<TeacherRow | null> {
  const { data, error } = await db()
    .from('teachers')
    .select(TEACHER_COLS)
    .eq('id', userId)
    .maybeSingle()
  if (error) {
    if (isMissingAccountActivatedColumn(error)) {
      const retry = await db()
        .from('teachers')
        .select(TEACHER_COLS_BASE)
        .eq('id', userId)
        .maybeSingle()
      if (retry.error) throw retry.error
      return retry.data ? withAccountActivatedDefault(retry.data) : null
    }
    throw error
  }
  return data ?? null
}

export async function ensureTeacherProfile(
  userId: string,
  displayName: string,
  phone?: string | null,
  handle?: string | null,
): Promise<TeacherRow> {
  const client = db()
  // المسار الأول: RPC البوابة (0057) — ينشئ الملف غير مفعّل ويرفض
  // المسجّل المرفوض خادمياً؛ غياب الدالة قبل تطبيق المهاجرة يرجع
  // null فيسقط للمسار القديم أدناه (التسجيل المفتوح الحالي).
  const viaRpc = await createTeacherProfileViaRpc(displayName, phone, handle)
  if (viaRpc) return ensureGeneratedHandle(await claimHandleBestEffort(viaRpc, handle), displayName)
  const existing = await fetchOwnTeacher(userId)
  if (!existing) {
    const { error } = await client.from('teachers').insert({
      id: userId,
      owner_user_id: userId,
      display_name: displayName.trim(),
      phone: phone?.trim() || null,
    })
    // 23505 = أنشأه طلب متزامن آخر — نتجاهله ونكمل
    if (error && error.code !== '23505') {
      throw new Error(translateDbError(error))
    }
  }
  // صف الإعدادات الافتراضي: بقية الأعمدة لها defaults في المخطط
  const { error: sErr } = await client
    .from('teacher_settings')
    .upsert({ teacher_id: userId }, { onConflict: 'teacher_id', ignoreDuplicates: true })
  if (sErr) throw new Error(translateDbError(sErr))

  const teacher = await fetchOwnTeacher(userId)
  if (!teacher) throw new Error(t('auth.authApiTeacherProfileFailed'))
  return ensureGeneratedHandle(await claimHandleBestEffort(teacher, handle), displayName)
}

/**
 * ادعاء الاسم الاختياري بعد إنشاء الملف — بأفضل جهد داخل عقد إنشاء
 * الملف: فشل الادعاء (سباق على الاسم، أو 0085 غير مطبّقة بعد) لا
 * يكسر إنشاء الملف أبداً؛ الاسم يُضبط لاحقاً من الإعدادات/الإكمال.
 * شاشة الإكمال (Onboarding) لا تعتمد على هذا المسار: تدّعي صراحةً
 * بـ setTeacherHandle وتُظهر سبب الرفض للمستخدم قبل الدخول.
 */
async function claimHandleBestEffort(
  teacher: TeacherRow,
  handle?: string | null,
): Promise<TeacherRow> {
  const wanted = handle ? normalizeHandleInput(handle) : ''
  if (!wanted || teacher.handle === wanted) return teacher
  try {
    const claimed = await setTeacherHandle(teacher.id, wanted)
    return { ...teacher, handle: claimed }
  } catch {
    // مصير واضح وموثّق: الادعاء اختياري هنا — الملف قائم والاسم
    // يُستكمل من الإعدادات؛ لا ابتلاع لخطأ إنشاء الملف نفسه.
    return teacher
  }
}

/**
 * ضمان اسم مستخدم لكل حساب جديد (MR-D121): التسجيل كان يقبل حقل
 * الاسم فارغاً، فيبقى teachers.handle = null للأبد — فلا صفحة
 * /t/<handle> ولا دعوة فريق بالاسم، والحساب لا يكتمل أبداً. هنا
 * نولّد مرشّحاً من الاسم (بنقل صوتي للعربية) ثم نجرّبه، فالمرشّح
 * التالي، ثم لاحقة عشوائية. الخادم هو الحكم الأخير: فهرس التفرد
 * teachers_handle_uq + الشاهد الدائم (0085) يمنعان تكرار اسمين،
 * وأي تصادم ينتقل للمرشّح التالي — فالنتيجة إما اسم فريد أو لا
 * شيء (0085 غير مطبقة)، وليس أبداً اسم مكرر.
 */
export async function ensureGeneratedHandle(
  teacher: TeacherRow,
  displayName: string,
): Promise<TeacherRow> {
  if (teacher.handle) return teacher
  const claimed = await claimFirstAvailableHandle(
    handleCandidates(displayName, null, 6),
    async (candidate) => {
      const availability = await checkHandleAvailability(candidate)
      // null = دالة الفحص غائبة (0085 لم تُطبّق) — نجرّب الادعاء نفسه
      return availability === null || isAvailableReason(availability.reason)
    },
    (candidate) => setTeacherHandle(teacher.id, candidate),
    () => `teacher_${Math.random().toString(36).slice(2, 6)}`,
  )
  return claimed ? { ...teacher, handle: claimed } : teacher
}

/**
 * أول مرشّح يُدّعى بنجاح (MR-D121) — منطق خالص قابل للاختبار: يتخطى
 * غير المتاح، ويجرّب التالي عند أي رفض (تصادم/سباق)، ثم يجرّب لاحقة
 * عشوائية من مولّد خارجي. يرجع null إن فشل كل شيء (0085 غائبة) —
 * والتفرد مضمون خادمياً بفهرس teachers_handle_uq في كل الأحوال.
 */
export async function claimFirstAvailableHandle(
  candidates: readonly string[],
  isAvailable: (candidate: string) => Promise<boolean>,
  claim: (candidate: string) => Promise<string>,
  randomCandidate: () => string,
): Promise<string | null> {
  for (const candidate of candidates) {
    try {
      if (!(await isAvailable(candidate))) continue
      return await claim(candidate)
    } catch {
      // تصادم لحظي أو رفض — المرشّح التالي
    }
  }
  for (let i = 0; i < 3; i++) {
    try {
      return await claim(randomCandidate())
    } catch {
      // لاحقة أخرى
    }
  }
  return null
}

export async function updateOwnTeacherProfile(
  teacherId: string,
  input: { display_name: string; phone: string | null; avatar_url?: string | null },
): Promise<void> {
  // موبايل الملف الشخصي لازم يكون رقماً مصرياً صحيحاً (MR-D53):
  // كان يُقبل أي نص («abc») ويُحفظ برسالة نجاح. الفارغ مسموح (اختياري).
  // التخزين كما أُدخل (مقصوصاً) — لا توحيد لصيغة 01… هنا عمداً: مسار
  // تأكيد واتساب يخزّن E.164 (+20…) ومصدره هذا الحقل نفسه، فإعادة
  // كتابته محليةً كانت ستكسر رسالة الاختبار/العرض (الدالة
  // ‏toWhatsappRecipient تجرّد غير الأرقام فقط).
  const phone = input.phone?.trim() || null
  if (phone !== null && validateEgyptianMobile(phone) === null) {
    throw new Error(t('settings.profilePhoneError'))
  }
  const patch: { display_name: string; phone: string | null; avatar_url?: string | null } = {
    display_name: input.display_name.trim(),
    phone,
  }
  // avatar_url اختياري في النداء: لا يُمسّ إلا عندما يمرّره النموذج صراحة
  if ('avatar_url' in input) patch.avatar_url = input.avatar_url
  // MR-D52: رابط أفاتار غير آمن لا يُحفظ أبداً — الحارس هنا في طبقة الحفظ
  // المشتركة فيغطّي كل مسارات التعديل (صفحة البروفايل + ورقة تعديل #124).
  // القيمة الفارغة مسموحة (مسح الأفاتار).
  if (
    patch.avatar_url != null &&
    patch.avatar_url !== '' &&
    !isSafeImageUrl(patch.avatar_url)
  ) {
    throw new Error(t('profile.errUrlInvalid'))
  }
  const { error } = await db().from('teachers').update(patch).eq('id', teacherId)
  if (error) throw new Error(translateDbError(error))
}

/**
 * حفظ الصورة الشخصية وحدها فور رفعها (حفظ تلقائي بلا خطوة حفظ منفصلة —
 * نمط فيسبوك): تحديث avatar_url فقط بنفس حارس MR-D52 — رابط غير آمن لا
 * يُحفظ أبداً، والقيمة الفارغة مسموحة (إزالة الصورة).
 */
export async function updateOwnAvatarUrl(
  teacherId: string,
  avatarUrl: string | null,
): Promise<void> {
  if (avatarUrl !== null && avatarUrl !== '' && !isSafeImageUrl(avatarUrl)) {
    throw new Error(t('profile.errUrlInvalid'))
  }
  const { error } = await db()
    .from('teachers')
    .update({ avatar_url: avatarUrl })
    .eq('id', teacherId)
  if (error) throw new Error(translateDbError(error))
}

/**
 * إنشاء سنتر إضافي لنفس الحساب (0016): صف teachers جديد بهوية مستقلة
 * (id افتراضي من القاعدة) وowner_user_id = المستخدم الحالي — سياسة
 * teachers_self_insert تشترط ذلك حرفياً. يُنشأ له صف إعدادات افتراضي
 * فوراً (نفس عقد الـ onboarding) حتى تعمل كل الشاشات عليه مباشرة.
 */
export async function createCentre(userId: string, displayName: string): Promise<TeacherRow> {
  const client = db()
  let { data, error } = await client
    .from('teachers')
    .insert({ owner_user_id: userId, display_name: displayName.trim() })
    .select(TEACHER_COLS)
    .single()
  if (error && isMissingAccountActivatedColumn(error)) {
    // الـ insert مع الـ returning يفشل كجملة واحدة — لم يُنشأ صف،
    // فنعيد الإنشاء كاملاً بقائمة الأعمدة القديمة.
    const retry = await client
      .from('teachers')
      .insert({ owner_user_id: userId, display_name: displayName.trim() })
      .select(TEACHER_COLS_BASE)
      .single()
    if (retry.error) throw new Error(translateDbError(retry.error))
    data = withAccountActivatedDefault(retry.data)
    error = null
  }
  if (error) throw new Error(translateDbError(error))
  if (!data) throw new Error(t('auth.authApiTeacherProfileFailed'))
  const centre = data

  const { error: sErr } = await client
    .from('teacher_settings')
    .upsert({ teacher_id: centre.id }, { onConflict: 'teacher_id', ignoreDuplicates: true })
  if (sErr) throw new Error(translateDbError(sErr))

  return centre
}

export async function fetchTeacherSettings(teacherId: string): Promise<TeacherSettingsRow | null> {
  const { data, error } = await db()
    .from('teacher_settings')
    .select(SETTINGS_COLS)
    .eq('teacher_id', teacherId)
    .maybeSingle()
  if (error) throw error
  return data ?? null
}

// ---------------------------------------------------------------------------
// عضويات الفريق — teacher_members
//
// مساران متوازيان لإضافة مساعد، ولا يكسر أيٌّ منهما الآخر:
//
// أ) بالمعرّف (الأصلي من Phase 1): المساعد ينشئ حسابه أولاً، ويشارك
//    «معرّف حسابه» الظاهر في إعداداته، والمدرس يضيفه بهذا المعرّف
//    فتُنشأ العضوية فعّالة مباشرة (status=active) لأن سياسات المساعد
//    تشترط active.
//
// ب) بالبريد (migration ‏0006): المدرس ينشئ صف «دعوة معلّقة»
//    (invited_email مُطبَّع + user_id خالٍ + status=invited) حتى قبل أن
//    يكون للمساعد حساب. الدعوة المعلّقة لا تمنح أي وصول (سياسات
//    المساعد تشترط user_id = auth.uid() وstatus='active'). عند دخول
//    صاحب البريد — بحساب قائم أو جديد — تدّعي دالة
//    claim_teacher_invites (security definer، تطابق بريد JWT فقط)
//    الدعوة تلقائياً: تربط user_id وتفعّل العضوية. الاستدعاء يحدث
//    مرة واحدة لكل جلسة من مسار حلّ الهوية (useCurrentTeacher) ومن
//    تسجيل حساب جديد (LoginPage) قبل إنشاء ملف مدرس خاص، حتى يهبط
//    المساعد المدعو داخل حساب المدرس مباشرة.
//
// الصلاحيات الافتراضية = مفاتيح المخطط التشغيلية كلها مفعّلة
// وcan_view_money مقفلة (المالية محجوبة عن المساعد في RLS أصلاً).
// ---------------------------------------------------------------------------

// OS-18 (قرار المالك 2026-12-11): إدارة الطلاب والتسجيلات للمالك وحده.
// المساعد لا يحصل على can_manage_students افتراضياً ولا يمكن منحه إياها
// (مفتاحها مسحوب من PERMISSION_LABELS، والفرض الحقيقي في قاعدة البيانات
// عبر member_has_permission + مهاجرة 0142).
export const ASSISTANT_DEFAULT_PERMISSIONS: Record<string, boolean> = {
  can_take_attendance: true,
  can_manage_students: false,
  can_manage_groups: true,
  can_manage_grades: true,
  can_view_money: false,
}

// OS-18: can_manage_students مسحوبة من هنا عن قصد — الواجهة تبني مفاتيح
// الصلاحيات من هذا الكائن، فغياب المفتاح = لا زر يمنحها لأي مساعد.
export const PERMISSION_LABELS: Record<string, string> = {
  can_take_attendance: t('auth.authPermAttendance'),
  can_manage_groups: t('auth.authPermGroups'),
  can_manage_grades: t('auth.authPermGrades'),
  can_view_money: t('auth.authPermMoney'),
}

// ---------------------------------------------------------------------------
// صلاحيات الجلسة النشطة — عيب صلاحيات المساعد (رد سند 93، 2026-11-28):
// الصفحات كانت تفرّق مالك/مساعد فقط (role) ولا تقرأ مفاتيح العضوية
// إطلاقاً، فأزرار «طالب جديد»/«إنشاء مجموعة» ظهرت لمساعد سُحبت منه
// إدارة الطلاب، وحالة الفراغ المضللة ظهرت لمساعد بلا قراءة. الحل
// المركزي هنا: حلّ واحد نقي يقرأ عضوية السنتر النشط، وتستخدمه
// الصفحات كلها (طلاب/مجموعات/حضور) بدل فحص مبعثر لكل صفحة.
// المالك يملك كل الصلاحيات ضمناً؛ المساعد يملك مفاتيح عضويته فقط
// (المفتاح الغائب = false — الافتراضي الآمن)، وبلا عضوية فعّالة
// للسنتر النشط لا يملك شيئاً.
// ---------------------------------------------------------------------------

export type MemberPermissions = {
  can_take_attendance: boolean
  can_manage_students: boolean
  can_manage_groups: boolean
  can_manage_grades: boolean
  can_view_money: boolean
}

const ALL_PERMISSIONS_ON: MemberPermissions = {
  can_take_attendance: true,
  can_manage_students: true,
  can_manage_groups: true,
  can_manage_grades: true,
  can_view_money: true,
}

const ALL_PERMISSIONS_OFF: MemberPermissions = {
  can_take_attendance: false,
  can_manage_students: false,
  can_manage_groups: false,
  can_manage_grades: false,
  can_view_money: false,
}

/** صلاحيات الجلسة النشطة من الدور + صف العضوية (نقي — قابل للاختبار). */
export function resolveActivePermissions(
  role: 'owner' | 'assistant',
  member: TeacherMemberRow | null | undefined,
): MemberPermissions {
  if (role === 'owner') return { ...ALL_PERMISSIONS_ON }
  if (!member) return { ...ALL_PERMISSIONS_OFF }
  const p = member.permissions ?? {}
  return {
    can_take_attendance: p.can_take_attendance === true,
    // OS-18: مفروضة false للمساعد مهما كان المخزَّن في الصف — مرآة
    // member_has_permission في قاعدة البيانات (مهاجرة 0142).
    can_manage_students: false,
    can_manage_groups: p.can_manage_groups === true,
    can_manage_grades: p.can_manage_grades === true,
    can_view_money: p.can_view_money === true,
  }
}

/**
 * هل يقرأ المساعد جداول التشغيل (طلاب/مجموعات/تسجيلات)؟ مرآة دالة
 * الخادم member_has_operational_permission (0079): أي صلاحية تشغيلية
 * واحدة تكفي للقراءة؛ مساعد بلا أي منها لا يقرأ شيئاً بالتصميم
 * وتعرض له الصفحة بطاقة صلاحية بدل حالة الفراغ المضللة.
 */
export function canReadOperational(p: MemberPermissions): boolean {
  return (
    p.can_take_attendance ||
    p.can_manage_students ||
    p.can_manage_groups ||
    p.can_manage_grades
  )
}


/** أعضاء فريق مدرس (يديرهم المالك بسياسة members_owner_all) */
export async function fetchTeamMembers(teacherId: string): Promise<TeacherMemberRow[]> {
  const { data, error } = await db()
    .from('teacher_members')
    .select(MEMBER_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data ?? []).map(toMemberRow)
}

/** هوية عرض عضو الفريق (بند المالك 23 — 0108): اسم حقيقي + يوزرنيم */
export interface TeamDirectoryEntry {
  displayName: string | null
  handle: string | null
}

/**
 * تحليل حمولة my_team_directory (0108) لخريطة member_id → هوية.
 * أي شكل غير متوقع = خريطة فاضية (تدهور آمن: الواجهة ترجع لبريد
 * الدعوة أو لوسم «مساعد» العام — ولا تعرض معرّفاً خاماً أبداً).
 */
export function parseTeamDirectory(raw: unknown): Map<string, TeamDirectoryEntry> {
  const out = new Map<string, TeamDirectoryEntry>()
  if (!Array.isArray(raw)) return out
  for (const row of raw as Record<string, unknown>[]) {
    if (!row || typeof row.member_id !== 'string') continue
    out.set(row.member_id, {
      displayName: typeof row.display_name === 'string' ? row.display_name : null,
      handle: typeof row.handle === 'string' ? row.handle : null,
    })
  }
  return out
}

/**
 * دليل فريق المالك (0108): اسم + يوزرنيم كل عضو مرتبط بحساب.
 * غياب الدالة على قاعدة أقدم (قبل تطبيق 0108) = خريطة فاضية —
 * لا خطأ يصل للمستخدم، والعرض يرجع للبدائل الآمنة في الواجهة.
 */
export async function fetchTeamDirectory(
  teacherId: string,
): Promise<Map<string, TeamDirectoryEntry>> {
  const { data, error } = await db().rpc('my_team_directory', {
    p_teacher_id: teacherId,
  })
  if (error) return new Map()
  return parseTeamDirectory(data)
}

export async function inviteAssistant(
  teacherId: string,
  assistantUserId: string,
  permissions: Record<string, boolean>,
): Promise<TeacherMemberRow> {
  const assistantId = assistantUserId.trim()
  // فحص الوجود الصريح أولاً (MR-D23 — 0084): معرّف صحيح الصيغة لمستخدم
  // مصادقة بلا حساب مدرس كان يُقبل كعضوية شبح — القيد الخارجي وحده
  // يثبت وجود auth.users فقط. فشل الفحص نفسه (شبكة) لا يُترجم لـ«غير
  // موجود»: نكمل للإدراج وقيد 23503 هو الضمان الأخير.
  let exists: boolean | null = null
  try {
    const { data, error: existsErr } = await db().rpc('teacher_account_exists', {
      p_user_id: assistantId,
    })
    if (!existsErr) exists = data === true
  } catch {
    exists = null
  }
  if (exists === false) throw new Error(t('auth.authApiAssistantIdNotFound'))
  const { data, error } = await db()
    .from('teacher_members')
    .insert({
      teacher_id: teacherId,
      user_id: assistantId,
      role: 'assistant',
      permissions,
      status: 'active',
    })
    .select(MEMBER_COLS)
    .single()
  if (error) {
    if (error.code === '23505') throw new Error(t('auth.authApiAssistantAlreadyAdded'))
    // 23503 صريحاً أو نص القيد الخارجي نفسه (احتياط لو وصل الخطأ
    // بلا كود) — الرسالة المحددة لا العامة.
    if (
      error.code === '23503' ||
      (error.message ?? '').includes('teacher_members_user_id_fkey')
    )
      throw new Error(t('auth.authApiAssistantIdNotFound'))
    throw new Error(translateDbError(error))
  }
  const row = toMemberRow(data)
  // سجل النشاط: إضافة مساعد مباشرة بمعرّف حسابه (عضوية فعّالة فوراً)
  void logActivity(teacherId, {
    event_type: 'member_invited',
    entity_type: 'teacher_member',
    entity_id: row.id,
    entity_label: assistantUserId.trim(),
    details: { invited_via: 'user_id', member_user_id: assistantUserId.trim() },
  })
  return row
}

// ---------------------------------------------------------------------------
// الدعوة بالبريد — صفوف معلّقة (user_id خالٍ) يديرها المالك بسياسة
// members_owner_all القائمة، والادعاء عبر RPC فقط.
// ---------------------------------------------------------------------------

/** صيغة بريد مقبولة — نفس نمط قيد القاعدة في 0006 تقريباً */
export const INVITE_EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

/**
 * فحص حقل البريد في نماذج المصادقة (3A-911): يرجع رسالة عربية جاهزة
 * للعرض أو null عند السلامة. النماذج noValidate فهذا الفحص هو طبقة
 * التحقق الوحيدة قبل الإرسال — بدل فقاعات المتصفح الإنجليزية غير
 * الموحّدة التي كانت تسبق معالجات الإرسال.
 */
export function validateEmailField(raw: string): string | null {
  const email = raw.trim()
  if (!email) return t('auth.emailRequired')
  if (!INVITE_EMAIL_RE.test(email)) return t('auth.authApiInvalidEmail')
  return null
}

/** تطبيع بريد الدعوة كما تفرضه القاعدة: قصّ + أحرف صغيرة */
export function normalizeInviteEmail(raw: string): string {
  return raw.trim().toLowerCase()
}

/**
 * إنشاء دعوة معلّقة ببريد المساعد. الفحوصات الودودة أولاً (بريد عضو
 * قائم / دعوة معلّقة مكررة) برسائل عربية واضحة، والقيد الفريد الجزئي
 * في القاعدة هو الضمان الأخير ضد السباقات (23505 يُترجم لنفس الرسالة).
 */
export async function inviteAssistantByEmail(
  teacherId: string,
  emailRaw: string,
  permissions: Record<string, boolean>,
): Promise<TeacherMemberRow> {
  const email = normalizeInviteEmail(emailRaw)
  if (!INVITE_EMAIL_RE.test(email)) {
    throw new Error(t('auth.authApiInviteEmailInvalid'))
  }

  const { data: existing, error: exErr } = await db()
    .from('teacher_members')
    .select(MEMBER_COLS)
    .eq('teacher_id', teacherId)
    .eq('invited_email', email)
  if (exErr) throw new Error(translateDbError(exErr))
  const rows = (existing ?? []).map(toMemberRow)
  if (rows.some((r) => r.user_id != null)) {
    throw new Error(t('auth.authApiAssistantAlreadyMember'))
  }
  if (rows.some((r) => r.user_id == null && r.status === 'invited')) {
    throw new Error(
      t('auth.authApiInvitePendingLong'),
    )
  }

  const { data, error } = await db()
    .from('teacher_members')
    .insert({
      teacher_id: teacherId,
      user_id: null,
      invited_email: email,
      role: 'assistant',
      permissions,
      status: 'invited',
    })
    .select(MEMBER_COLS)
    .single()
  if (error) {
    if (error.code === '23505') {
      throw new Error(t('auth.authApiInvitePendingShort'))
    }
    throw new Error(translateDbError(error))
  }
  const row = toMemberRow(data)
  // سجل النشاط: دعوة مساعد بالبريد (معلّقة حتى الادعاء)
  void logActivity(teacherId, {
    event_type: 'member_invited',
    entity_type: 'teacher_member',
    entity_id: row.id,
    entity_label: email,
    details: { invited_via: 'email', invited_email: email },
  })
  return row
}

/** إلغاء دعوة معلّقة — حذف صفها، بشرط إضافي أنها لم تُدّعَ بعد */
export async function cancelTeamInvite(teacherId: string, inviteId: string): Promise<void> {
  const { data: before } = await db()
    .from('teacher_members')
    .select(MEMBER_COLS)
    .eq('teacher_id', teacherId)
    .eq('id', inviteId)
    .maybeSingle()
  const beforeRow = before ? toMemberRow(before) : null
  const { error } = await db()
    .from('teacher_members')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', inviteId)
    .is('user_id', null)
  if (error) throw new Error(translateDbError(error))
  void logActivity(teacherId, {
    event_type: 'member_invite_cancelled',
    entity_type: 'teacher_member',
    entity_id: inviteId,
    entity_label: beforeRow?.invited_email ?? null,
    details: beforeRow?.invited_email ? { invited_email: beforeRow.invited_email } : {},
  })
}

export interface ClaimInvitesResult {
  /** عدد الدعوات التي رُبطت وفُعّلت في هذا الاستدعاء */
  claimed: number
  /** دعوات فائضة حُذفت (عضو قائم أصلاً عند نفس المدرس) */
  skipped_duplicates: number
  teacher_ids: string[]
}

/**
 * ادعاء دعوات البريد المعلّقة للمستخدم الحالي — RPC ‏claim_teacher_invites
 * تطابق بريد JWT وحده (لا معاملات)، فهي آمنة للاستدعاء التلقائي عند كل
 * حلّ هوية. آمنة التكرار: استدعاء بلا دعوات مطابقة يعيد claimed = 0.
 */
export async function claimTeacherInvites(): Promise<ClaimInvitesResult> {
  const { data, error } = await db().rpc('claim_teacher_invites')
  if (error) throw new Error(translateDbError(error))
  const raw = (data ?? {}) as {
    claimed?: unknown
    skipped_duplicates?: unknown
    teacher_ids?: unknown
  }
  const result: ClaimInvitesResult = {
    claimed: Number(raw.claimed) || 0,
    skipped_duplicates: Number(raw.skipped_duplicates) || 0,
    teacher_ids: Array.isArray(raw.teacher_ids)
      ? raw.teacher_ids.filter((t): t is string => typeof t === 'string')
      : [],
  }
  // سجل النشاط: قبول الدعوة حدث عضوية — يُسجَّل في نطاق كل مدرس انضم له
  // المساعد، والفاعل هنا هو المساعد نفسه (جلسته الحالية)، وسياسة الإدراج
  // للمساعد تمر لأنه صار عضواً فعّالاً بفعل الادعاء نفسه.
  if (result.claimed > 0) {
    for (const hostTeacherId of result.teacher_ids) {
      void logActivity(hostTeacherId, {
        event_type: 'member_joined',
        entity_type: 'teacher_member',
        entity_label: null,
        details: { joined_via: 'email_invite_claim' },
      })
    }
  }
  return result
}

export async function updateMemberPermissions(
  teacherId: string,
  memberId: string,
  permissions: Record<string, boolean>,
): Promise<void> {
  const { error } = await db()
    .from('teacher_members')
    .update({ permissions })
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
  if (error) throw new Error(translateDbError(error))
  void logActivity(teacherId, {
    event_type: 'member_permissions_updated',
    entity_type: 'teacher_member',
    entity_id: memberId,
    details: { permissions },
  })
}

export async function removeTeamMember(teacherId: string, memberId: string): Promise<void> {
  const { data: before } = await db()
    .from('teacher_members')
    .select(MEMBER_COLS)
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
    .maybeSingle()
  const beforeRow = before ? toMemberRow(before) : null
  const { error } = await db()
    .from('teacher_members')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
  if (error) throw new Error(translateDbError(error))
  void logActivity(teacherId, {
    event_type: 'member_removed',
    entity_type: 'teacher_member',
    entity_id: memberId,
    entity_label: beforeRow?.invited_email ?? beforeRow?.user_id ?? null,
    details: {
      ...(beforeRow?.invited_email ? { invited_email: beforeRow.invited_email } : {}),
      ...(beforeRow?.user_id ? { member_user_id: beforeRow.user_id } : {}),
    },
  })
}

/**
 * إيقاف عضو فعّال — status='suspended'. سياسات المساعد في RLS تشترط
 * status='active'، فالإيقاف يقطع وصول العضو خادمياً فوراً بلا أي
 * تغيير في السياسات؛ والعضو الموقوف يبقى يشغل مقعداً في حدّ الفريق
 * (0064) لأنه قابل للتفعيل. الدعوة المعلّقة لا تُوقَف (تُلغى بدلاً
 * منها) — لذلك التحديث مقيّد بالفعّال فقط.
 */
export async function suspendTeamMember(teacherId: string, memberId: string): Promise<void> {
  const { data: before } = await db()
    .from('teacher_members')
    .select(MEMBER_COLS)
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
    .maybeSingle()
  const beforeRow = before ? toMemberRow(before) : null
  const { error } = await db()
    .from('teacher_members')
    .update({ status: 'suspended' })
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
    .eq('status', 'active')
  if (error) throw new Error(translateDbError(error))
  void logActivity(teacherId, {
    event_type: 'member_suspended',
    entity_type: 'teacher_member',
    entity_id: memberId,
    entity_label: beforeRow?.invited_email ?? beforeRow?.user_id ?? null,
    details: {
      ...(beforeRow?.invited_email ? { invited_email: beforeRow.invited_email } : {}),
      ...(beforeRow?.user_id ? { member_user_id: beforeRow.user_id } : {}),
    },
  })
}

/** تفعيل عضو موقوف — عودة status='active'، والوصول يعود معها فوراً. */
export async function reactivateTeamMember(teacherId: string, memberId: string): Promise<void> {
  const { data: before } = await db()
    .from('teacher_members')
    .select(MEMBER_COLS)
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
    .maybeSingle()
  const beforeRow = before ? toMemberRow(before) : null
  const { error } = await db()
    .from('teacher_members')
    .update({ status: 'active' })
    .eq('teacher_id', teacherId)
    .eq('id', memberId)
    .eq('status', 'suspended')
  if (error) throw new Error(translateDbError(error))
  void logActivity(teacherId, {
    event_type: 'member_reactivated',
    entity_type: 'teacher_member',
    entity_id: memberId,
    entity_label: beforeRow?.invited_email ?? beforeRow?.user_id ?? null,
    details: {
      ...(beforeRow?.invited_email ? { invited_email: beforeRow.invited_email } : {}),
      ...(beforeRow?.user_id ? { member_user_id: beforeRow.user_id } : {}),
    },
  })
}

// ---------------------------------------------------------------------------
// الدخول والتسجيل برقم الهاتف + كلمة مرور (قرار المالك 2026-12-11)
// ---------------------------------------------------------------------------
// الرقم يُطبَّع إلى E.164 في الواجهة، والتحقق من الباسورد بيحصل في
// دالة phone-login: بتجيب إيميل الحساب من رقم المدرس المسجّل، وبتتحقق
// داخل Supabase Auth — فلا مزوّد SMS ولا تكلفة، ومفيش توكن بيترجّع من
// غير تحقق صحيح. مفيش إيميل مشتق ولا حاجة لتنقية أي رسالة منه.
/** خطأ التبريد: بيحمل الثواني الباقية عشان الواجهة تعمل عدّاد تنازلي */
export class PhoneRateLimitError extends Error {
  readonly retryAfterSeconds: number

  constructor(retryAfterSeconds: number) {
    super('too_many_attempts')
    this.name = 'PhoneRateLimitError'
    this.retryAfterSeconds = retryAfterSeconds
  }
}

type FunctionErrorPayload = { error?: string; retry_after_seconds?: number }

/** يقرأ جسم رد دالة Edge الفاشلة (FunctionsHttpError) بدون رمي */
async function readFunctionError(error: unknown): Promise<FunctionErrorPayload | null> {
  const ctx = (error as { context?: Response }).context
  if (!ctx || typeof ctx.json !== 'function') return null
  try {
    const body = (await ctx.json()) as FunctionErrorPayload
    return body && typeof body === 'object' ? body : null
  } catch {
    return null
  }
}

/**
 * الدخول برقم الهاتف + كلمة المرور — من دالة phone-login وحدها.
 *
 * الدالة بتجيب إيميل الحساب من رقم المدرس المسجّل (ولازم يكون له إيميل
 * حقيقي) وبعدين تتحقق من الباسورد داخل Supabase Auth وترجّع الجلسة.
 * مفيش إيميل مشتق ولا أي مسار بيرجّع توكن من غير تحقق صحيح.
 *
 * قرار المالك 2026-12-12: التبريد ٥ محاولات / ١٠ دقايق على الرقم،
 * والرسالة بتقول للمستخدم يستنى كام دقيقة بالظبط من retry_after_seconds.
 */
export async function signInWithPhonePassword(
  phoneE164: string,
  password: string,
): Promise<void> {
  if (!phoneE164) throw new Error(t('auth.errInvalidPhone'))
  const client = db()
  const { data, error } = await client.functions.invoke('phone-login', {
    body: { phone: phoneE164, password },
  })
  if (error) {
    const payload = await readFunctionError(error)
    if (payload?.error === 'too_many_attempts') {
      const secs =
        typeof payload.retry_after_seconds === 'number' && payload.retry_after_seconds > 0
          ? payload.retry_after_seconds
          : 600
      throw new PhoneRateLimitError(Math.ceil(secs))
    }
    if (payload?.error === 'invalid_credentials') {
      throw new Error(t('auth.errPhonePasswordWrong'))
    }
    throw new Error(t('auth.errPhonePasswordFailed'))
  }
  const session = data as { access_token?: string; refresh_token?: string } | null
  if (!session?.access_token || !session.refresh_token) {
    throw new Error(t('auth.errPhonePasswordFailed'))
  }
  const { error: setErr } = await client.auth.setSession({
    access_token: session.access_token,
    refresh_token: session.refresh_token,
  })
  if (setErr) throw new Error(t('auth.errPhonePasswordFailed'))
}

// 2026-12-12 (طلب المالك 06:00): أُزيل مسار إنشاء حساب برقم فقط.
// التسجيل بقى من الإيميل حصراً (والإيميل فيه رقم اختياري)، والدخول
// بالرقم باقٍ كما هو عبر signInWithPhonePassword. أي محاولة إنشاء
// حساب مشتق من الرقم تُرفض خادمياً أيضاً (migration 0150).
