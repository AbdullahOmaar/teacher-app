import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { LoginPage } from './LoginPage'

// حالة مصادقة ثابتة: لا جلسة + Supabase مهيّأ — الصفحة تعرض النماذج
vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({
    session: null,
    user: null,
    loading: false,
    configured: true,
    signOut: async () => undefined,
  }),
}))

vi.mock('../../hooks/useTheme', () => ({
  useTheme: () => ({ mode: 'light', toggle: () => undefined }),
}))

// الماسكوت مخفي هنا: اللوجو يكفي — سلوك النماذج هو موضوع الاختبار
vi.mock('../../components/mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
  readMascotMirror: () => null,
  MASCOT_MIRROR_KEY: 'teacher-app-show-mascot',
}))

// طبقة api مُتحكَّم فيها: كل اختبار يمسك وعداً معلّقاً ليرى حالة
// الانتظار، ثم يحسمه نجاحاً أو خطأ ليرى تصفير الحالة (3A-914)
const api = vi.hoisted(() => ({
  signInWithEmail: vi.fn(),
  signInWithPhonePassword: vi.fn(),
  PhoneRateLimitError: class PhoneRateLimitError extends Error {
    retryAfterSeconds: number
    constructor(secs: number) {
      super('too_many_attempts')
      this.retryAfterSeconds = secs
    }
  },
  signInWithGoogle: vi.fn(),
  // بوابة إعداد جوجل (إصلاح العيب الحي 2026-11-28): خطاف الواجهة
  // يستهلكها عند كل رسم — الافتراضي «متاح» فتبقى بقية الاختبارات
  // على سلوكها، واختبارات البوابة تعيد ضبطها صراحةً
  googleProviderEnabled: vi.fn(),
  // نفس عقد الدالة الحقيقية (3A-931): تصنيف خطأ رجوع OAuth من
  // الاستعلام/المقطع لرسالة مصممة — الإلغاء نصّه والفشل نصّه،
  // والوصف الخام لا يظهر في أيٍّ منهما
  googleReturnErrorMessage: (search: string, hash: string): string | null => {
    const read = (raw: string) => {
      const p = new URLSearchParams(raw.replace(/^[?#]/, ''))
      return p.get('error') ?? p.get('error_code')
    }
    const err = read(search) ?? read(hash)
    if (!err) return null
    return err === 'access_denied'
      ? 'اتلغى الدخول بجوجل — تقدر تحاول تاني أو تدخل بالإيميل وكلمة المرور.'
      : 'تعذّر إتمام الدخول بجوجل — حاول تاني، أو ادخل بالإيميل وكلمة المرور.'
  },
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
  // نفس عقد الدالة الحقيقية (3A-911): رسالة عربية أو null — النصوص
  // هنا نسخة الاختبار من رسائل القاموس
  validateEmailField: (raw: string): string | null => {
    const email = raw.trim()
    if (!email) return 'اكتب بريدك الإلكتروني الأول.'
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return 'صيغة البريد الإلكتروني غير صحيحة.'
    return null
  },
}))
vi.mock('./api', () => api)

// افتراضي البوابة لكل الملف: المزود متاح — اختبارات البوابة وحدها
// تعيد ضبط المحاكاة قبل الرسم لترى الحالات الأخرى
api.googleProviderEnabled.mockResolvedValue(true)

/** وعد يُحسم يدوياً من الاختبار — يبقي الطلب «قيد التنفيذ» كما يراه المستخدم */
function deferred<T = void>() {
  let resolve!: (value: T | PromiseLike<T>) => void
  let reject!: (reason?: unknown) => void
  const promise = new Promise<T>((res, rej) => {
    resolve = res
    reject = rej
  })
  return { promise, resolve: (value?: T) => resolve(value as T), reject }
}

/** تفريغ الصفوف الدقيقة بعد حسم وعد — تصل تحديثات الحالة المعلّقة */
const flush = () => act(async () => {})

function renderLogin() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/login']}>
        <LoginPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

function fillEmailPassword() {
  // شاشة الدخول بقى فيها خانة واحدة؛ شاشة التسجيل لسه خانة بريد.
  const field =
    screen.queryByLabelText('الإيميل أو رقم الموبايل') ?? screen.getByLabelText('البريد الإلكتروني')
  fireEvent.change(field, {
    target: { value: 'teacher@example.com' },
  })
  fireEvent.change(screen.getByLabelText('كلمة المرور'), {
    target: { value: 'password123' },
  })
}

/** إرسال ثانٍ مباشر على النموذج — يتجاوز الزر المعطّل ليختبر حارس المعالج نفسه */
function resubmit(busyButton: HTMLElement) {
  const form = busyButton.closest('form')
  expect(form).toBeTruthy()
  if (form) fireEvent.submit(form)
}

// شاشة الدخول بعد قرار المالك ١١ ديسمبر: شريط واحد فوق الفورم (طريقة
// الدخول: إيميل/تليفون)، والانتقال للتسجيل بقى لينك صغير تحت زر الدخول —
// مفيش تاب «حساب جديد» تاني. الاختبارات بتفتح التسجيل من اللينك ده.
// 12 Dec 2026: تاب الدخول برقم الهاتف اتقفل على البرودكشن (قرار المالك)،
// فشريط الطريقة مش موجود والشريط الوحيد هو «تسجيل الدخول/حساب جديد» —
// أي إن الانتقال للتسجيل بقى تاب مش لينك. الهيلبر بيدعم الحالتين.
function openSignup(): void {
  const link = screen.queryByRole('button', { name: 'اعمل حساب جديد' })
  if (link) {
    fireEvent.click(link)
    return
  }
  fireEvent.click(screen.getByRole('tab', { name: 'حساب جديد' }))
}

describe('LoginPage — حالة تحميل أزرار الإرسال (3A-914)', () => {
  afterEach(() => {
    cleanup()
  })
  beforeEach(() => {
    api.signInWithEmail.mockReset()
    api.signUpWithEmail.mockReset()
    api.requestPasswordReset.mockReset()
    api.resendConfirmation.mockReset()
    api.confirmSignUpWithCode.mockReset()
    api.signInDemo.mockReset()
    api.checkSelfRegistrationAllowed.mockReset()
    api.claimTeacherInvites.mockReset()
    api.ensureTeacherProfile.mockReset()
    api.checkSelfRegistrationAllowed.mockResolvedValue(true)
    api.claimTeacherInvites.mockResolvedValue({ claimed: 0 })
    api.ensureTeacherProfile.mockResolvedValue(undefined)
    api.signInDemo.mockResolvedValue(undefined)
    api.resendConfirmation.mockResolvedValue(undefined)
  })

  it('دخول: مؤشر فوري (سبينر + نص + تعطيل) ومنع الإرسال المكرر وتصفير عند الخطأ', async () => {
    const d = deferred()
    api.signInWithEmail.mockReturnValue(d.promise)
    renderLogin()
    fillEmailPassword()

    fireEvent.click(screen.getByRole('button', { name: 'دخول' }))

    const busyBtn = screen.getByRole('button', { name: /جارٍ تسجيل الدخول/ }) as HTMLButtonElement
    expect(busyBtn.disabled).toBe(true)
    expect(busyBtn.getAttribute('aria-busy')).toBe('true')
    expect(busyBtn.querySelector('.animate-spin')).toBeTruthy()

    resubmit(busyBtn)
    expect(api.signInWithEmail.mock.calls.length).toBe(1)

    d.reject(new Error('البريد الإلكتروني أو كلمة المرور غير صحيحة.'))
    await flush()

    const idleBtn = screen.getByRole('button', { name: 'دخول' }) as HTMLButtonElement
    expect(idleBtn.disabled).toBe(false)
    expect(idleBtn.querySelector('.animate-spin')).toBeNull()
    expect(screen.getByRole('alert').textContent).toContain('غير صحيحة')
  })

  it('دخول: الحالة تتصفّر عند النجاح أيضاً — لا «جارٍ…» عالقة', async () => {
    const d = deferred()
    api.signInWithEmail.mockReturnValue(d.promise)
    renderLogin()
    fillEmailPassword()

    fireEvent.click(screen.getByRole('button', { name: 'دخول' }))
    expect(
      (screen.getByRole('button', { name: /جارٍ تسجيل الدخول/ }) as HTMLButtonElement).disabled,
    ).toBe(true)

    d.resolve()
    await flush()

    expect((screen.getByRole('button', { name: 'دخول' }) as HTMLButtonElement).disabled).toBe(false)
  })

  it('إنشاء حساب: مؤشر فوري ومنع مكرر وتصفير عند الخطأ', async () => {
    const d = deferred<{ hasSession: boolean; userId: string | null }>()
    api.signUpWithEmail.mockReturnValue(d.promise)
    renderLogin()
    openSignup()
    fireEvent.change(screen.getByLabelText('اسم المدرس'), {
      target: { value: 'مستر أحمد' },
    })
    fillEmailPassword()
    fireEvent.change(screen.getByLabelText('تأكيد كلمة المرور'), {
      target: { value: 'password123' },
    })

    fireEvent.click(screen.getByRole('button', { name: 'إنشاء الحساب' }))
    await flush()

    const busyBtn = screen.getByRole('button', { name: /جارٍ إنشاء الحساب/ }) as HTMLButtonElement
    expect(busyBtn.disabled).toBe(true)
    expect(busyBtn.querySelector('.animate-spin')).toBeTruthy()

    resubmit(busyBtn)
    expect(api.signUpWithEmail.mock.calls.length).toBe(1)

    d.reject(new Error('تعذّر إنشاء الحساب.'))
    await flush()

    const idleBtn = screen.getByRole('button', { name: 'إنشاء الحساب' }) as HTMLButtonElement
    expect(idleBtn.disabled).toBe(false)
    expect(screen.getByRole('alert').textContent).toContain('تعذّر إنشاء الحساب')
  })

  it('إنشاء حساب ثم تأكيد بالكود: زر التأكيد بمؤشر وحارس وتصفير عند خطأ الكود', async () => {
    api.signUpWithEmail.mockResolvedValue({ hasSession: false, userId: 'user-1' })
    api.signInWithEmail.mockRejectedValue(new Error('البريد لسه مش متأكد'))
    const d = deferred<{ userId: string | null }>()
    api.confirmSignUpWithCode.mockReturnValue(d.promise)
    renderLogin()
    openSignup()
    fireEvent.change(screen.getByLabelText('اسم المدرس'), {
      target: { value: 'مستر أحمد' },
    })
    fillEmailPassword()
    fireEvent.change(screen.getByLabelText('تأكيد كلمة المرور'), {
      target: { value: 'password123' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'إنشاء الحساب' }))
    await flush()

    // شاشة إدخال الكود ظهرت (نظام التأكيد مفعّل في هذا السيناريو)
    fireEvent.change(screen.getByLabelText('كود التحقق'), {
      target: { value: '123456' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'تأكيد ودخول' }))

    const busyBtn = screen.getByRole('button', { name: /جارٍ التأكيد/ }) as HTMLButtonElement
    expect(busyBtn.disabled).toBe(true)
    expect(busyBtn.querySelector('.animate-spin')).toBeTruthy()

    resubmit(busyBtn)
    expect(api.confirmSignUpWithCode.mock.calls.length).toBe(1)

    d.reject(new Error('الكود غير صحيح — راجعه وحاول تاني.'))
    await flush()

    const idleBtn = screen.getByRole('button', { name: 'تأكيد ودخول' }) as HTMLButtonElement
    expect(idleBtn.disabled).toBe(false)
    expect(screen.getByRole('alert').textContent).toContain('الكود غير صحيح')
  })

  it('نسيت كلمة المرور: مؤشر فوري ومنع مكرر وتصفير عند الخطأ', async () => {
    const d = deferred()
    api.requestPasswordReset.mockReturnValue(d.promise)
    renderLogin()
    fireEvent.click(screen.getByRole('button', { name: 'نسيت كلمة المرور؟' }))
    fireEvent.change(screen.getByLabelText('البريد الإلكتروني'), {
      target: { value: 'teacher@example.com' },
    })

    fireEvent.click(screen.getByRole('button', { name: 'إرسال رابط الاستعادة' }))

    const busyBtn = screen.getByRole('button', { name: /جارٍ الإرسال/ }) as HTMLButtonElement
    expect(busyBtn.disabled).toBe(true)
    expect(busyBtn.querySelector('.animate-spin')).toBeTruthy()

    resubmit(busyBtn)
    expect(api.requestPasswordReset.mock.calls.length).toBe(1)

    d.reject(new Error('تعذّر إرسال رسالة الاستعادة.'))
    await flush()

    const idleBtn = screen.getByRole('button', { name: 'إرسال رابط الاستعادة' }) as HTMLButtonElement
    expect(idleBtn.disabled).toBe(false)
    expect(screen.getByRole('alert').textContent).toContain('تعذّر إرسال رسالة الاستعادة')
  })
})

describe('LoginPage — تحقق البريد بالعربية بدل فقاعات المتصفح (3A-911)', () => {
  afterEach(() => {
    cleanup()
  })
  beforeEach(() => {
    api.signInWithEmail.mockReset()
    api.requestPasswordReset.mockReset()
  })

  it('دخول بلا بريد: رسالة عربية ولا يُستدعى الدخول', () => {
    renderLogin()
    fireEvent.change(screen.getByLabelText('كلمة المرور'), {
      target: { value: 'password123' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'دخول' }))
    expect(screen.getByRole('alert').textContent).toContain('اكتب الإيميل أو رقم الموبايل الأول')
    expect(api.signInWithEmail.mock.calls.length).toBe(0)
  })

  it('دخول ببريد فاسد الصيغة: رسالة الصيغة ولا يُستدعى الدخول', () => {
    renderLogin()
    fireEvent.change(screen.getByLabelText('الإيميل أو رقم الموبايل'), {
      target: { value: 'not-an-email@' },
    })
    fireEvent.change(screen.getByLabelText('كلمة المرور'), {
      target: { value: 'password123' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'دخول' }))
    expect(screen.getByRole('alert').textContent).toContain('صيغة البريد الإلكتروني غير صحيحة')
    expect(api.signInWithEmail.mock.calls.length).toBe(0)
  })

  it('رقم موبايل والعلم مقفول (برودكشن): يروح لفحص البريد ولا يلمس دالة الرقم', () => {
    renderLogin()
    fireEvent.change(screen.getByLabelText('الإيميل أو رقم الموبايل'), {
      target: { value: '01000000033' },
    })
    fireEvent.change(screen.getByLabelText('كلمة المرور'), {
      target: { value: 'password123' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'دخول' }))
    expect(screen.getByRole('alert').textContent).toContain('صيغة البريد الإلكتروني غير صحيحة')
    expect(api.signInWithPhonePassword.mock.calls.length).toBe(0)
  })

  it('دخول بلا كلمة مرور: رسالة عربية ولا يُستدعى الدخول', () => {
    renderLogin()
    fireEvent.change(screen.getByLabelText('الإيميل أو رقم الموبايل'), {
      target: { value: 'teacher@example.com' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'دخول' }))
    expect(screen.getByRole('alert').textContent).toContain('اكتب كلمة المرور الأول')
    expect(api.signInWithEmail.mock.calls.length).toBe(0)
  })

  it('نسيت كلمة المرور بلا بريد: رسالة عربية ولا يُطلب الكود', () => {
    renderLogin()
    fireEvent.click(screen.getByRole('button', { name: 'نسيت كلمة المرور؟' }))
    fireEvent.click(screen.getByRole('button', { name: 'إرسال رابط الاستعادة' }))
    expect(screen.getByRole('alert').textContent).toContain('اكتب بريدك الإلكتروني الأول')
    expect(api.requestPasswordReset.mock.calls.length).toBe(0)
  })
})

describe('LoginPage — الدخول بجوجل (3A-931)', () => {
  afterEach(() => {
    cleanup()
    window.history.pushState(null, '', '/')
  })
  beforeEach(() => {
    api.signInWithGoogle.mockReset()
    api.signInWithGoogle.mockResolvedValue(undefined)
    api.googleProviderEnabled.mockReset()
    api.googleProviderEnabled.mockResolvedValue(true)
  })

  it('الزر ظاهر في وضع الدخول وضغطته تستدعي OAuth مرة واحدة', async () => {
    renderLogin()
    await flush()
    fireEvent.click(screen.getByRole('button', { name: /الدخول بجوجل/ }))
    await flush()
    expect(api.signInWithGoogle.mock.calls.length).toBe(1)
  })

  it('الزر ظاهر في وضع التسجيل أيضاً — نفس الزر للوضعين', async () => {
    renderLogin()
    openSignup()
    await flush()
    fireEvent.click(screen.getByRole('button', { name: /الدخول بجوجل/ }))
    await flush()
    expect(api.signInWithGoogle.mock.calls.length).toBe(1)
  })

  it('الزر غائب في وضع نسيت كلمة المرور', () => {
    renderLogin()
    fireEvent.click(screen.getByRole('button', { name: 'نسيت كلمة المرور؟' }))
    expect(screen.queryByRole('button', { name: /الدخول بجوجل/ })).toBeNull()
  })

  it('فشل بدء التحويل: رسالة مصممة في التنبيه والزر يعود متاحاً', async () => {
    api.signInWithGoogle.mockRejectedValue(
      new Error('الدخول بجوجل مش مفعّل على المنصة لسه — ادخل بالإيميل وكلمة المرور دلوقتي.'),
    )
    renderLogin()
    await flush()
    fireEvent.click(screen.getByRole('button', { name: /الدخول بجوجل/ }))
    await flush()
    expect(screen.getByRole('alert').textContent).toContain('مش مفعّل على المنصة')
    expect(
      (screen.getByRole('button', { name: /الدخول بجوجل/ }) as HTMLButtonElement).disabled,
    ).toBe(false)
  })

  it('بوابة مقفولة (المزود غير مفعّل): الزر معطّل والرسالة المصممة ظاهرة تحته وOAuth لا يُستدعى', async () => {
    api.googleProviderEnabled.mockResolvedValue(false)
    renderLogin()
    await flush()
    const button = screen.getByRole('button', {
      name: /الدخول بجوجل/,
    }) as HTMLButtonElement
    expect(button.disabled).toBe(true)
    expect(screen.getByText(/مش مفعّل على المنصة لسه/)).toBeTruthy()
    fireEvent.click(button)
    await flush()
    expect(api.signInWithGoogle.mock.calls.length).toBe(0)
  })

  it('بوابة لم تحسم بعد (الفحص جارٍ): الزر معطّل بلا رسالة عدم إتاحة', async () => {
    api.googleProviderEnabled.mockReturnValue(new Promise<boolean>(() => {}))
    renderLogin()
    await flush()
    const button = screen.getByRole('button', {
      name: /الدخول بجوجل/,
    }) as HTMLButtonElement
    expect(button.disabled).toBe(true)
    expect(screen.queryByText(/مش مفعّل على المنصة لسه/)).toBeNull()
  })

  it('رجوع بإلغاء عند جوجل: رسالة الإلغاء المصممة تظهر والرابط يتنظّف', async () => {
    window.history.pushState(
      null,
      '',
      '/login?error=access_denied&error_description=User%20cancelled%20RAW',
    )
    renderLogin()
    await flush()
    const alert = screen.getByRole('alert')
    expect(alert.textContent).toContain('اتلغى الدخول بجوجل')
    expect(alert.textContent).not.toContain('RAW')
    expect(window.location.search).toBe('')
  })

  it('رجوع نظيف بلا معاملات خطأ: لا تنبيه يظهر', async () => {
    renderLogin()
    await flush()
    expect(screen.queryByRole('alert')).toBeNull()
  })
})

// ============================================================================
// خانة اسم المستخدم اتشالت من فورم التسجيل (قرار بودي: «خلاص متظهرش») —
// الاسم بيتولّد تلقائياً بعد التفعيل، فمفيش خانة بتقبل كتابة من غير ما تتحفظ.
// ============================================================================
describe('LoginPage — مفيش خانة اسم مستخدم في التسجيل (MR-D121)', () => {
  afterEach(() => {
    cleanup()
  })

  it('التسجيل: خانة اسم المستخدم وسطر «بيتولّد تلقائياً» مش ظاهرين', () => {
    renderLogin()
    openSignup()
    expect(screen.queryByLabelText('اسم المستخدم (بالإنجليزية)')).toBeNull()
    expect(screen.queryByText(/بيتولّد تلقائياً بعد تفعيل حسابك/)).toBeNull()
  })
})

// قرار المالك ١١ ديسمبر: شريط واحد فوق الفورم بدل شريطين مكررين. الاختبار
// ده بيقفل السلوك الجديد نفسه — لو حد رجّع التاب التاني، يقع فورًا.
describe('LoginPage — شريط واحد فوق الفورم (قرار ١١ ديسمبر)', () => {
  afterEach(() => {
    cleanup()
  })

  // 12 Dec 2026 (مساءً): تاب الرقم رجع مفتوح افتراضياً بعد ما الدخول بقى
  // بيتحقق من رقم المدرس المسجّل صاحب الإيميل عبر دالة phone-login.
  // 12 Dec 2026 (مساءً): التاب مقفول افتراضياً، وبيظهر بس في بيئة
  // اتحدد فيها VITE_PHONE_PASSWORD_ENABLED=true (الديمو).
  // 2026-12-12 (قرار بودي): شيل التابات — خانة واحدة للدخول، والتسجيل لينك.
  it('مفيش تابات خالص، وفيه خانة واحدة ولينك «اعمل حساب جديد»', () => {
    renderLogin()
    expect(screen.queryAllByRole('tab')).toHaveLength(0)
    expect(screen.getByLabelText('الإيميل أو رقم الموبايل')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'اعمل حساب جديد' })).toBeTruthy()
  })

  it('الانتقال للتسجيل بيفتحه وبيظهر خانة اسم المدرس', () => {
    renderLogin()
    expect(screen.queryByLabelText('اسم المدرس')).toBeNull()
    openSignup()
    expect(screen.getByLabelText('اسم المدرس')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'إنشاء الحساب' })).toBeTruthy()
  })
})

