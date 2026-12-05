import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { SupplierFormSheet } from './ledgerSheets'

// هاتف المورد (MR-D85 — جولة زين 2026-12-03): «12ab» كانت بتتحفظ خاماً.
// الاختبارات بتقفل على الرفض برسالة المدقق المشترك وإن الصالح بيتحفظ
// بصيغة التخزين الموحدة.
const mut = vi.hoisted(() => ({ create: vi.fn(), update: vi.fn() }))

vi.mock('./ledgerHooks', () => ({
  useSuppliers: () => ({ data: [], isPending: false }),
  useCreatePurchase: () => ({ mutate: vi.fn(), isPending: false }),
  useCreateSale: () => ({ mutate: vi.fn(), isPending: false }),
  useCreateSupplier: () => ({ mutate: mut.create, isPending: false }),
  useUpdateSupplier: () => ({ mutate: mut.update, isPending: false }),
  useRecordPurchasePayment: () => ({ mutate: vi.fn(), isPending: false }),
  useUpdateSaleCollected: () => ({ mutate: vi.fn(), isPending: false }),
}))

vi.mock('../students/hooks', () => ({
  useStudents: () => ({ data: [], isPending: false }),
}))

function renderSupplier() {
  return render(
    <SupplierFormSheet teacherId="t-1" onClose={() => undefined} onSaved={() => undefined} />,
  )
}

function fields() {
  const inputs = document.querySelectorAll<HTMLInputElement>('#supplier-form input')
  return { name: inputs[0], phone: inputs[1] }
}

describe('SupplierFormSheet — تحقق الهاتف', () => {
  beforeEach(() => vi.clearAllMocks())
  afterEach(() => cleanup())

  it('هاتف «12ab»: رسالة المدقق المشترك وبلا حفظ', () => {
    renderSupplier()
    const { name, phone } = fields()
    fireEvent.change(name, { target: { value: 'مطبعة النور' } })
    fireEvent.change(phone, { target: { value: '12ab' } })
    fireEvent.submit(document.getElementById('supplier-form') as HTMLElement)
    expect(
      screen.getByText('رقم هاتف المورد لازم يكون رقم موبايل مصري صحيح (010/011/012/015)'),
    ).toBeTruthy()
    expect(mut.create).not.toHaveBeenCalled()
  })

  it('هاتف صالح بيتحفظ بصيغة التخزين الموحدة', () => {
    renderSupplier()
    const { name, phone } = fields()
    fireEvent.change(name, { target: { value: 'مطبعة النور' } })
    fireEvent.change(phone, { target: { value: '+201012345678' } })
    fireEvent.submit(document.getElementById('supplier-form') as HTMLElement)
    expect(mut.create).toHaveBeenCalledTimes(1)
    expect(mut.create.mock.calls[0][0]).toMatchObject({ phone: '01012345678' })
  })

  it('هاتف فاضٍ مسموح (الحقل اختياري) وبيتحفظ null', () => {
    renderSupplier()
    const { name } = fields()
    fireEvent.change(name, { target: { value: 'مطبعة النور' } })
    fireEvent.submit(document.getElementById('supplier-form') as HTMLElement)
    expect(mut.create).toHaveBeenCalledTimes(1)
    expect(mut.create.mock.calls[0][0]).toMatchObject({ phone: null })
  })
})
