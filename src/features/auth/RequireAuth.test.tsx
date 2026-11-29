import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { Link, MemoryRouter, Route, Routes, useLocation } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { RequireAuth } from './RequireAuth'

/**
 * تعليم حالة الدخول عند الحارس (3A-949 بند 6): الحارس يحفظ المسار
 * المطلوب ويعلّم إن كان الوصول إليه فتحاً بارداً للتطبيق (تنقّل
 * POP الأول = رابط عميق/إشعار) أم تنقّلاً داخلياً (PUSH = جلسة
 * انتهت أثناء التصفح) — وقرار الهبوط في postLoginTarget يبني
 * على هذا العلم: العميق يُحترم، والداخلي يهبط على الرئيسية.
 */

// لا جلسة أبداً في هذا الملف: الحارس يحوّل دائماً لشاشة الدخول
vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({
    session: null,
    user: null,
    loading: false,
    configured: true,
    signOut: async () => undefined,
  }),
}))

function LoginProbe() {
  const location = useLocation()
  return <div data-testid="login-state">{JSON.stringify(location.state)}</div>
}

function tree(initialEntries: string[]) {
  return render(
    <MemoryRouter initialEntries={initialEntries}>
      <Routes>
        <Route
          path="/"
          element={
            <Link to="/students">اذهب للطلاب</Link>
          }
        />
        <Route element={<RequireAuth />}>
          <Route path="/students" element={<div>قائمة الطلاب</div>} />
        </Route>
        <Route path="/login" element={<LoginProbe />} />
      </Routes>
    </MemoryRouter>,
  )
}

describe('RequireAuth — تعليم الرابط العميق (3A-949)', () => {
  afterEach(() => {
    cleanup()
  })

  it('فتح بارد على مسار محمي (POP) يُعلَّم deepLink مع حفظ المسار', () => {
    tree(['/students'])

    expect(screen.getByTestId('login-state').textContent).toBe(
      JSON.stringify({ from: '/students', deepLink: true }),
    )
  })

  it('تنقّل داخلي لمسار محمي (PUSH) لا يُعلَّم رابطاً عميقاً', () => {
    tree(['/'])

    fireEvent.click(screen.getByText('اذهب للطلاب'))

    expect(screen.getByTestId('login-state').textContent).toBe(
      JSON.stringify({ from: '/students', deepLink: false }),
    )
  })
})
