import { fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { describe, expect, it, vi } from 'vitest'
import { AppShell } from './AppShell'

// ============================================================================
// AppShell — أفاتار شريط التطبيق يفتح صفحة البروفايل الشخصية (3A-953)
// ============================================================================

vi.mock('../../hooks/useTheme', () => ({
  useTheme: () => ({ toggle: vi.fn() }),
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacher: {
      id: 'c-1',
      display_name: 'مدرس تجريبي',
      avatar_url: null,
    },
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('../../features/home/hooks', () => ({
  useHomeAlerts: () => ({ data: [] }),
}))

vi.mock('../../features/newFeatures/hooks', () => ({
  useNewFeatures: () => ({ unseen: [] }),
}))

vi.mock('../../hooks/useAccountDeleted', () => ({
  useAccountDeletedAt: () => null,
}))

vi.mock('../../features/attendance/SyncBridge', () => ({
  AttendanceSyncBridge: () => null,
}))

vi.mock('../../features/feedback/hooks', () => ({
  useFeedbackUnreadCount: () => ({ data: 0 }),
}))

vi.mock('../../features/auth/Onboarding', () => ({
  Onboarding: () => null,
}))

vi.mock('../../features/layout/AccountDeletedScreen', () => ({
  AccountDeletedScreen: () => null,
}))

vi.mock('../../components/ui/InstallButton', () => ({
  InstallButton: () => null,
}))

function renderShell() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/']}>
        <Routes>
          <Route element={<AppShell />}>
            <Route path="/" element={<p>الصفحة الرئيسية</p>} />
            <Route path="/settings/profile" element={<p>صفحة البروفايل</p>} />
            <Route path="/settings" element={<p>صفحة الإعدادات</p>} />
          </Route>
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('AppShell — أفاتار شريط التطبيق (3A-953)', () => {
  it('الضغط على الأفاتار يفتح صفحة البروفايل الشخصية — لا صفحة الإعدادات', () => {
    renderShell()

    const avatar = screen.getByRole('button', { name: 'الملف الشخصي' })
    expect(avatar).toBeInTheDocument()
    fireEvent.click(avatar)
    expect(screen.getByText('صفحة البروفايل')).toBeInTheDocument()
    expect(screen.queryByText('صفحة الإعدادات')).not.toBeInTheDocument()
  })
})
