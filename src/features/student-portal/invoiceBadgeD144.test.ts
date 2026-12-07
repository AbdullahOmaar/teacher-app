import { describe, expect, it } from 'vitest'
import { portalInvoiceBadge } from './invoiceBadge'

const base = { status: 'active', is_paid: false, total: 200, paid: 0, balance: 200 }

describe('portalInvoiceBadge (D144)', () => {
  it('فاتورة مدفوعة فعلاً تظهر خالصة', () => {
    expect(portalInvoiceBadge({ ...base, is_paid: true, paid: 200, balance: 0 })).toBe('paid')
  })

  it('فاتورة إجماليها صفر من غير دفع ما تقولش خالصة', () => {
    expect(portalInvoiceBadge({ ...base, is_paid: true, total: 0, paid: 0, balance: 0 })).toBe(
      'nothing_due',
    )
  })

  it('دفعة جزئية تفضل متبقي', () => {
    expect(portalInvoiceBadge({ ...base, paid: 75, balance: 125 })).toBe('remaining')
  })

  it('الملغاة تسبق أي حالة تانية', () => {
    expect(portalInvoiceBadge({ ...base, status: 'voided', is_paid: true, paid: 50, balance: 0 })).toBe(
      'voided',
    )
  })

  it('فاتورة عليها مبلغ من غير دفع تفضل متبقي', () => {
    expect(portalInvoiceBadge(base)).toBe('remaining')
  })
})
