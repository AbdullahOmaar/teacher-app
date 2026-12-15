/**
 * علامة «عملية شغالة» في تخزين الجلسة (QA-3).
 *
 * المشكلة: إعادة تحميل الصفحة وسط «تسجيل الدفعة وإصدار الإيصال» أو وسط
 * «إصدار فواتير الشهر» كانت بتلغي الطلب وتسيبه غير مسجّل، وبعد الرجوع
 * مفيش أي حاجة بتقول للمدرس إن العملية ما تمتش — فيفتكر إنه سجّلها.
 *
 * الحل: قبل الإرسال بنحط علامة (kind + وقت) في sessionStorage، وبنمسحها
 * لما الطلب ينجح. لما الشاشة تفتح تاني، وجود العلامة معناه إن الصفحة
 * اتعملها تحميل والطلب ما وصلش لآخره ⇒ نعرض تنبيه «العملية ما تمتش».
 *
 * حدود مقصودة:
 * - العلامة في sessionStorage لا localStorage: تخص التاب ده، ومبتفضلش
 *   بعد قفل المتصفح.
 * - العلامة الأقدم من ساعة بتُهمَل (جلسة قديمة ما تزعجش المستخدم بعدين).
 * - أي فشل في التخزين (وضع خاص/حجب) بيتساب بصمت — الحارس ده إرشادي
 *   وممنوع يكسر الإرسال نفسه.
 */

const KEY = 'mister.pendingOp'
const MAX_AGE_MS = 60 * 60 * 1000

export type PendingOpKind = 'payment' | 'issueInvoices'

export function markPendingOp(kind: PendingOpKind): void {
  try {
    sessionStorage.setItem(KEY, JSON.stringify({ kind, at: Date.now() }))
  } catch {
    // تخزين محجوب: التنبيه بيضيع، والإرسال بيكمل عادي
  }
}

export function clearPendingOp(): void {
  try {
    sessionStorage.removeItem(KEY)
  } catch {
    // تجاهل
  }
}

/**
 * يقرأ العلامة ويمسحها في نفس الخطوة (تُستهلك مرة واحدة). بيرجع true
 * فقط لو العلامة من نفس النوع وحديثة — وغير كده بيمسحها ويرجع false
 * حتى ما تفضلش علامة قديمة عالقة تطلع تنبيه غلط بعدين.
 */
export function consumePendingOp(kind: PendingOpKind): boolean {
  try {
    const raw = sessionStorage.getItem(KEY)
    if (!raw) return false
    sessionStorage.removeItem(KEY)
    const parsed = JSON.parse(raw) as { kind?: unknown; at?: unknown }
    if (!parsed || parsed.kind !== kind) return false
    if (typeof parsed.at !== 'number' || Date.now() - parsed.at > MAX_AGE_MS) return false
    return true
  } catch {
    return false
  }
}
