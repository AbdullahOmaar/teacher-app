import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { InvoiceDetailPage } from './InvoiceDetailPage'
import type { InvoiceListItem } from './apiQueries'

// ===========================================================================
// مسار إلغاء الفاتورة (MR-D49): زر الإلغاء آخر عنصر في صفحة التفاصيل،
// وكان مركزه يقع عند أقصى تمرير تحت زر تثبيت PWA العائم، وعند ظهوره
// جزئياً تحت الشريط السفلي — فتضيع الضغطة في التثبيت/الرئيسية ولا يفتح
// شيت التأكيد أبداً. هذه الحالات تثبّت أن الضغط يفتح حوار التأكيد فعلاً
// (بلا تنقّل)، وأن التأكيد ينادي void_invoice ويغلق ويعرض نجاحاً، وأن
// الإلغاء من الشيت لا ينادي شيئاً — وأن حشوة التمرير السفلية موجودة.
// ===========================================================================

const hooks = vi.hoisted(() => ({
  useInvoice: vi.fn(),
  useInvoiceLines: vi.fn(),
  useInvoicePayments: vi.fn(),
  useVoidPayment: vi.fn(),
  useVoidInvoice: vi.fn(),
  voidMutate: vi.fn(),
  toast: vi.fn(),
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: null,
    role: 'owner',
    permissions: {},
    ownTeacher: null,
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('./hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('./hooks')>()
  return {
    ...actual,
    useInvoice: hooks.useInvoice,
    useInvoiceLines: hooks.useInvoiceLines,
    useInvoicePayments: hooks.useInvoicePayments,
    useVoidPayment: hooks.useVoidPayment,
    useVoidInvoice: hooks.useVoidInvoice,
  }
})

vi.mock('../groups/hooks', () => ({
  useGroup: () => ({ data: null }),
}))

vi.mock('../students/hooks', () => ({
  SG: ['students'],
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => hooks.toast,
}))

const baseInvoice: InvoiceListItem = {
  invoice_id: 'inv-1',
  teacher_id: 't-1',
  student_id: 'st-1',
  group_id: 'g-1',
  period_month: '2026-12',
  total: 300,
  paid: 0,
  balance: 300,
  is_paid: false,
  status: 'issued',
  voided_at: null,
  void_reason: null,
  created_at: '2026-12-01T00:00:00Z',
  student_name: 'طالب اختبار',
  student_code: 'SX1',
  group_name: 'مجموعة اختبار',
}

function renderPage(invoice: InvoiceListItem = baseInvoice) {
  hooks.useInvoice.mockReturnValue({ data: invoice, isPending: false, error: null })
  hooks.useInvoiceLines.mockReturnValue({ data: [], isPending: false, error: null })
  hooks.useInvoicePayments.mockReturnValue({ data: [], isPending: false, error: null })
  hooks.useVoidPayment.mockReturnValue({ mutate: vi.fn(), isPending: false })
  hooks.useVoidInvoice.mockReturnValue({
    mutate: hooks.voidMutate,
    isPending: false,
    isError: false,
    error: null,
  })
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/invoices/inv-1']}>
        <Routes>
          <Route path="/invoices/:id" element={<InvoiceDetailPage />} />
          <Route path="/" element={<p>الرئيسية</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('InvoiceDetailPage — إلغاء الفاتورة (MR-D49)', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    hooks.voidMutate.mockImplementation((_args: unknown, opts?: { onSuccess?: () => void }) => {
      opts?.onSuccess?.()
    })
  })

  afterEach(() => {
    cleanup()
  })

  it('زر الإلغاء يفتح شيت التأكيد وتبقى صفحة التفاصيل مكانها (بلا تنقّل)', () => {
    renderPage()
    fireEvent.click(screen.getByRole('button', { name: 'إلغاء الفاتورة' }))
    // حوار التأكيد ظهر (عنوان الشيت + حقل السبب) — والفاتورة ما زالت معروضة
    expect(screen.getByRole('dialog')).toBeTruthy()
    expect(screen.getByPlaceholderText('مثال: أُصدرت بالخطأ لمجموعة غير صحيحة')).toBeTruthy()
    expect(screen.getByText('طالب اختبار')).toBeTruthy()
    expect(screen.queryByText('الرئيسية')).toBeNull()
    expect(hooks.voidMutate).not.toHaveBeenCalled()
  })

  it('التأكيد بسبب يستدعي void_invoice بالفاتورة والسبب ويغلق ويعرض نجاحاً', async () => {
    renderPage()
    fireEvent.click(screen.getByRole('button', { name: 'إلغاء الفاتورة' }))
    fireEvent.change(screen.getByPlaceholderText('مثال: أُصدرت بالخطأ لمجموعة غير صحيحة'), {
      target: { value: 'أُصدرت بالخطأ' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'تأكيد الإلغاء' }))
    await waitFor(() => {
      expect(hooks.voidMutate).toHaveBeenCalledWith(
        { invoiceId: 'inv-1', reason: 'أُصدرت بالخطأ' },
        expect.anything(),
      )
    })
    expect(hooks.toast).toHaveBeenCalledWith('تم إلغاء الفاتورة')
    expect(screen.queryByRole('dialog')).toBeNull()
  })

  it('التأكيد معطّل بلا سبب — لا استدعاء قبل كتابة السبب', () => {
    renderPage()
    fireEvent.click(screen.getByRole('button', { name: 'إلغاء الفاتورة' }))
    expect(screen.getByRole('button', { name: 'تأكيد الإلغاء' }).hasAttribute('disabled')).toBe(true)
    expect(hooks.voidMutate).not.toHaveBeenCalled()
  })

  it('إلغاء الشيت يغلق بلا أي استدعاء وتبقى الفاتورة صادرة', () => {
    renderPage()
    fireEvent.click(screen.getByRole('button', { name: 'إلغاء الفاتورة' }))
    fireEvent.click(screen.getByRole('button', { name: 'إلغاء' }))
    expect(screen.queryByRole('dialog')).toBeNull()
    expect(hooks.voidMutate).not.toHaveBeenCalled()
    expect(screen.getByText('طالب اختبار')).toBeTruthy()
  })

  it('زر الإلغاء معطّل عند وجود دفعات على الفاتورة', () => {
    renderPage({ ...baseInvoice, paid: 100, balance: 200 })
    expect(screen.getByRole('button', { name: 'إلغاء الفاتورة' }).hasAttribute('disabled')).toBe(true)
  })

  it('حشوة تمرير سفلية بعد منطقة الخطر ترفع الزر فوق العناصر العائمة', () => {
    renderPage()
    const spacer = screen.getByTestId('invoice-detail-bottom-spacer')
    expect(spacer.className).toContain('h-[76px]')
  })
})

describe('InvoiceDetailPage — عرض الملغاة (MR-D56)', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  afterEach(() => {
    cleanup()
  })

  it('فاتورة ملغاة رصيدها صفر في الـview: شارة «ملغاة» فقط — بلا «مسدد بالكامل»', () => {
    renderPage({
      ...baseInvoice,
      total: 0,
      paid: 0,
      balance: 0,
      is_paid: false,
      status: 'voided',
      voided_at: '2026-12-01T00:00:00Z',
      void_reason: 'اختبار',
    })
    expect(screen.getByText('ملغاة')).toBeTruthy()
    expect(screen.queryByText('مسدد بالكامل')).toBeNull()
  })

  it('فاتورة مسددة فعلاً ما زالت تعرض «مسدد بالكامل» (لا تصحيح زائد)', () => {
    renderPage({ ...baseInvoice, paid: 300, balance: 0, is_paid: true })
    expect(screen.getByText('مسدد بالكامل')).toBeTruthy()
    expect(screen.queryByText('ملغاة')).toBeNull()
  })
})
