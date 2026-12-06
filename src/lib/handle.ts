// ===========================================================================
// اسم المستخدم العام للمدرّس (Handle) — قرار مالك 2026-11-28 (مهاجرة 0085)
//
// كل حساب مدرّس له اسم مستخدم عام فريد زي إنستجرام — حروف لاتينية
// وأرقام وشرطة سفلية ونقطة — بيظهر مكان رقم الحساب العشوائي في
// البروفايل والإعدادات وصفوف الأدمن، وهو نفسه رابط الصفحة الشخصية
// والحجز (/t/<handle>). الـUUID الداخلي زي ما هو تحت الغطا: الاسم
// طبقة عرض وهوية عامة بس.
//
// القواعد (مرآة قيود القاعدة ودوالها في 0085 حرفياً):
//   • 3–30 حرفاً، يبدأ وينتهي بحرف أو رقم، بلا نقطتين متتاليتين.
//   • يُخزَّن صغيراً دائماً — التفرد بلا حساسية لحالة الأحرف.
//   • الاسم اللي اتّخد مرة ما بيروحش لحساب تاني أبداً (شاهد دائم
//     خادمياً في teacher_handle_history) — صاحبه بس يقدر يرجع له.
//   • كلمات محجوزة ممنوعة (RESERVED_HANDLES — مرآة بذرة القاعدة).
//
// الخادم هو الحاكم الأخير دائماً (handle_availability /
// set_teacher_handle)؛ دوال هذا الملف للتحقق الفوري والاقتراح بس.
// ===========================================================================

export const HANDLE_MIN_LENGTH = 3
export const HANDLE_MAX_LENGTH = 30

/** صيغة الاسم — مرآة قيد teachers_handle_format في 0085 */
export const HANDLE_RE = /^[a-z0-9][a-z0-9._]*[a-z0-9]$/

/**
 * الكلمات المحجوزة — مرآة بذرة reserved_handles في 0085 حرفياً.
 * أي تعديل هنا لازم يقابله تعديل في البذرة (والعكس).
 */
export const RESERVED_HANDLES: ReadonlySet<string> = new Set([
  'admin', 'administrator', 'superadmin', 'sysadmin',
  'mister', 'mr', 'misterapp', 'misteracademy',
  'support', 'help', 'helpdesk', 'customerservice',
  'root', 'system', 'official', 'team', 'staff',
  'moderator', 'mod', 'manager', 'owner',
  '3a', '3aautomation', 'automation', 'platform', 'company',
  'teacher', 'teachers', 'student', 'students',
  'school', 'center', 'centre', 'academy',
  'login', 'signup', 'register', 'account', 'settings',
  'profile', 'home', 'dashboard', 'api', 'app', 'web',
  'mail', 'email', 'contact', 'about', 'terms', 'privacy',
  'security', 'billing', 'payment', 'payments', 'pricing',
  'blog', 'news', 'store', 'shop', 'booking', 'book',
  'portal', 'guardian', 'parent', 'demo', 'test', 'testing',
  'null', 'undefined', 'anonymous', 'info', 'sales',
  'marketing', 'jobs', 'careers', 'press', 'legal', 'abuse',
  'postmaster', 'webmaster', 'noreply', 'no-reply',
  'notifications', 'alerts', 'updates', 'service', 'services',
])

/**
 * تطبيع إدخال الاسم عند حدّ الادعاء/الإرسال: قصّ + صغير (القبول النهائي
 * للخادم — ودوال الخادم نفسها تعمل lower+trim).
 *
 * عقد إدخال الحقول (قرار مالك — إصلاح MR-D42): الحقل يُبقي القيمة كما
 * كتبها المستخدم حرفياً ولا ينزع أي حرف صامتاً أبداً؛ التحويل الوحيد
 * المرئي أثناء الكتابة هو الصغير (الأسماء تُخزَّن صغيرة بالتصميم).
 * أي حرف خارج [a-z0-9._] يبقى ظاهراً في الحقل ويُرفَض بـ isValidHandle
 * مع رسالة عربية — فالقيمة المفحوصة والمُدّعاة هي القيمة المرئية نفسها.
 */
