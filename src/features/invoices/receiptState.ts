/**
 * هل الإيصال بتاع دفعة ملغاة/معكوسة؟ (D145)
 *
 * الإيصال كان بيعرض «اتسجلت! كده الحساب مظبوط على الشعرة» و«دفعة هذا
 * الإيصال ٥٠ ج» جنب «إجمالي المدفوع ٠ ج» على فاتورة ملغاة — يعني بيقول
 * لولي الأمر إن فلوسه اتقبضت وهي مش مقبوضة. القاعدة: فاتورة ملغاة أو
 * دفعة معكوسة = إيصال ملغى، بلا احتفال وبلا مبلغ محصّل.
 */
export function isReceiptVoided(
  invoice: { status?: string | null },
  payment: { voided?: boolean | null },
): boolean {
  return invoice.status === 'voided' || Boolean(payment.voided)
}
