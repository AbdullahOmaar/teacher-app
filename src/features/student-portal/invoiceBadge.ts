/**
 * شارة حالة الفاتورة في بوابة ولي الأمر (D144).
 *
 * الخادم بيرجّع is_paid محسوبة من الرصيد، فأي فاتورة إجماليها صفر
 * (مجموعة من غير طلاب، أو خصم ١٠٠٪) بترجع is_paid = true من غير أي
 * دفعة — والبوابة كانت بتعرض «خالصة» على فاتورة مدفعش فيها جنيه.
 * القاعدة: «خالصة» مش تظهر إلا لو فيه دفعة فعلية.
 */
export type PortalInvoiceBadge = 'voided' | 'paid' | 'nothing_due' | 'remaining'

export function portalInvoiceBadge(inv: {
  status: string
  is_paid: boolean
  total: number
  paid: number
  balance: number
}): PortalInvoiceBadge {
  if (inv.status === 'voided') return 'voided'
  if (inv.is_paid && inv.paid > 0) return 'paid'
  if (inv.total <= 0 && inv.paid <= 0) return 'nothing_due'
  return 'remaining'
}

/**
 * ملخص «الموقف المالي» في البوابة (D144): «مسدد» مش تظهر لمجرد إن الرصيد
 * صفر — كل الفواتير ملغاة أو إجماليها صفر معناها «مفيش مستحق»، مش إن
 * ولي الأمر دفع. «مسدد» بتحتاج دفعة فعلية على فاتورة غير ملغاة.
 */
export type PortalSummaryState = 'due' | 'paid' | 'no_invoices' | 'no_dues'

export function portalSummaryState(o: {
  balance: number
  invoices: { status: string; paid: number; total: number; is_paid: boolean }[]
}): PortalSummaryState {
  const live = o.invoices.filter((i) => i.status !== 'voided')
  if (o.balance > 0) return 'due'
  if (live.length === 0) return o.invoices.length === 0 ? 'no_invoices' : 'no_dues'
  if (live.some((i) => i.paid > 0)) return 'paid'
  return 'no_dues'
}
