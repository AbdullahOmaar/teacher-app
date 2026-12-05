import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ExpenseFormSheet, RecurringFormSheet } from './sheets'

// مبلغ المصروف/القالب (MR-D87/MR-D89 — جولة زين 2026-12-03): الإدخال
// غير الصالح كان بيقابل تعطيلاً صامتاً للزرار أو خطأً عاماً. الاختبارات
// دي بتقفل على إن كل حالة ليها رسالتها المصممة وإن الحفظ ما بيحصلش.
const mut = vi.hoisted(() => ({
  createExpense: vi.fn(),
  updateExpense: vi.fn(),
  createRecurring: vi.fn(),
  updateRecurring: vi.fn(),
}))

vi.mock('./hooks', () => ({
  useCreateExpense: () => ({ mutate: mut.createExpense, isPending: false }),
  useUpdateExpense: () => ({ mutate: mut.updateExpense, isPending: false }),
  useCreateRecurring: () => ({ mutate: mut.createRecurring, isPending: false }),
  useUpdateRecurring: () => ({ mutate: mut.updateRecurring, isPending: false }),
}))

function renderExpense() {
  return render(
    <ExpenseFormSheet
      teacherId="t-1"
      onClose={() => undefined}
      onSaved={() => undefined}
      defaultDate="2026-12-03"
    />,
  )
}

function renderRecurring() {
  return render(
    <RecurringFormSheet teacherId="t-1" onClose={() => undefined} onSaved={() => undefined} />,
  )
}

describe('ExpenseFormSheet — تحقق المبلغ', () => {
  beforeEach(() => vi.clearAllMocks())
  afterEach(() => cleanup())

  it('مبلغ سالب: رسالة «لازم يكون أكبر من صفر» ظاهرة وبلا حفظ', () => {
    renderExpense()
    fireEvent.change(screen.getByPlaceholderText('0'), { target: { value: '-5' } })
    expect(screen.getByText('المبلغ لازم يكون أكبر من صفر')).toBeTruthy()
    fireEvent.submit(document.getElementById('expense-form') as HTMLElement)
    expect(mut.createExpense).not.toHaveBeenCalled()
  })

  it('مبلغ فاضٍ عند الحفظ: «المبلغ مطلوب» وبلا حفظ', () => {
    renderExpense()
    fireEvent.submit(document.getElementById('expense-form') as HTMLElement)
    expect(screen.getByText('المبلغ مطلوب')).toBeTruthy()
    expect(mut.createExpense).not.toHaveBeenCalled()
  })

  it('مبلغ ضخم فوق سقف المخطط: «أكبر من الحد المسموح به» وبلا حفظ', () => {
    renderExpense()
    fireEvent.change(screen.getByPlaceholderText('0'), { target: { value: '99999999999999' } })
    expect(screen.getByText('المبلغ أكبر من الحد المسموح به')).toBeTruthy()
    fireEvent.submit(document.getElementById('expense-form') as HTMLElement)
    expect(mut.createExpense).not.toHaveBeenCalled()
  })

  it('مبلغ صالح بيتحفظ زي ما هو', () => {
    renderExpense()
    fireEvent.change(screen.getByPlaceholderText('0'), { target: { value: '250' } })
    fireEvent.submit(document.getElementById('expense-form') as HTMLElement)
    expect(mut.createExpense).toHaveBeenCalledTimes(1)
    expect(mut.createExpense.mock.calls[0][0]).toMatchObject({ amount: 250 })
  })
})

describe('RecurringFormSheet — تحقق مبلغ القالب', () => {
  beforeEach(() => vi.clearAllMocks())
  afterEach(() => cleanup())

  it('مبلغ صفر: رسالة مصممة بدل الرفض الصامت وبلا حفظ', () => {
    renderRecurring()
    fireEvent.change(screen.getByPlaceholderText('0'), { target: { value: '0' } })
    expect(screen.getByText('المبلغ لازم يكون أكبر من صفر')).toBeTruthy()
    fireEvent.submit(document.getElementById('recurring-form') as HTMLElement)
    expect(mut.createRecurring).not.toHaveBeenCalled()
  })

  it('مبلغ صالح بيتحفظ', () => {
    renderRecurring()
    fireEvent.change(screen.getByPlaceholderText('0'), { target: { value: '1200' } })
    fireEvent.submit(document.getElementById('recurring-form') as HTMLElement)
    expect(mut.createRecurring).toHaveBeenCalledTimes(1)
    expect(mut.createRecurring.mock.calls[0][0]).toMatchObject({ amount: 1200 })
  })
})
