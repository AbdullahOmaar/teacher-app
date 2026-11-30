import { cleanup, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { DeleteAccountEntry } from './DeleteAccountEntry'

// ============================================================================
// نقطة دخول «حذف الحساب» في أسفل الصفحة الشخصية (أمر مالك 2026-11-30):
// كانت صفاً مكشوفاً في فهرس الإعدادات فنُقل الدخول فقط إلى آخر صفحة
// إدارة الهوية — بنفس شروط ظهور الصفّ القديم حرفياً (مساحة مالك +
// بريد غير تجريبي). تدفق الحذف نفسه (الصفحة/التأكيدات/النداءات) لم يُمسّ.
// ============================================================================

const state = vi.hoisted(() => ({
  email: 'teacher@example.com' as string | null,
  isOwnerWorkspace: true,
}))

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({
    user: state.email ? { id: 'u-1', email: state.email } : null,
    session: null,
    loading: false,
    configured: true,
    signOut: vi.fn(async () => undefined),
  }),
}))

vi.mock('./useManagedCentre', () => ({
  useManagedCentre: () => ({ isOwnerWorkspace: state.isOwnerWorkspace }),
}))

function renderEntry() {
  return render(
    <MemoryRouter>
      <DeleteAccountEntry />
    </MemoryRouter>,
  )
}

afterEach(() => {
  cleanup()
  state.email = 'teacher@example.com'
  state.isOwnerWorkspace = true
})

describe('DeleteAccountEntry — دخول حذف الحساب من أسفل الصفحة الشخصية', () => {
  it('يظهر للمالك ببريد غير تجريبي ويربط بصفحة الحذف نفسها', () => {
    renderEntry()

    expect(screen.getAllByText('حذف الحساب').length).toBeGreaterThan(0)
    const link = screen.getByRole('link')
    expect(link).toHaveAttribute('href', '/settings/delete-account')
  })

  it('يختفي في مساحة المساعد (ليس مالكاً)', () => {
    state.isOwnerWorkspace = false
    const { container } = renderEntry()

    expect(container).toBeEmptyDOMElement()
  })

  it('يختفي للحساب التجريبي العام', () => {
    state.email = 'demo@teacher-app.com'
    const { container } = renderEntry()

    expect(container).toBeEmptyDOMElement()
  })
})
