import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { GroupFormSheet } from './GroupFormSheet'

// MR-D90: سعر المجموعة الفاضي كان بيتحوّل 0 بصمت وبيتحفظ — بقى خطأ
// حقل «السعر مطلوب» قبل أي حفظ. الصفر الصريح (مجموعة مجانية قصداً)
// لسه بيتحفظ عادي.
const mocks = vi.hoisted(() => ({
  createMutate: vi.fn(),
  updateMutate: vi.fn(),
}))

vi.mock('./hooks', () => ({
  useCreateGroup: () => ({ mutateAsync: mocks.createMutate, isPending: false }),
  useUpdateGroup: () => ({ mutateAsync: mocks.updateMutate, isPending: false }),
}))

function renderSheet() {
  const utils = render(<GroupFormSheet onClose={vi.fn()} teacherId="t1" groups={[]} initial={null} />)
  fireEvent.change(screen.getByPlaceholderText('مثال: فيزياء 3 ثانوي — السبت'), {
    target: { value: 'مجموعة اختبار' },
  })
  return utils
}

function priceInput() {
  // الـSheet بيترسم في portal بره حاوية الجذر — البحث على مستوى المستند
  const el = document.querySelector('input[inputmode="decimal"]')
  if (!el) throw new Error('price input missing')
  return el
}

describe('GroupFormSheet — السعر الفاضي (MR-D90)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    vi.clearAllMocks()
    mocks.createMutate.mockResolvedValue({})
  })

  it('سعر فاضٍ: خطأ «السعر مطلوب» ولا حفظ يتنفذ', async () => {
    renderSheet()
    fireEvent.click(screen.getByRole('button', { name: /حفظ/ }))
    expect(await screen.findByText('السعر مطلوب')).toBeTruthy()
    expect(mocks.createMutate).not.toHaveBeenCalled()
  })

  it('صفر صريح مكتوب: مجموعة مجانية بتتحفظ بسعر 0 عادي', async () => {
    renderSheet()
    fireEvent.change(priceInput(), { target: { value: '0' } })
    fireEvent.click(screen.getByRole('button', { name: /حفظ/ }))
    await waitFor(() => expect(mocks.createMutate).toHaveBeenCalled())
    expect(mocks.createMutate.mock.calls[0]?.[0]).toMatchObject({ price: 0 })
    expect(screen.queryByText('السعر مطلوب')).toBeNull()
  })

  it('(QA-1) أرقام مشرقية: «٢٥٠» بتتحفظ 250 مش صفر', async () => {
    renderSheet()
    const el = priceInput() as HTMLInputElement
    fireEvent.change(el, { target: { value: '٢٥٠' } })
    expect(el.value).toBe('٢٥٠')
    fireEvent.click(screen.getByRole('button', { name: /حفظ/ }))
    await waitFor(() => expect(mocks.createMutate).toHaveBeenCalled())
    expect(mocks.createMutate.mock.calls[0]?.[0]).toMatchObject({ price: 250 })
  })

  it('سعر مكتوب: بيتحفظ بقيمته', async () => {
    renderSheet()
    fireEvent.change(priceInput(), { target: { value: '250' } })
    fireEvent.click(screen.getByRole('button', { name: /حفظ/ }))
    await waitFor(() => expect(mocks.createMutate).toHaveBeenCalled())
    expect(mocks.createMutate.mock.calls[0]?.[0]).toMatchObject({ price: 250 })
  })
})
