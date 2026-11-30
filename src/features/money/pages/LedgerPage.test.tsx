import { cleanup, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { LedgerPage } from './LedgerPage'

// ============================================================================
// صفحة دفتر السنتر المستقلة ‎/money/ledger (تقسيم المال — أمر
// المالك 2026-11-30): قسم الدفتر الذي كان بعرض كامل داخل الصفحة
// المجمّعة، بعنوان الصفحة من مفتاح عنوانه نفسه، وبوابة المالك
// نفسها.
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

vi.mock('../LedgerSection', () => ({
  LedgerSection: () => <div>قسم دفتر السنتر</div>,
}))

vi.mock('../../../components/ui/PullToRefresh', () => ({
  PullToRefresh: ({ children }: { children: React.ReactNode }) => <>{children}</>,
}))

function renderLedger() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/money/ledger']}>
        <LedgerPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('LedgerPage — صفحة دفتر السنتر المستقلة', () => {
  beforeEach(() => {
    access.role = 'owner'
  })
  afterEach(() => cleanup())

  it('يعرض عنوان الدفتر وقسمه', () => {
    renderLedger()
    expect(screen.getByText('دفتر السنتر — المشتريات والمبيعات')).toBeTruthy()
    expect(screen.getByText('قسم دفتر السنتر')).toBeTruthy()
  })

  it('غير المالك: بطاقة القفل ولا دفتر', () => {
    access.role = 'assistant'
    renderLedger()
    expect(screen.getByText('المصروفات والأرباح للمالك فقط')).toBeTruthy()
    expect(screen.queryByText('قسم دفتر السنتر')).toBeNull()
  })
})
