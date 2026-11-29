import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AdminBarButton } from './AdminBarButton'

// ============================================================================
// زر «إدارة المنصة» في الشريط العلوي (3A-949 — الدفعة 1): يُرسم
// لأدمن المنصة فقط بنفس استعلام البوابة، وغائب تماماً لغير الأدمن
// وأثناء التحميل — ويذهب مباشرة إلى /admin.
// ============================================================================

const adminState = vi.hoisted(() => ({
  data: undefined as boolean | undefined,
}))

afterEach(() => {
  cleanup()
})

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({ session: { user: { id: 'u-1' } }, loading: false }),
}))

vi.mock('./hooks', () => ({
  useIsPlatformAdmin: () => ({ data: adminState.data }),
}))

function renderButton() {
  return render(
    <MemoryRouter initialEntries={['/']}>
      <Routes>
        <Route path="/" element={<AdminBarButton />} />
        <Route path="/admin" element={<div>ADMIN HOME</div>} />
      </Routes>
    </MemoryRouter>,
  )
}

describe('AdminBarButton — بوابة الأدمن فقط', () => {
  it('الأدمن: الزر ظاهر بالتسمية، والنقر يفتح /admin', () => {
    adminState.data = true
    renderButton()
    const button = screen.getByRole('button', { name: 'إدارة المنصة' })
    fireEvent.click(button)
    expect(screen.getByText('ADMIN HOME')).toBeTruthy()
  })

  it('غير الأدمن: لا زر في الشجرة إطلاقاً', () => {
    adminState.data = false
    renderButton()
    expect(screen.queryByRole('button', { name: 'إدارة المنصة' })).toBeNull()
  })

  it('أثناء تحميل الاستعلام: لا زر (لا وميض لغير المستحق)', () => {
    adminState.data = undefined
    renderButton()
    expect(screen.queryByRole('button', { name: 'إدارة المنصة' })).toBeNull()
  })
})
