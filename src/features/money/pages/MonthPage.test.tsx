import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ToastProvider } from '../../../components/ui/Toast'
import { MonthPage } from './MonthPage'

// ============================================================================
// صفحة الشهر المستقلة ‎/money/month (تقسيم المال — أمر المالك
// 2026-11-30): المحتوى الشهري من الصفحة المجمّعة القديمة بحذافيره —
// تابا «الأرباح» (المؤشرات + أشرطة آخر 6 شهور) و«المصروفات» (قائمة
// الشهر + القوالب الثابتة) — وبوابة المالك نفسها: غير المالك يرى
// بطاقة القفل ولا يرى التابات.
// ============================================================================

const access = vi.hoisted(() => ({ role: 'owner' as 'owner' | 'assistant' }))

vi.mock('../../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: null,
    role: access.role,
    permissions: {},
  }),
}))

vi.mock('../hooks', async () => {
  const homeApi = await import('../../home/api')
  const month = homeApi.monthStartStr(homeApi.todayStr())
  const today = homeApi.todayStr()
  const q = (data: unknown) => ({ data, isPending: false, error: null })
  return {
    MONEY: 'money',
    useMonthlyProfit: () =>
      q([{ month, collected: 1000, expenses: 200, center_share_amount: 100, net_profit: 700 }]),
    useCenterSharePercent: () => q(10),
    useMonthExpenses: () =>
      q([
        {
          id: 'e-1',
          teacher_id: 't-1',
          expense_date: today,
          category: 'إيجار السنتر',
          amount: 150,
          note: null,
          created_at: '2026-11-01T00:00:00Z',
        },
      ]),
    useRecurringExpenses: () =>
      q([
        {
          id: 'r-1',
          teacher_id: 't-1',
          category: 'اشتراك الإنترنت',
          amount: 50,
          note: null,
          created_at: '2026-11-01T00:00:00Z',
          updated_at: '2026-11-01T00:00:00Z',
        },
      ]),
    useDeleteExpense: () => ({ mutate: vi.fn(), isPending: false }),
    useDeleteRecurring: () => ({ mutate: vi.fn(), isPending: false }),
    useApplyRecurring: () => ({ mutate: vi.fn(), isPending: false }),
  }
})

vi.mock('../sheets', () => ({
  ExpenseFormSheet: () => null,
  RecurringFormSheet: () => null,
}))

vi.mock('../../../components/ui/PullToRefresh', () => ({
  PullToRefresh: ({ children }: { children: React.ReactNode }) => <>{children}</>,
}))

function renderMonth() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <ToastProvider>
        <MemoryRouter initialEntries={['/money/month']}>
          <MonthPage />
        </MemoryRouter>
      </ToastProvider>
    </QueryClientProvider>,
  )
}

describe('MonthPage — صفحة الشهر المستقلة', () => {
  beforeEach(() => {
    access.role = 'owner'
  })
  afterEach(() => cleanup())

  it('تاب الأرباح افتراضياً: مؤشرات الشهر وأشرطة آخر 6 شهور', () => {
    renderMonth()
    expect(screen.getByText('الأرباح والمصروفات الشهرية')).toBeTruthy()
    expect(screen.getByText('محصّل الشهر')).toBeTruthy()
    expect(screen.getByText('مصروفات الشهر')).toBeTruthy()
    expect(screen.getByText('صافي الربح')).toBeTruthy()
    expect(
      screen.getByText('الرقم اللي على الشمال هو صافي ربح الشهر — اضغط أي شهر لعرض تفاصيله ومصروفاته.'),
    ).toBeTruthy()
  })

  it('التبديل لتاب المصروفات يعرض مصروفات الشهر والقوالب الثابتة', () => {
    renderMonth()
    fireEvent.click(screen.getByRole('tab', { name: 'المصروفات' }))
    expect(screen.getByText('إيجار السنتر')).toBeTruthy()
    expect(screen.getByText('المصروفات الشهرية الثابتة')).toBeTruthy()
    expect(screen.getByText('اشتراك الإنترنت')).toBeTruthy()
  })

  it('غير المالك: بطاقة القفل ولا تابات', () => {
    access.role = 'assistant'
    renderMonth()
    expect(screen.getByText('المصروفات والأرباح للمالك فقط')).toBeTruthy()
    expect(screen.queryByRole('tablist')).toBeNull()
  })
})
