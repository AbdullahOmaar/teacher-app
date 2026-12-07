import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ClaimPasswordCard, PortalLoginForm } from './accessUi'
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

describe('PortalLoginForm — الحقول الفاضية (MR-D93)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    vi.clearAllMocks()
  })

  // الإرسال هنا بحدث submit على النموذج نفسه: نقر زر الإرسال في jsdom
  // بيتحجب بتحقق الحقول الإلزامية قبل ما يوصل لمعالج onSubmit (النموذج
  // الحقيقي noValidate فالمتصفح بيوصّل الحدث للمعالج مباشرة).
  function submitForm(container: HTMLElement) {
    const form = container.querySelector('form')
    if (!form) throw new Error('form missing')
    fireEvent.submit(form)
  }

  it('إرسال فاضٍ: رسالة «لازم تدخل» المصممة ولا طلب يُبعت', async () => {
    const utils = render(
      <PortalLoginForm
        role="student"
        usernameLabel="كود الطالب"
        usernamePlaceholder="اكتب الكود"
        onLoggedIn={vi.fn()}
      />,
    )
    submitForm(utils.container)
    expect(await screen.findByText('لازم تدخل اسم الدخول وكلمة السر الأول.')).toBeTruthy()
    expect(mocks.portalLoginStart).not.toHaveBeenCalled()
  })

  it('اسم فاضٍ وكلمة سر مكتوبة: نفس الرفض المحلي', async () => {
    const utils = render(
      <PortalLoginForm
        role="student"
        usernameLabel="كود الطالب"
        usernamePlaceholder="اكتب الكود"
        onLoggedIn={vi.fn()}
      />,
    )
    const passwordInput = utils.container.querySelector('input[type="password"]')
    if (!passwordInput) throw new Error('password input missing')
    fireEvent.change(passwordInput, { target: { value: 'secret123' } })
    submitForm(utils.container)
    expect(await screen.findByText('لازم تدخل اسم الدخول وكلمة السر الأول.')).toBeTruthy()
    expect(mocks.portalLoginStart).not.toHaveBeenCalled()
  })
})

// 0141 — الادعاء بالرابط للتعيين الأول فقط: الخادم بيرفض إعادة ضبط كلمة سر
// حساب شغّال برسالة account_already_claimed، والبطاقة لازم تدل صاحبها على
// باب الدخول بدل «حاول تاني» اللي مش هتنجح أبداً.
describe('ClaimPasswordCard — 0141: ممنوع إعادة ضبط كلمة سر حساب شغّال', () => {
  afterEach(() => {
    cleanup()
  })

  function fillAndSubmit(container: HTMLElement, value = 'QaTest!2026') {
    const input = container.querySelector('input') as HTMLInputElement
    fireEvent.change(input, { target: { value } })
    fireEvent.submit(input.closest('form') as HTMLFormElement)
  }

  it('رفض account_already_claimed: رسالة مخصصة + رابط الدخول، وطلب واحد بس', async () => {
    const claim = vi.fn().mockRejectedValue(new Error('account_already_claimed'))
    const { container } = render(
      <ClaimPasswordCard claim={claim} loginPath="/student-portal" loginNameHint="اسم الدخول: كود الطالب" />,
    )
    fillAndSubmit(container)
    expect(await screen.findByText('الحساب ده متسجل بكلمة سر بالفعل')).toBeTruthy()
    expect(container.querySelector('a[href*="/student-portal"]')).toBeTruthy()
    expect(claim).toHaveBeenCalledTimes(1)
  })

  it('فشل عام (شبكة): رسالة claimError القديمة زي ما هي', async () => {
    const claim = vi.fn().mockRejectedValue(new Error('network down'))
    const { container } = render(
      <ClaimPasswordCard claim={claim} loginPath="/portal" loginNameHint="اسم الدخول: موبايل ولي الأمر" />,
    )
    fillAndSubmit(container)
    expect(await screen.findByText('ماقدرناش نعيّن كلمة السر — حاول تاني.')).toBeTruthy()
    expect(screen.queryByText('الحساب ده متسجل بكلمة سر بالفعل')).toBeNull()
  })
})
