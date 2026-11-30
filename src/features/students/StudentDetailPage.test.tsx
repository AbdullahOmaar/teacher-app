import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { StudentDetailPage } from './StudentDetailPage'
import type { StudentRow } from '../../types/database'
import type { InvoiceListItem } from '../invoices/apiQueries'
import { t } from '../../i18n'

// ===========================================================================
// شارات ترويسة ملف الطالب (ملاحظة مالك من لقطة حية 2026-11-30): الترويسة
// كانت تعرض شارتين معاً على نفس الطالب — «موقوف» (حالة الطالب) بجانب الاسم
// و«مسدد» (حالة دفع) في طرف الصف — فتُقرأ حالتا حالةٍ متناقضتان. الحكم:
// حالة الطالب واحدة وواضحة بجانب اسمه، وحالة الدفع («مسدد»/«باقي»/«لا
// فواتير بعد») لا تظهر كشارة في الترويسة أصلاً — مكانها تبويب المدفوعات.
// هذه الحالات تثبّت غياب أي شارة دفع من الترويسة في كل حالات الرصيد، وبقاء
// حالة الدفع معروضة كاملة داخل تبويب المدفوعات نفسه.
// ===========================================================================

const hooks = vi.hoisted(() => ({
  useStudent: vi.fn(),
  useStudentEnrollments: vi.fn(),
  useStudentBalances: vi.fn(),
  useStudentFootprint: vi.fn(),
  useStudentInvoices: vi.fn(),
  useStudentPayments: vi.fn(),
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
    useStudent: hooks.useStudent,
    useStudentEnrollments: hooks.useStudentEnrollments,
    useStudentBalances: hooks.useStudentBalances,
    useStudentFootprint: hooks.useStudentFootprint,
    useSetStudentPaused: () => ({ mutate: vi.fn(), mutateAsync: vi.fn(), isPending: false }),
    useDeleteStudent: () => ({ mutate: vi.fn(), mutateAsync: vi.fn(), isPending: false }),
    useDeleteEnrollment: () => ({ mutate: vi.fn(), isPending: false }),
  }
})

vi.mock('../groups/hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../groups/hooks')>()
  return {
    ...actual,
    useGroups: () => ({ data: [], isPending: false, error: null }),
  }
})

vi.mock('../invoices/hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../invoices/hooks')>()
  return {
    ...actual,
    useStudentInvoices: hooks.useStudentInvoices,
    useStudentPayments: hooks.useStudentPayments,
  }
})

vi.mock('../../components/ui/toast', () => ({
  useToast: () => hooks.toast,
}))

const baseStudent: StudentRow = {
  id: 'st-1',
  teacher_id: 't-1',
  public_code: 'SX1',
  name: 'طالب اختبار',
  grade: 'الصف الثالث',
  school: null,
  paused: false,
  phone: '01001234567',
  guardian_name: null,
  guardian_phone: null,
  level_note: null,
  created_at: '2026-11-01T00:00:00Z',
  updated_at: '2026-11-01T00:00:00Z',
}

const paidInvoice: InvoiceListItem = {
  invoice_id: 'inv-1',
  teacher_id: 't-1',
  student_id: 'st-1',
  group_id: 'g-1',
  period_month: '2026-12',
  total: 300,
  paid: 300,
  balance: 0,
  is_paid: true,
  status: 'issued',
  voided_at: null,
  void_reason: null,
  created_at: '2026-12-01T00:00:00Z',
  student_name: 'طالب اختبار',
  student_code: 'SX1',
  group_name: 'مجموعة اختبار',
}

function renderPage({
  student = baseStudent,
  balances = new Map<string, number>(),
  invoices = [],
}: {
  student?: StudentRow
  balances?: Map<string, number>
  invoices?: InvoiceListItem[]
} = {}) {
  hooks.useStudent.mockReturnValue({ data: student, isPending: false, error: null, refetch: vi.fn() })
  hooks.useStudentEnrollments.mockReturnValue({ data: [], isPending: false, error: null, refetch: vi.fn() })
  hooks.useStudentBalances.mockReturnValue({ data: balances, isPending: false, error: null })
  hooks.useStudentFootprint.mockReturnValue({
    data: { invoiceCount: 1, paymentCount: 1, enrollmentCount: 0, attendanceCount: 0, scoreCount: 0, canDelete: false },
    isPending: false,
    error: null,
  })
  hooks.useStudentInvoices.mockReturnValue({ data: invoices, isPending: false, error: null })
  hooks.useStudentPayments.mockReturnValue({ data: [], isPending: false, error: null })
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/students/st-1']}>
        <Routes>
          <Route path="/students/:id" element={<StudentDetailPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('StudentDetailPage — شارة حالة واحدة في الترويسة (ملاحظة مالك 2026-11-30)', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  afterEach(() => {
    cleanup()
  })

  it('موقوف ومسدد (له فواتير ورصيده صفر): الترويسة تعرض «موقوف» فقط ولا أثر لـ«مسدد»', () => {
    renderPage({
      student: { ...baseStudent, paused: true },
      balances: new Map([['st-1', 0]]),
    })
    expect(screen.getByText('طالب اختبار')).toBeInTheDocument()
    expect(screen.getByText(t('students.badgePaused'))).toBeInTheDocument()
    expect(screen.queryByText(t('common.paid'))).toBeNull()
    expect(screen.queryByText(t('students.badgeNoInvoices'))).toBeNull()
  })

  it('نشط ومسدد: لا شارة دفع في الترويسة ولا شارة إيقاف — الاسم وحده', () => {
    renderPage({ balances: new Map([['st-1', 0]]) })
    expect(screen.getByText('طالب اختبار')).toBeInTheDocument()
    expect(screen.queryByText(t('common.paid'))).toBeNull()
    expect(screen.queryByText(t('students.badgePaused'))).toBeNull()
    expect(screen.queryByText(t('students.badgeNoInvoices'))).toBeNull()
  })

  it('نشط وعليه باقٍ: مبلغ الدفع لا يظهر كشارة في الترويسة', () => {
    renderPage({ balances: new Map([['st-1', 150]]) })
    expect(screen.getByText('طالب اختبار')).toBeInTheDocument()
    expect(screen.queryByText(t('common.remaining', { amount: '150' }))).toBeNull()
    expect(screen.queryByText(/باقي/)).toBeNull()
    expect(screen.queryByText(t('common.paid'))).toBeNull()
  })

  it('بلا أي فاتورة (لا صف في خريطة الأرصدة): لا شارة «لا فواتير بعد» في الترويسة', () => {
    renderPage({ balances: new Map<string, number>() })
    expect(screen.getByText('طالب اختبار')).toBeInTheDocument()
    expect(screen.queryByText(t('students.badgeNoInvoices'))).toBeNull()
    expect(screen.queryByText(t('common.paid'))).toBeNull()
  })

  it('تبويب المدفوعات يعرض حالة الدفع كاملة: ملخص بلا مستحقات وشارة «مسدد» على الفاتورة', () => {
    renderPage({ balances: new Map([['st-1', 0]]), invoices: [paidInvoice] })
    // قبل فتح التبويب: لا «مسدد» في أي مكان (الترويسة نظيفة)
    expect(screen.queryByText(t('common.paid'))).toBeNull()
    fireEvent.click(screen.getByText(t('students.detailTabPay')))
    // داخل التبويب: حالة الدفع حاضرة بملخصها وشارة فاتورتها
    expect(screen.getByText(t('invoices.studentPayNoDues'))).toBeInTheDocument()
    expect(screen.getByText(t('common.paid'))).toBeInTheDocument()
  })
})