describe('LoginPage — CAPTCHA على الدخول والاستعادة (F5)', () => {
  afterEach(() => {
    cleanup()
    vi.unstubAllEnvs()
  })
  beforeEach(() => {
    api.signInWithEmail.mockReset()
    api.requestPasswordReset.mockReset()
    api.googleProviderEnabled.mockResolvedValue(true)
  })
  it('بمفتاح موقع وبلا توكن: الدخول مرفوض محلياً ولا نداء شبكة', async () => {
    vi.stubEnv('VITE_CAPTCHA_SITE_KEY', 'site-key-test')
    const { container } = renderLogin()
    fillEmailPassword()
    const form = container.querySelector('form')
    expect(form).toBeTruthy()
    if (form) fireEvent.submit(form)
    expect(await screen.findByText('كمّل تحدي «أنا لست روبوت» الأول وبعدين جرّب تاني.'))
    expect(api.signInWithEmail).not.toHaveBeenCalled()
  })
  it('بمفتاح موقع وبلا توكن: استعادة كلمة المرور مرفوضة محلياً ولا نداء شبكة', async () => {
    vi.stubEnv('VITE_CAPTCHA_SITE_KEY', 'site-key-test')
    const { container } = renderLogin()
    fireEvent.click(screen.getByRole('button', { name: /نسيت كلمة المرور/ }))
    fireEvent.change(screen.getByLabelText('البريد الإلكتروني'), {
      target: { value: 'teacher@example.com' },
    })
    const form = container.querySelector('form')
    expect(form).toBeTruthy()
    if (form) fireEvent.submit(form)
    expect(await screen.findByText('كمّل تحدي «أنا لست روبوت» الأول وبعدين جرّب تاني.'))
    expect(api.requestPasswordReset).not.toHaveBeenCalled()
  })
})
