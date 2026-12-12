// ============================================================================
// أرقام الموبايل المصرية + علم قناة التفعيل عبر واتساب (P5-3 — 3A-300)
// ----------------------------------------------------------------------------
// التطبيع لصيغة E.164 يتم في العميل قبل أي طلب OTP حتى تصل الدالة
// والخادم رقماً واحداً مضبوطاً دائماً. بادئات الموبايل المصرية فقط
// (010/011/012/015) — الخطوط الأرضية والأرقام الأجنبية تُرفض هنا
// برسالة ودّية بدل فشل غامض عند الخادم.
// ============================================================================

/**
 * علم قناة الدخول برقم الهاتف (OTP عبر واتساب): مقفل افتراضياً ولا
 * يُفتح إلا بضبط VITE_WHATSAPP_OTP_ENABLED=true في بيئة البناء بعد
 * اكتمال أصول Meta عند المالك (WHATSAPP-OTP-DESIGN.md ‏§٧/§٨).
 * عند قفله لا يتغيّر أي سلوك مرئي في صفحة الدخول إطلاقاً.
 */
export const WHATSAPP_OTP_ENABLED =
  import.meta.env.VITE_WHATSAPP_OTP_ENABLED === 'true'

/**
 * قراءة علم الدخول برقم الهاتف عبر SMS (بند المالك 10 — 2026-12-02)
 * من بيئة البناء — نقية وقابلة للاختبار على نمط captchaConfig.
 * المسار مختلف عن OTP واتساب فوق: مصادقة هاتف Supabase الأصلية
 * (signInWithOtp بقناة sms عبر مزوّد SMS مضبوط على المشروع) —
 * دخول **وتسجيل** برقم الهاتف نفسه (shouldCreateUser=true)، فيسقط
 * المسجّل الجديد في نفس عقد ما بعد التسجيل (إنشاء الملف عبر RPC
 * البوابة 0057 ← بوابة التفعيل 0091 ← تعيين الباقة من الأدمن) —
 * انظر docs/PHONE-SIGNIN.md.
 */
export function phoneSignInEnabledFromEnv(
  env: Record<string, unknown> = import.meta.env as Record<string, unknown>,
): boolean {
  return env.VITE_PHONE_SIGNIN_ENABLED === 'true'
}

/**
 * علم الدخول/التسجيل برقم الهاتف عبر SMS: مقفل افتراضياً ولا يُفتح
 * إلا بضبط VITE_PHONE_SIGNIN_ENABLED=true في بيئة البناء بعد خطوة
 * المزوّد على المشروع (تفعيل Phone + مزوّد SMS — على الديمو بأرقام
 * اختبار OTP ثابتة بلا أي إرسال فعلي، وفي الإنتاج بمزوّد مموّل:
 * خطوة مدفوعة محفوظة لقرار بوس — docs/PHONE-SIGNIN.md). عند قفله
 * لا يتغيّر أي سلوك مرئي في صفحة الدخول إطلاقاً.
 */
export const PHONE_SIGNIN_ENABLED = phoneSignInEnabledFromEnv()

/**
 * علم قناة التأكيد عبر واتساب (3A-905 — تجهيز فقط، بلا إرسال):
 * مقفل افتراضياً، ويُفتح بضبط
 * ‏VITE_WHATSAPP_VERIFICATION_ENABLED=true في بيئة البناء فقط بعد
 * اكتمال أصول Meta عند المالك (رقم منصة + قالب Authentication) وقرار
 * ‏Q4. عند قفله لا يظهر قسم رقم التأكيد في بطاقة واتساب إطلاقاً —
 * العلم بوابة عرض للقناة وحدها، لا تفعيل للنظام: التفعيل الحقيقي
 * بيد أدمن المنصة عبر مفاتيح الاستحقاق (0060)، وواجهته في الخطوة 7
 * من خطة الأدمن.
 */
export const WHATSAPP_VERIFICATION_CHANNEL_ENABLED =
  import.meta.env.VITE_WHATSAPP_VERIFICATION_ENABLED === 'true'

