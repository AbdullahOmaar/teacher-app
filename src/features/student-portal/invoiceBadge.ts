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
