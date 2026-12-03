import { normalizeArabicNumberText } from '../../lib/digits'

// ---------------------------------------------------------------------------
// تحقق مبالغ المال المشترك (MR-D86/MR-D87/MR-D89 — جولة زين الأخيرة على
// بناء 2.0.0، 2026-12-03): كل مبلغ يمر من هنا قبل أي حفظ، وكل حالة غير
// صالحة لها سبب مصمم محدد — لا «خطأ غير متوقع» ولا رفض صامت ولا حفظ
// لقيمة متحوّلة بصمت. الحد الأعلى هو سقف numeric(12,2) الذي تُبنى عليه
// أعمدة المال في المخطط — فوقه كانت القاعدة ترفض بخطأ عام.
// الأرقام العربية تُطبَّع أولاً (نفس قاعدة الدرجات D80) فلا تُرفض صيغة
// كتابة سليمة، وNumber() الصارم يرفض «12ab» بدل قصّها إلى 12 كما كان
// يفعل parseFloat.
// ---------------------------------------------------------------------------

/** سقف أعمدة المال في المخطط — numeric(12,2) */
export const MAX_MONEY_AMOUNT = 9_999_999_999.99

export type AmountErrorKind = 'required' | 'invalid' | 'notPositive' | 'negative' | 'tooLarge'

/**
 * يفحص نص مبلغ خام ويعيد نوع الخطأ أو null عند السلامة.
 * allowZero لمبالغ «المعدود» في الإغلاق اليومي (الصفر عدّ حقيقي) —
 * وبدونها المبلغ لازم يكون أكبر من صفر (مصروف/قالب).
 */
export function amountError(raw: string, opts?: { allowZero?: boolean }): AmountErrorKind | null {
  const s = normalizeArabicNumberText(raw).trim()
  if (s === '') return 'required'
  const n = Number(s)
  if (!Number.isFinite(n)) return 'invalid'
  if (opts?.allowZero) {
    if (n < 0) return 'negative'
  } else if (n <= 0) {
    return 'notPositive'
  }
  if (n > MAX_MONEY_AMOUNT) return 'tooLarge'
  return null
}

/** القيمة الرقمية لمبلغ خام أو null إن لم يكن رقماً منتهياً — تُستخدم بعد ثبوت السلامة */
export function parseAmount(raw: string): number | null {
  const s = normalizeArabicNumberText(raw).trim()
  if (s === '') return null
  const n = Number(s)
  return Number.isFinite(n) ? n : null
}

/** خريطة نوع الخطأ إلى مفتاح رسالته المصممة */
export const AMOUNT_ERROR_KEY = {
  required: 'money.amountRequired',
  invalid: 'money.amountInvalid',
  notPositive: 'money.amountMustBePositive',
  negative: 'money.amountNegative',
  tooLarge: 'money.amountTooLarge',
} as const