export function normalizeHandleInput(raw: string): string {
  return raw.trim().toLowerCase()
}

/** هل الاسم صالح الصيغة؟ (مرآة فحص الدالتين الخادميتين) */
export function isValidHandle(handle: string): boolean {
  return (
    handle.length >= HANDLE_MIN_LENGTH &&
    handle.length <= HANDLE_MAX_LENGTH &&
    HANDLE_RE.test(handle) &&
    !handle.includes('..')
  )
}

/** هل الاسم كلمة محجوزة؟ */
export function isReservedHandle(handle: string): boolean {
  return RESERVED_HANDLES.has(handle)
}

/**
 * تزليق نص حرّ لقاعدة اسم — مرآة handle_slugify في 0085:
 * صغير → كل تتابع غير [a-z0-9._] يصير شرطة سفلية → ضغط تكرارات
 * النقاط والشرطات → قصّ الأطراف → سقف 30 حرفاً بقصّ طرفي نظيف.
 */
export function slugifyHandleBase(text: string): string {
  let v = (text ?? '').toLowerCase()
  v = v.replace(/[^a-z0-9._]+/g, '_')
  v = v.replace(/\.{2,}/g, '.')
  v = v.replace(/_{2,}/g, '_')
  v = v.replace(/^[._]+/, '')
  v = v.replace(/[._]+$/, '')
  if (v.length > HANDLE_MAX_LENGTH) {
    v = v.slice(0, HANDLE_MAX_LENGTH).replace(/[._]+$/, '')
  }
  return v
}

/** الجزء المحلي من بريد (قبل @) — مصدر الاقتراح الأول */
export function emailLocalPart(email: string): string {
  return (email ?? '').split('@')[0] ?? ''
}

/**
 * نقل صوتي مبسّط للحروف العربية → قاعدة لاتينية صالحة (MR-D121):
 * اسم عربي («أحمد محمد») كان يزلق إلى شرطة سفلية واحدة ثم يُسقط
 * كله، فيخرج التسجيل بلا اسم مستخدم إطلاقاً. الخريطة حرف بحرف +
 * حذف التشكيل والتطويل وتحويل الأرقام العربية-الهندية إلى لاتينية.
 */
const AR_TRANSLIT: Record<string, string> = {
  // الحروف مكتوبة كرموز Unicode (لا حروف عربية حرفية) حتى تبقى بوابة
  // i18n نظيفة: النص هنا بيانات تحويل لا نص عرض.
  '\u0627': 'a', '\u0623': 'a', '\u0625': 'a', '\u0622': 'a',
  '\u0671': 'a', '\u0649': 'a', '\u0629': 'a',
  '\u0628': 'b', '\u062A': 't', '\u062B': 'th', '\u062C': 'j',
  '\u062D': 'h', '\u062E': 'kh', '\u062F': 'd', '\u0630': 'dh',
  '\u0631': 'r', '\u0632': 'z', '\u0633': 's', '\u0634': 'sh',
  '\u0635': 's', '\u0636': 'd', '\u0637': 't', '\u0638': 'z',
  '\u0639': 'a', '\u063A': 'gh', '\u0641': 'f', '\u0642': 'q',
  '\u0643': 'k', '\u0644': 'l', '\u0645': 'm', '\u0646': 'n',
  '\u0647': 'h', '\u0648': 'w', '\u0624': 'w', '\u064A': 'y',
  '\u0626': 'y', '\u0621': '',
}

