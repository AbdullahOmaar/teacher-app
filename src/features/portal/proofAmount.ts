/**
 * مبلغ إثبات الدفع (OS-2018): الخانة بتتملى بالمستحق بدل ما ولي الأمر
 * يكتبه بإيده. المنطق هنا منفصل عن الصفحة عشان يتّختبر لوحده.
 */

/** القيمة اللي تتكتب في الخانة للمستحق — صفر أو سالب = خانة فاضية */
export function proofAmountForBalance(balance: number): string {
  return Number.isFinite(balance) && balance > 0 ? String(balance) : ''
}

/**
 * هل القيمة المكتوبة مختلفة عن المستحق؟ (بمقارنة رقمية، مش نصية —
 * «400» و«400.00» نفس المبلغ). المستحق صفر = مفيش مقارنة أصلاً.
 */
export function proofDiffersFromDue(amount: string, balance: number): boolean {
  if (!(balance > 0)) return false
  const typed = Number.parseFloat(amount)
  if (!Number.isFinite(typed)) return true
  return Math.abs(typed - balance) > 0.005
}
