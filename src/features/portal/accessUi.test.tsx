import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { PortalLoginForm } from './accessUi'
import type { LoginOutcome, PortalLoginResult } from './accounts'

// مُنتقي السنتر عند تعدد المطابقات (3A-957 / هجرة 0099): نموذج الدخول
// يعرض السناتر بعد تحقق الخادم من الاعتماد، والاختيار يكمل الدخول
// بنفس الاعتماد عبر portal_login_choose — عبر محاكاة طبقة الحسابات.
const mocks = vi.hoisted(() => ({
  portalLoginStart: vi.fn(),
  portalLoginChoose: vi.fn(),
  savePortalSessionToken: vi.fn(),
}))

vi.mock('./accounts', () => ({
  portalLoginStart: mocks.portalLoginStart,
  portalLoginChoose: mocks.portalLoginChoose,
  savePortalSessionToken: mocks.savePortalSessionToken,
  clearPortalSessionToken: vi.fn(),
  portalChangePassword: vi.fn(),
  portalCredentialsWaUrl: () => null,
  portalLogout: vi.fn(),
  portalPasswordProblem: () => null,
}))

vi.mock('./hooks', () => ({
  usePortalAccounts: () => ({}),
  useRevokePortalAccountSessions: () => ({}),
  useSetPortalAccountActive: () => ({}),
  useUpsertPortalAccount: () => ({}),
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => vi.fn(),
}))

const sessionResult: PortalLoginResult = {
  session_token: 'tok-9',
  username: 'FQSSG6P7',
  role: 'student',
  teacher_id: 't2',
  student_id: 's2',
  students: [],
}

const choicesOutcome: LoginOutcome = {
  kind: 'choices',
  choices: [
    {
      account_id: 'acc-1',
      teacher_id: 't1',
      teacher_name: 'مستر أحمد',
      role: 'student',
      student_name: 'يوسف علي',
    },
    {
      account_id: 'acc-2',
      teacher_id: 't2',
      teacher_name: 'مس سارة',
      role: 'student',
      student_name: 'يوسف علي',
    },
  ],
}

function renderForm(onLoggedIn = vi.fn()) {
  const utils = render(
    <PortalLoginForm
      role="student"
      usernameLabel="كود الطالب"
      usernamePlaceholder="اكتب الكود"
      onLoggedIn={onLoggedIn}
    />,
  )
  fireEvent.change(screen.getByPlaceholderText('اكتب الكود'), {
    target: { value: 'FQSSG6P7' },
  })
  const passwordInput = utils.container.querySelector('input[type="password"]')
  if (!passwordInput) throw new Error('password input missing')
  fireEvent.change(passwordInput, { target: { value: 'secret123' } })
  return { ...utils, onLoggedIn }
}

function submit(container: HTMLElement) {
  const btn = container.querySelector('button[type="submit"]')
  if (!btn) throw new Error('submit button missing')
  fireEvent.click(btn)
}

describe('PortalLoginForm — مُنتقي السنتر عند تعدد المطابقات (0099)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('مطابقة واحدة: الدخول يكمل فوراً بلا مُنتقي', async () => {
    mocks.portalLoginStart.mockResolvedValue({ kind: 'session', result: sessionResult })
    const { container, onLoggedIn } = renderForm()
    submit(container)
    await waitFor(() => expect(onLoggedIn).toHaveBeenCalledWith(sessionResult))
    expect(mocks.savePortalSessionToken).toHaveBeenCalledWith('student', 'tok-9')
    expect(screen.queryByText('أنت مسجل في أكتر من سنتر')).toBeNull()
  })

  it('تعدد المطابقات: يظهر المُنتقي بأسماء السناتر والطالب', async () => {
    mocks.portalLoginStart.mockResolvedValue(choicesOutcome)
    const { container, onLoggedIn } = renderForm()
    submit(container)
    expect(await screen.findByText('أنت مسجل في أكتر من سنتر')).toBeTruthy()
    expect(screen.getByRole('button', { name: /مستر أحمد/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /مس سارة/ })).toBeTruthy()
    expect(screen.getAllByText(/الطالب: يوسف علي/)).toHaveLength(2)
    expect(onLoggedIn).not.toHaveBeenCalled()
    expect(container.querySelector('button[type="submit"]')).toBeNull()
  })

  it('اختيار سنتر يكمل الدخول بنفس الاعتماد وحساب السنتر المختار', async () => {
    mocks.portalLoginStart.mockResolvedValue(choicesOutcome)
    mocks.portalLoginChoose.mockResolvedValue(sessionResult)
    const { container, onLoggedIn } = renderForm()
    submit(container)
    fireEvent.click(await screen.findByRole('button', { name: /مس سارة/ }))
    await waitFor(() => expect(onLoggedIn).toHaveBeenCalledWith(sessionResult))
    expect(mocks.portalLoginChoose).toHaveBeenCalledWith('FQSSG6P7', 'secret123', 'acc-2')
    expect(mocks.savePortalSessionToken).toHaveBeenCalledWith('student', 'tok-9')
  })

  it('زر الرجوع من المُنتقي يعيد نموذج الدخول', async () => {
    mocks.portalLoginStart.mockResolvedValue(choicesOutcome)
    const { container } = renderForm()
    submit(container)
    fireEvent.click(await screen.findByRole('button', { name: /رجوع وتعديل بيانات الدخول/ }))
    expect(screen.getByPlaceholderText('اكتب الكود')).toBeTruthy()
    expect(screen.queryByText('أنت مسجل في أكتر من سنتر')).toBeNull()
  })
})