export function transliterateArabic(text: string): string {
  let out = ''
  for (const ch of text ?? '') {
    if (ch === '\u0640') continue
    // التشكيل (فتحة/ضمة/كسرة/شدة/سكون/تنوين…) لا يُنطق حرفاً مستقلاً
    if (/[\u064B-\u065F\u0670]/.test(ch)) continue
    const mapped = AR_TRANSLIT[ch]
    out += mapped !== undefined ? mapped : ch
  }
  return out
    .replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[\u06F0-\u06F9]/g, (d) => String(d.charCodeAt(0) - 0x06f0))
}

/**
 * مرشّحو اسم مستخدم مضمونون (MR-D121) — مرتّبون: الاسم المعروض
 * (بعد النقل الصوتي، فالاسم العربي ينتج ahmad/mohamed…)، ثم بريد،
 * ثم قاعدة احتياطية. كل مرشّح صالح الصيغة وغير محجوز، واللاحقة
 * الرقمية تولّد بدائل عند التصادم — الناتج لا يقل عن مرشّح واحد
 * طالما أن الصيغة سليمة.
 */
export function handleCandidates(name: string, email?: string | null, limit = 6): string[] {
  const bases: string[] = []
  const addBase = (raw: string) => {
    const base = slugifyHandleBase(transliterateArabic(raw ?? ''))
    if (base.length >= HANDLE_MIN_LENGTH && !bases.includes(base)) bases.push(base)
  }
  addBase(name ?? '')
  if (email) addBase(emailLocalPart(email))
  // احتياطي دائم: 'teacher' نفسه محجوز، و'teacher2' وما بعده صالح
  addBase('teacher')

  const out: string[] = []
  for (const base of bases) {
    for (let n = 1; n <= 4 && out.length < limit; n++) {
      const suffix = n === 1 ? '' : String(n)
      const stem =
        n === 1
          ? base
          : base.slice(0, HANDLE_MAX_LENGTH - suffix.length).replace(/[._]+$/, '')
      const candidate = stem + suffix
      if (
        isValidHandle(candidate) &&
        !isReservedHandle(candidate) &&
        !out.includes(candidate)
      ) {
        out.push(candidate)
      }
    }
  }
  return out
}

/**
 * اقتراحات أسماء من الاسم المعروض والبريد — مرآة أولوية التعبئة
 * الخلفية في 0085 (البريد ثم الاسم) مع لواحق رقمية عند التصادم.
 * الناتج: مرشّحون صالحون غير محجوزين، بلا تكرار، بحد أقصى 4 —
 * الإتاحة الفعلية يفحصها الخادم لكل مرشّح عند العرض.
 */
export function suggestHandles(name: string, email: string): string[] {
  const bases: string[] = []
  for (const raw of [emailLocalPart(email), transliterateArabic(name)]) {
    const base = slugifyHandleBase(raw)
    if (base.length >= HANDLE_MIN_LENGTH && !bases.includes(base)) {
      bases.push(base)
    }
  }
  if (bases.length === 0) bases.push('teacher')

  const out: string[] = []
  const push = (candidate: string) => {
    if (
      out.length < 4 &&
      isValidHandle(candidate) &&
      !isReservedHandle(candidate) &&
      !out.includes(candidate)
    ) {
      out.push(candidate)
    }
  }
  for (const base of bases) {
    push(base)
    for (const n of [2, 3]) {
      const suffix = String(n)
      push(base.slice(0, HANDLE_MAX_LENGTH - suffix.length) + suffix)
    }
  }
  return out
}

/** أسباب ردّ فحص الإتاحة الخادمي (handle_availability في 0085) */
export type HandleAvailabilityReason =
  | 'ok'
  | 'own_current'
  | 'own_released'
  | 'taken'
  | 'reserved'
  | 'invalid'

/** هل سبب الإتاحة يعني «تقدر تاخده»؟ (جديد، أو اسمك الحالي/القديم) */
export function isAvailableReason(reason: HandleAvailabilityReason): boolean {
  return reason === 'ok' || reason === 'own_current' || reason === 'own_released'
}
