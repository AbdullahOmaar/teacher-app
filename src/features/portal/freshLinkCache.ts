// ===========================================================================
// ذاكرة الرابط الطازج على الجهاز (OS-2015)
// ---------------------------------------------------------------------------
// القاعدة بتحفظ بصمة الرابط (hash) مش نصه، فالسيرفر مش يقدر يعرض الرابط تاني
// بعد ما الشيت يتقفل. قبل كده كان الرابط يضيع بمجرد إغلاق الشيت — والمدرس لو
// نسخه غلط لازم يولّد واحد جديد (وروابط قديمة تفضل شغالة وتتلخبط).
// الحل: نحفظ الرابط في sessionStorage على جهاز المدرس نفسه، فيرجع ينسخه أو
// يبعته طول ما التاب مفتوح. القيمة حساسة (رابط دخول ولي الأمر)، فبتُمسح
// تلقائياً بقفل التاب، وبتُمسح يدوياً بزر في الشيت.
// ===========================================================================

export interface CachedPortalLink {
  link: string
  days: number
  at: number
}

const KEY_PREFIX = 'portal:freshLink:'

function keyFor(studentId: string): string {
  return `${KEY_PREFIX}${studentId}`
}

/** قراءة الرابط المحفوظ لطالب — null لو مفيش أو التخزين مقفول */
export function readFreshLink(studentId: string): CachedPortalLink | null {
  try {
    const raw = window.sessionStorage.getItem(keyFor(studentId))
    if (!raw) return null
    const parsed = JSON.parse(raw) as Partial<CachedPortalLink>
    if (typeof parsed.link !== 'string' || !parsed.link) return null
    return {
      link: parsed.link,
      days: typeof parsed.days === 'number' ? parsed.days : 0,
      at: typeof parsed.at === 'number' ? parsed.at : 0,
    }
  } catch {
    return null
  }
}

/** حفظ الرابط بعد التوليد — الفشل صامت (وضع خاص/تخزين ممتلئ) */
export function writeFreshLink(studentId: string, value: CachedPortalLink): void {
  try {
    window.sessionStorage.setItem(keyFor(studentId), JSON.stringify(value))
  } catch {
    /* التخزين مش متاح — الشيت يشتغل بنفس سلوكه القديم */
  }
}

/** مسح الرابط من الجهاز (زر «امسح الرابط من الجهاز») */
export function clearFreshLink(studentId: string): void {
  try {
    window.sessionStorage.removeItem(keyFor(studentId))
  } catch {
    /* لا شيء */
  }
}
