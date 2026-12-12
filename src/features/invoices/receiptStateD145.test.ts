import { describe, expect, it } from 'vitest'
import { isReceiptVoided } from './receiptState'

describe('isReceiptVoided (D145)', () => {
  it('فاتورة ملغاة = إيصال ملغى', () => {
    expect(isReceiptVoided({ status: 'voided' }, { voided: false })).toBe(true)
  })
  it('دفعة معكوسة = إيصال ملغى', () => {
    expect(isReceiptVoided({ status: 'active' }, { voided: true })).toBe(true)
  })
  it('دفعة سليمة على فاتورة نشطة = إيصال عادي', () => {
    expect(isReceiptVoided({ status: 'active' }, { voided: false })).toBe(false)
  })
})
