import { cleanup, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AdvancedSettingsLink, DeleteAccountEntry } from './DeleteAccountEntry'

// ============================================================================
// سلسلة دخول «حذف الحساب» (أمر مالك 2026-11-30 + تعميق 2026-12-04):
// كانت صفاً مكشوفاً في فهرس الإعدادات فنُقلت لآخر الصفحة الشخصية، ثم
// طلب المالك تعميق الإخفاء: من الصفحة الشخصية صفّ هادئ «إعدادات
// متقدمة» بس، ومدخل الحذف جوّه شاشتها في «منطقة الخطر». شروط الظهور
// في كل خطوة هي نفس الشروط حرفياً (مساحة مالك + بريد غير تجريبي).
// تدفق الحذف نفسه (الصفحة/التأكيدات/النداءات) لم يُمسّ.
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

describe('AdvancedSettingsLink — باب «إعدادات متقدمة» من الصفحة الشخصية', () => {
  function renderLink() {
    return render(
      <MemoryRouter>
        <AdvancedSettingsLink />
      </MemoryRouter>,
    )
  }

  it('يظهر للمالك كصفّ هادئ للشاشة الفرعية — وبلا أي ذكر لحذف الحساب', () => {
    renderLink()

    const link = screen.getByRole('link', { name: /إعدادات متقدمة/ })
    expect(link).toHaveAttribute('href', '/settings/advanced')
    expect(screen.queryByText('حذف الحساب')).toBeNull()
  })

  it('يختفي في مساحة المساعد وللحساب التجريبي بنفس شروط المدخل', () => {
    state.isOwnerWorkspace = false
    const first = renderLink()
    expect(first.container).toBeEmptyDOMElement()
    first.unmount()

    state.isOwnerWorkspace = true
    state.email = 'demo@teacher-app.com'
    const second = renderLink()
    expect(second.container).toBeEmptyDOMElement()
  })
})
