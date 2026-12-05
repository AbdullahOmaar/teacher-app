import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ClosingFormSheet } from './ClosingFormSheet'
import type { DaySummary } from './cashboxApi'

// الإغلاق اليومي (MR-D86 — جولة زين 2026-12-03): المعدود الفاضي/الضخم
// كان بيقابل «خطأ غير متوقع» والسالب/غير الرقمي كان بيقابل صمتاً.
// الاختبارات بتقفل على سبب مصمم لكل حالة وإن الحفظ ما بيحصلش.
const mut = vi.hoisted(() => ({ upsert: vi.fn() }))

vi.mock('./cashboxHooks', () => ({
  useUpsertDailyClosing: () => ({ mutate: mut.upsert, isPending: false }),
}))

const summary: DaySummary = {
  date: '2026-12-03',
  cash: 500,
  electronic: 300,
  total: 800,
  paymentCount: 4,
  reversalCount: 0,
  byMethod: { cash: 500, vodafone_cash: 300, instapay: 0, bank_transfer: 0 },
  expenses: 0,
  expensesCount: 0,
  net: 800,
}

function renderClosing() {
  return render(
    <ClosingFormSheet
      teacherId="t-1"
      summary={summary}
      closing={null}
      onClose={() => undefined}
      onSaved={() => undefined}
    />,
  )
}

describe('ClosingFormSheet — تحقق المعدود', () => {
  beforeEach(() => vi.clearAllMocks())
  afterEach(() => cleanup())

  it('معدود نقدي فاضٍ عند الحفظ: «المبلغ مطلوب» وبلا حفظ', () => {
    renderClosing()
    fireEvent.submit(document.getElementById('closing-form') as HTMLElement)
    expect(screen.getByText('المبلغ مطلوب')).toBeTruthy()
    expect(mut.upsert).not.toHaveBeenCalled()
  })

  it('معدود ضخم: «أكبر من الحد المسموح به» بدل الخطأ العام وبلا حفظ', () => {
    renderClosing()
    const cash = screen.getByPlaceholderText('500')
    fireEvent.change(cash, { target: { value: '99999999999999' } })
    expect(screen.getByText('المبلغ أكبر من الحد المسموح به')).toBeTruthy()
    fireEvent.submit(document.getElementById('closing-form') as HTMLElement)
    expect(mut.upsert).not.toHaveBeenCalled()
  })

  it('معدود سالب: «لا يمكن أن يكون سالباً» وبلا حفظ', () => {
    renderClosing()
    const cash = screen.getByPlaceholderText('500')
    fireEvent.change(cash, { target: { value: '-10' } })
    expect(screen.getByText('المبلغ لا يمكن أن يكون سالباً')).toBeTruthy()
    fireEvent.submit(document.getElementById('closing-form') as HTMLElement)
    expect(mut.upsert).not.toHaveBeenCalled()
  })

  it('معدود صالح (والصفر عدّ مقبول) بيتحفظ', () => {
    renderClosing()
    const cash = screen.getByPlaceholderText('500')
    fireEvent.change(cash, { target: { value: '0' } })
    fireEvent.submit(document.getElementById('closing-form') as HTMLElement)
    expect(mut.upsert).toHaveBeenCalledTimes(1)
    expect(mut.upsert.mock.calls[0][0]).toMatchObject({
      input: { counted_cash: 0, counted_electronic: 300 },
    })
  })
})
