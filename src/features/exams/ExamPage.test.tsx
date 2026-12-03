import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ExamPage } from './ExamPage'
import { t } from '../../i18n'
import type { ExamInfo, ExamStartResult } from './api'
import type { PortalLoginResult, PortalSessionInfo } from '../portal/accounts'

// ===========================================================================
// صفحة الامتحان العامة — مسارا الدخول (الكود كما هو + حساب الطالب
// 0121) وزر الرجوع (إضافة المالك 2026-12-03): المحاكاة على طبقة
// الخطافات والحسابات — نموذج دخول البوابة الحقيقي له اختباراته في
// accessUi.test.tsx، وهنا العقد هو توصيل الصفحة به لا إعادة بنائه.
// ===========================================================================

const mocks = vi.hoisted(() => ({
  navigate: vi.fn(),
  infoQ: { isPending: false, isError: false, data: null as ExamInfo | null },
  startMutate: vi.fn(),
  accountMutate: vi.fn(),
  accountState: { isPending: false, isError: false, error: null as unknown },
  savedToken: null as string | null,
  sessionStudents: vi.fn(),
  clearToken: vi.fn(),
  logout: vi.fn((_tok: string) => Promise.resolve()),
  loginResult: null as PortalLoginResult | null,
}))

vi.mock('react-router-dom', async (importOriginal) => {
  const actual = await importOriginal<typeof import('react-router-dom')>()
  return {
    ...actual,
    useNavigate: () => mocks.navigate,
    useSearchParams: () => [new URLSearchParams('t=EXAMTOK')],
  }
})

vi.mock('./hooks', () => ({
  useExamInfo: () => mocks.infoQ,
  useStartExamAttempt: () => ({
    mutate: mocks.startMutate,
    isPending: false,
    isError: false,
    error: null,
  }),
  useStartExamAttemptAccount: () => ({ mutate: mocks.accountMutate, ...mocks.accountState }),
  useSubmitExamAttempt: () => ({
    mutate: vi.fn(),
    isPending: false,
    isError: false,
    error: null,
  }),
}))

vi.mock('../portal/accounts', () => ({
  loadPortalSessionToken: () => mocks.savedToken,
  clearPortalSessionToken: mocks.clearToken,
  portalLogout: mocks.logout,
  portalSessionStudents: mocks.sessionStudents,
}))

vi.mock('../portal/accessUi', () => ({
  PortalLoginForm: ({ onLoggedIn }: { onLoggedIn: (r: PortalLoginResult) => void }) => (
    <button
      type="button"
      onClick={() => {
        if (mocks.loginResult) onLoggedIn(mocks.loginResult)
      }}
    >
      login-stub
    </button>
  ),
}))

const info: ExamInfo = {
  title: 'امتحان الرياضيات',
  group_name: 'مجموعة أ',
  status: 'published',
  duration_minutes: 30,
  max_attempts: 2,
  starts_at: null,
  ends_at: null,
  allow_review: false,
  questions_count: 1,
  total_points: 5,
  pass_score: 0,
  brand: { name: 'سنتر النور', logo_url: null, accent: null },
}

const attemptResult: ExamStartResult = {
  attempt_id: 'att-1',
  resumed: false,
  attempt_no: 1,
  started_at: '2026-12-03T10:00:00.000Z',
  deadline_at: null,
  duration_minutes: null,
  max_attempts: 2,
  attempts_used: 0,
  student_name: 'سارة فاطمة',
  exam_title: 'امتحان الرياضيات',
  allow_review: false,
  presentation: [{ id: 'q1', text: 'ما ناتج ٢+٢؟', points: 5, options: ['٣', '٤'] }],
}

const studentLogin: PortalLoginResult = {
  session_token: 'SESSION-TOK',
  role: 'student',
  username: 'E2DY27UC',
  teacher_id: 't1',
  student_id: 's1',
  students: [{ id: 's1', name: 'سارة فاطمة', code: 'E2DY27UC' }],
}

const guardianLogin: PortalLoginResult = {
  session_token: 'GUARDIAN-TOK',
  role: 'guardian',
  username: '01000000000',
  teacher_id: 't1',
  student_id: null,
  students: [{ id: 's1', name: 'سارة فاطمة', code: 'E2DY27UC' }],
}

const savedSessionInfo: PortalSessionInfo = {
  role: 'student',
  username: 'E2DY27UC',
  teacher_id: 't1',
  student_id: 's1',
  students: [{ id: 's1', name: 'سارة فاطمة', code: 'E2DY27UC' }],
}

function succeedStart(
  mutate: ReturnType<typeof vi.fn>,
  result: ExamStartResult = attemptResult,
) {
  mutate.mockImplementation((_arg: unknown, opts?: { onSuccess?: (r: ExamStartResult) => void }) =>
    opts?.onSuccess?.(result),
  )
}

beforeEach(() => {
  vi.clearAllMocks()
  mocks.infoQ = { isPending: false, isError: false, data: info }
  mocks.accountState = { isPending: false, isError: false, error: null }
  mocks.savedToken = null
  mocks.loginResult = null
  mocks.sessionStudents.mockResolvedValue(savedSessionInfo)
  mocks.logout.mockResolvedValue(undefined)
  succeedStart(mocks.startMutate)
  succeedStart(mocks.accountMutate)
  window.localStorage.clear()
})

