import { cleanup, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { LoginPage } from './LoginPage'

/**
 * هبوط ما بعد الدخول عبر صفحة الدخول نفسها (3A-949 بند 6): بجلسة
 * قائمة تُحوّل الصفحة فوراً — للرئيسية دائماً، إلا حالة حارس
 * معلّمة رابطاً عميقاً فتُحترم وجهتها. (ملف مستقل عن
 * LoginPage.test.tsx لأن محاكاة الجلسة فيه معدومة الجلسة دائماً.)
 */

// جلسة قائمة دائماً في هذا الملف: التحويل يحدث عند أول رسم
vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({
    session: { user: { id: 'teacher-1' } },
    user: { id: 'teacher-1' },
    loading: false,
    configured: true,
    signOut: async () => undefined,
  }),
}))

vi.mock('../../hooks/useTheme', () => ({
  useTheme: () => ({ mode: 'light', toggle: () => undefined }),
}))

vi.mock('../../components/mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
  readMascotMirror: () => null,
  MASCOT_MIRROR_KEY: 'teacher-app-show-mascot',
}))

const api = vi.hoisted(() => ({
  signInWithEmail: vi.fn(),
  signInWithGoogle: vi.fn(),
  googleProviderEnabled: vi.fn(),
  googleReturnErrorMessage: (): string | null => null,
  signUpWithEmail: vi.fn(),
  requestPasswordReset: vi.fn(),
  resendConfirmation: vi.fn(),
  confirmSignUpWithCode: vi.fn(),
  signInDemo: vi.fn(),
  checkSelfRegistrationAllowed: vi.fn(),
  claimTeacherInvites: vi.fn(),
  ensureTeacherProfile: vi.fn(),
  signUpNextStep: (hasSession: boolean, instantSignInOk: boolean): 'enter' | 'code' =>
    hasSession || instantSignInOk ? 'enter' : 'code',
  validateEmailField: (): string | null => null,
}))
vi.mock('./api', () => api)

api.googleProviderEnabled.mockResolvedValue(true)

function WhereAmI() {
  const location = useLocation()
  return <div>{`at:${location.pathname}`}</div>
}

function renderLogin(state?: unknown) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={[{ pathname: '/login', state }]}>
        <Routes>
          <Route path="/login" element={<LoginPage />} />
          <Route path="/" element={<WhereAmI />} />
          <Route path="/students" element={<WhereAmI />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('LoginPage — وجهة الهبوط بعد الدخول (3A-949)', () => {
  afterEach(() => {
    cleanup()
  })

  it('حالة حارس عادية (مسار محفوظ بلا علم) تهبط على الرئيسية لا آخر صفحة', () => {
    renderLogin({ from: '/students' })

    expect(screen.getByText('at:/')).toBeTruthy()
  })

  it('حالة معلّمة رابطاً عميقاً تهبط على المسار المطلوب نفسه', () => {
    renderLogin({ from: '/students', deepLink: true })

    expect(screen.getByText('at:/students')).toBeTruthy()
  })

  it('بلا أي حالة تهبط على الرئيسية', () => {
    renderLogin(undefined)

    expect(screen.getByText('at:/')).toBeTruthy()
  })
})