/**
 * علم استرداد كلمة السر برمز واتساب (3A-927): مقفل افتراضياً، ولا
 * يُفتح إلا بضبط VITE_WHATSAPP_RECOVERY_ENABLED=true في بيئة البناء
 * بعد اكتمال تفعيل قناة المنصة خادمياً (أسرار Meta للمنصة + علم
 * ‏WHATSAPP_RECOVERY_ENABLED عند الدالة — docs/WHATSAPP-RECOVERY.md).
 * عند قفله لا يظهر خيار الاسترداد بواتساب في صفحة الاسترداد إطلاقاً
 * ويبقى الاسترداد بالإيميل هو المسار الوحيد كما هو اليوم.
 */
export const WHATSAPP_RECOVERY_ENABLED =
  import.meta.env.VITE_WHATSAPP_RECOVERY_ENABLED === 'true'

/** الجزء الوطني من رقم موبايل مصري: 10 أرقام تبدأ بـ 1 وبادئة صحيحة */
const EG_NATIONAL_RE = /^1[0125]\d{8}$/

/**
 * تحويل الأرقام العربية المشرقية (٠-٩ U+0660–U+0669) والممتدة (۰-۹
 * ‏U+06F0–U+06F9) إلى أرقام لاتينية — دفعة 11 (140): الأرقام العربية
 * ليست أرقاماً ASCII فأي تطبيع بـ ‎\D كان يحذفها صامتة، فيُرفض الرقم
 * كله بدل قبوله. التحويل هنا أولاً في كل مسار تطبيع موبايل.
 */
export function toLatinDigits(value: string): string {
  return value
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x6f0))
}

/**
 * تطبيع رقم مصري مكتوب بأي صيغة شائعة إلى E.164 ‎(+20XXXXXXXXXX)‎:
 * يقبل 01xxxxxxxxx ‏، ‎+20…‎ ‏، 0020… ‏، 20… ‏، أو الجزء الوطني وحده،
 * مع مسافات/شرطات/أقواس — وأرقام عربية مشرقية أو ممتدة (140) تُحوَّل
 * للاتينية أولاً. يعيد null لأي رقم غير صالح.
 */
export function normalizeEgyptianPhone(raw: string): string | null {
  let digits = toLatinDigits(raw).replace(/[\s\-()]/g, '')
  if (digits.startsWith('+')) digits = digits.slice(1)
  if (!/^\d+$/.test(digits)) return null

  let national: string
  if (digits.startsWith('0020')) national = digits.slice(4)
  else if (digits.startsWith('20') && digits.length === 12) national = digits.slice(2)
  else if (digits.startsWith('0') && digits.length === 11) national = digits.slice(1)
  else if (digits.length === 10) national = digits
  else return null

  if (!EG_NATIONAL_RE.test(national)) return null
  return `+20${national}`
}

/** هل الرقم (بأي صيغة إدخال) رقم موبايل مصري صالح؟ */
export function isValidEgyptianMobile(raw: string): boolean {
  return normalizeEgyptianPhone(raw) !== null
}

/**
 * الصيغة المحلية الموحدة للتخزين (01xxxxxxxxx — 11 رقماً) — دفعة 11
 * (177): تقبل كل صيغ الإدخال التي يقبلها normalizeEgyptianPhone، ومنها
 * الجزء الوطني وحده بلا صفر أول (10 أرقام تبدأ بـ 1 — مثلاً 1000000098)
 * فيُستعاد الصفر المفقود. تعيد null لأي رقم غير صالح.
 */
export function normalizeEgyptianLocal(raw: string): string | null {
  const e164 = normalizeEgyptianPhone(raw)
  if (!e164) return null
  return `0${e164.slice(3)}`
}

/**
 * تطبيع موبايل لصيغة التخزين الموحدة عند الحفظ: الفارغ يُترك كما هو
 * (الحقل اختياري)، وغير الصالح بعد التطبيع يُترك خاماً ليرفضه التحقق
 * برسالة عربية بدل أن يُكتب مشوّهاً (عائلة MR-D6/MR-D44).
 */
export function normalizeStoredPhone(raw: string | null): string | null {
  if (raw == null || raw.trim() === '') return raw
  return normalizeEgyptianLocal(raw) ?? raw
}

