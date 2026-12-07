import { describe, expect, it } from 'vitest'
import { portalInvoiceBadge, portalSummaryState } from './invoiceBadge'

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

describe('portalSummaryState (D144)', () => {
  const inv = (over: Partial<{ status: string; paid: number; total: number; is_paid: boolean }>) => ({
    status: 'active',
    paid: 0,
    total: 200,
    is_paid: false,
    ...over,
  })

  it('كل الفواتير ملغاة = مفيش مستحق، مش مسدد', () => {
    expect(
      portalSummaryState({ balance: 0, invoices: [inv({ status: 'voided' }), inv({ status: 'voided' })] }),
    ).toBe('no_dues')
  })

  it('فاتورة صفرية من غير دفع = مفيش مستحق', () => {
    expect(
      portalSummaryState({ balance: 0, invoices: [inv({ total: 0, is_paid: true })] }),
    ).toBe('no_dues')
  })

  it('دفعة فعلية = مسدد', () => {
    expect(
      portalSummaryState({ balance: 0, invoices: [inv({ paid: 200, is_paid: true })] }),
    ).toBe('paid')
  })

  it('رصيد متبقي = مستحق', () => {
    expect(portalSummaryState({ balance: 200, invoices: [inv({})] })).toBe('due')
  })

  it('مفيش فواتير خالص', () => {
    expect(portalSummaryState({ balance: 0, invoices: [] })).toBe('no_invoices')
  })
})