afterEach(() => cleanup())

describe('ExamPage — مسار الكود كما هو (لا تغيير سلوكي)', () => {
  it('الكود يبدأ المحاولة من exam_start_attempt وحده وتظهر الأسئلة', () => {
    render(<ExamPage />)
    fireEvent.change(screen.getByPlaceholderText(t('exams.pageCodePlaceholder')), {
      target: { value: 'E2DY27UC' },
    })
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('exams.pageStartExam')) }))
    expect(mocks.startMutate).toHaveBeenCalledWith('E2DY27UC', expect.anything())
    expect(mocks.accountMutate).not.toHaveBeenCalled()
    expect(screen.getByText(/ما ناتج ٢\+٢؟/)).toBeTruthy()
  })
})

describe('ExamPage — الدخول بحساب الطالب (0121)', () => {
  it('نجاح الدخول يبدأ المحاولة بتوكن الجلسة ويربطها بملف الطالب', () => {
    mocks.loginResult = studentLogin
    render(<ExamPage />)
    fireEvent.click(screen.getByText('login-stub'))
    expect(mocks.accountMutate).toHaveBeenCalledWith('SESSION-TOK', expect.anything())
    expect(mocks.startMutate).not.toHaveBeenCalled()
    expect(screen.getByText(/ما ناتج ٢\+٢؟/)).toBeTruthy()
  })

  it('دخول ولي أمر لا يبدأ شيئاً: تلميح مصمم وإبطال الجلسة الخاطئة فوراً', () => {
    mocks.loginResult = guardianLogin
    render(<ExamPage />)
    fireEvent.click(screen.getByText('login-stub'))
    expect(mocks.accountMutate).not.toHaveBeenCalled()
    expect(mocks.logout).toHaveBeenCalledWith('GUARDIAN-TOK')
    expect(mocks.clearToken).toHaveBeenCalledWith('student')
    expect(screen.getByText(t('exams.apiErrStudentAccountHint'))).toBeTruthy()
    expect(screen.queryByText(/ما ناتج ٢\+٢؟/)).toBeNull()
  })

  it('طالب دخوله صحيح لكنه مش في مجموعة الامتحان: رفض مصمم بلا أي محتوى', () => {
    mocks.loginResult = studentLogin
    const denial = new Error('student not in exam group')
    mocks.accountMutate.mockImplementation(
      (_tok: unknown, opts?: { onError?: (e: Error) => void }) => {
        mocks.accountState.isError = true
        mocks.accountState.error = denial
        opts?.onError?.(denial)
      },
    )
    const { rerender } = render(<ExamPage />)
    fireEvent.click(screen.getByText('login-stub'))
    rerender(<ExamPage />)
    expect(screen.getByText(t('exams.apiErrNotInGroupHint'))).toBeTruthy()
    expect(screen.queryByText(/ما ناتج ٢\+٢؟/)).toBeNull()
  })

  it('جلسة طالب محفوظة على المتصفح تعرض زر المتابعة باسمه', async () => {
    mocks.savedToken = 'SAVED-TOK'
    render(<ExamPage />)
    const btn = await screen.findByRole('button', {
      name: new RegExp(t('exams.pageAccountContinue', { name: 'سارة فاطمة' })),
    })
    fireEvent.click(btn)
    expect(mocks.accountMutate).toHaveBeenCalledWith('SAVED-TOK', expect.anything())
  })
})

describe('ExamPage — زر الرجوع (إضافة المالك 2026-12-03)', () => {
  it('ظاهر في شاشة الدخول ويرجع للصفحة السابقة في السجل لزائر الرابط المباشر', () => {
    window.history.pushState({}, '')
    window.history.pushState({}, '')
    render(<ExamPage />)
    fireEvent.click(screen.getByRole('button', { name: t('shell.back') }))
    expect(mocks.navigate).toHaveBeenCalledWith(-1)
  })

  it('من دخل بحسابه يرجع لصفحته في بوابة الطالب لا للسجل', async () => {
    mocks.savedToken = 'SAVED-TOK'
    render(<ExamPage />)
    await screen.findByRole('button', {
      name: new RegExp(t('exams.pageAccountContinue', { name: 'سارة فاطمة' })),
    })
    fireEvent.click(screen.getByRole('button', { name: t('shell.back') }))
    expect(mocks.navigate).toHaveBeenCalledWith('/student-portal')
  })

  it('موجود أيضاً في شريط شاشة الحل اللاصق أثناء المحاولة', () => {
    window.history.pushState({}, '')
    window.history.pushState({}, '')
    render(<ExamPage />)
    fireEvent.change(screen.getByPlaceholderText(t('exams.pageCodePlaceholder')), {
      target: { value: 'E2DY27UC' },
    })
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('exams.pageStartExam')) }))
    const backButtons = screen.getAllByRole('button', { name: t('shell.back') })
    // واحد أعلى المحتوى (الصدفة) وواحد في الشريط اللاصق
    expect(backButtons).toHaveLength(2)
    fireEvent.click(backButtons[1])
    expect(mocks.navigate).toHaveBeenCalledWith(-1)
  })
})