/**
 * مدقق موبايل مصري مشترك (MR-D44/MR-D53 — التحقق من رقم الموبايل في
 * كل مسارات الكتابة): يفوّض إلى normalizeEgyptianLocal (دفعة 11) —
 * الأرقام العربية المشرقية (٠-٩) والممتدة (۰-۹) تُحوَّل للاتينية أولاً،
 * وتُقبل كل صيغ الإدخال التي يقبلها normalizeEgyptianPhone (01… / +20… /
 * ‏0020… / 20… / الجزء الوطني وحده، مع مسافات/شرطات/أقواس).
 * يعيد الصيغة الموحدة للتخزين 01xxxxxxxxx أو null لغير الصالح —
 * والفارغ أيضاً null (الحقل اختياري فيميّز المتصل الفارغ قبل النداء).
 */
export function validateEgyptianMobile(raw: string): string | null {
  return normalizeEgyptianLocal(raw)
}

// ============================================================================
// الدخول برقم الهاتف + كلمة مرور بلا SMS (قرار المالك 2026-12-11)
// ----------------------------------------------------------------------------
// Supabase لا تسمح بتفعيل مزوّد الهاتف دون مزوّد SMS مدفوع. البديل
// المجاني المعتمد: يُشتق من الرقم بريد داخلي ثابت
// (`<أرقام E.164>@phone.mister.app`) ويُستعمل مع signUp /
// signInWithPassword العاديين، والرقم يُمرَّر إلى نفس RPC إنشاء ملف
// المدرس. البريد المشتق تفصيل تنفيذي داخلي: لا يُعرض في أي شاشة ولا
// يُترك في أي رسالة خطأ (انظر stripDerivedPhoneEmail).
// ============================================================================

/** نطاق البريد الداخلي المشتق من أرقام الهواتف */
export const PHONE_EMAIL_DOMAIN = 'phone.mister.app'

/**
 * علم إظهار تاب «رقم التليفون» — **مقفول افتراضياً**، ويُفتح بـ'true'
 * فقط (قرار المالك 2026-12-12): التاب بيظهر بس في بيئة اتحدد فيها
 * VITE_PHONE_PASSWORD_ENABLED=true صراحةً (الديمو)، وبيئة البرودكشن
 * مالهاش المتغير فتفضل مقفولة. الدخول نفسه بيدخل من دالة phone-login
 * اللي بتجيب الحساب من رقم المدرس المسجّل وبتشترط إيميل حقيقي.
 */
export function phonePasswordEnabledFromEnv(
  env: Record<string, unknown> = import.meta.env as Record<string, unknown>,
): boolean {
  return env.VITE_PHONE_PASSWORD_ENABLED === 'true'
}

/**
 * مفاتيح ليب وplaceholder خانة الدخول الواحدة حسب العلم: لو مسار الرقم
 * مقفول (البرودكشن) الخانة تقول «البريد الإلكتروني» — ما نوعدش بخانة
 * رقم مش شغالة. لو مفتوح (الديمو) تقول «الإيميل أو رقم الموبايل».
 * النصوص كلها من القاموس (بوابة i18n) — الدالة ترجّع مفاتيح فقط.
 */
export function identifierFieldLabels(enabled: boolean): {
  labelKey: 'auth.identifierLabel' | 'auth.emailLabel'
  /** null يعني placeholder لاتيني ثابت (you@example.com) */
  placeholderKey: 'auth.identifierPlaceholder' | null
} {
  return enabled
    ? { labelKey: 'auth.identifierLabel', placeholderKey: 'auth.identifierPlaceholder' }
    : { labelKey: 'auth.emailLabel', placeholderKey: null }
}

/** الحالة الحيّة لعلم تاب رقم التليفون */
export const PHONE_PASSWORD_ENABLED = phonePasswordEnabledFromEnv()

const DERIVED_EMAIL_RE = new RegExp(`\\d{6,}@${PHONE_EMAIL_DOMAIN.replace(/\./g, '\\.')}`, 'gi')

/**
 * البريد الداخلي المشتق من رقم E.164 مصري (+20 + 10 أرقام).
 * أي رقم آخر يرجع null — لا اشتقاق تخميني.
 */
export function derivePhoneEmail(e164: string | null | undefined): string | null {
  if (!e164) return null
  const digits = e164.replace(/\D/g, '')
  if (!digits.startsWith('20') || digits.length !== 12) return null
  return `${digits}@${PHONE_EMAIL_DOMAIN}`
}

/** إزالة أي بريد مشتق من نص قبل عرضه للمستخدم */
export function stripDerivedPhoneEmail(text: string): string {
  return text.replace(DERIVED_EMAIL_RE, '').replace(/\s{2,}/g, ' ').trim()
}
