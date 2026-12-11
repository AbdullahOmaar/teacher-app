import { describe, expect, it } from 'vitest'

import { proofAmountForBalance, proofDiffersFromDue } from './proofAmount'

// ===========================================================================
// OS-2018: خانة مبلغ إثبات الدفع تتملى بالمستحق
// ===========================================================================
describe('proofAmountForBalance — القيمة الابتدائية للخانة', () => {
  it('بتحط المستحق لما يكون موجب', () => {
    expect(proofAmountForBalance(400)).toBe('400')
    expect(proofAmountForBalance(60.5)).toBe('60.5')
  })

  it('بتسيب الخانة فاضية لما مفيش مستحق', () => {
    expect(proofAmountForBalance(0)).toBe('')
    expect(proofAmountForBalance(-50)).toBe('')
    expect(proofAmountForBalance(Number.NaN)).toBe('')
  })
})

describe('proofDiffersFromDue — هل المكتوب مختلف عن المستحق', () => {
  it('مفيش اختلاف لو نفس المبلغ ولو بصيغة مختلفة', () => {
    expect(proofDiffersFromDue('400', 400)).toBe(false)
    expect(proofDiffersFromDue('400.00', 400)).toBe(false)
    expect(proofDiffersFromDue('400.004', 400)).toBe(false)
  })

  it('بيقول مختلف لما المبلغ يختلف أو الخانة تتفضى', () => {
    expect(proofDiffersFromDue('300', 400)).toBe(true)
    expect(proofDiffersFromDue('', 400)).toBe(true)
    expect(proofDiffersFromDue('abc', 400)).toBe(true)
  })

  it('مفيش مقارنة لما المستحق صفر', () => {
    expect(proofDiffersFromDue('400', 0)).toBe(false)
    expect(proofDiffersFromDue('', 0)).toBe(false)
  })
})
