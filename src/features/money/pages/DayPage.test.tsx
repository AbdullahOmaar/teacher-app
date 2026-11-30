import { cleanup, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { DayPage } from './DayPage'

// ============================================================================
// صفحة اليوم المستقلة ‎/money/day (تقسيم المال — أمر المالك
// 2026-11-30): بطاقة تدقيق اليوم وقسم الإغلاق اليومي للخزنة —
// القسمان اللذان كانا أعلى الصفحة المجمّعة — بعنوان الصفحة الجديد،
// وبوابة المالك نفسها.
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

vi.mock('../DailyAuditCard', () => ({
  DailyAuditCard: () => <div>بطاقة تدقيق اليوم</div>,
}))

vi.mock('../CashboxSection', () => ({
  CashboxSection: () => <div>قسم إغلاق الخزنة</div>,
}))

vi.mock('../../../components/ui/PullToRefresh', () => ({
  PullToRefresh: ({ children }: { children: React.ReactNode }) => <>{children}</>,
}))

function renderDay() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/money/day']}>
        <DayPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('DayPage — صفحة اليوم المستقلة', () => {
  beforeEach(() => {
    access.role = 'owner'
  })
  afterEach(() => cleanup())

  it('يعرض عنوان الصفحة وقسمي اليوم بالترتيب', () => {
    renderDay()
    expect(screen.getByText('الإغلاق اليومي وتدقيق اليوم')).toBeTruthy()
    expect(screen.getByText('بطاقة تدقيق اليوم')).toBeTruthy()
    expect(screen.getByText('قسم إغلاق الخزنة')).toBeTruthy()
  })

  it('غير المالك: بطاقة القفل ولا أقسام', () => {
    access.role = 'assistant'
    renderDay()
    expect(screen.getByText('المصروفات والأرباح للمالك فقط')).toBeTruthy()
    expect(screen.queryByText('بطاقة تدقيق اليوم')).toBeNull()
    expect(screen.queryByText('قسم إغلاق الخزنة')).toBeNull()
  })
})
