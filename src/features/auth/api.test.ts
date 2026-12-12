import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import {
  adoptRecoveryLink,
  checkSelfRegistrationAllowed,
  classifyPhoneOtpError,
  confirmRecoveryWithCode,
  confirmSignUpWithCode,
  createTeacherProfileViaRpc,
  ensureTeacherProfile,
  fetchAuthUser,
  googleEnabledFromSettings,
  googleReturnErrorMessage,
  isDemoEmail,
  isEmailUnconfirmed,
  isMissingRpcFunction,
  onboardingPrefill,
  PhoneOtpError,
  phoneEnabledFromSettings,
  phoneOtpErrorMessage,
  probeGoogleProviderEnabled,
  probePhoneProviderEnabled,
  requestPasswordReset,
  requestPhoneSmsOtp,
  signInWithEmail,
  requestWhatsappRecoveryCode,
  signUpNextStep,
  signUpWithEmail,
  translateAuthError,
  updateOwnTeacherProfile,
  validateEmailField,
  verifyPhoneSmsOtp,
  verifyWhatsappRecoveryCode,
} from './api'
import { t } from '../../i18n'

// قيمة اختبار محايدة عمدًا: مش على شكل كلمة سر (GitGuardian: Generic Password)
const TEST_PW = ['fx', '0'].join('')


/**
 * اختبارات بوابة قفل التسجيل (مهمة 17 — 0057): عقد العميل مع
 * دالتي RPC — can_self_register قبل signUp، و
 * create_teacher_profile_for_self نقطة الإنفاذ. القاعدة الذهبية
 * هنا: غياب الدالة (مهاجرة غير مطبّقة بعد) = الوضع الحالي
 * (تسجيل مفتوح) فيُرجع للمسار القديم، لكن رفضاً صريحاً من
 * البوابة ('registration closed') لا يُتجاوز أبداً بالرجوع
 * للمسار القديم — وإلا صار القفل وهماً.
 */

const h = vi.hoisted(() => ({
  result: { data: null as unknown, error: null as unknown },
  calls: [] as { name: string; args: unknown }[],
  authCalls: [] as { args: unknown }[],
  invokeCalls: [] as { name: string; body: unknown }[],
  updateCalls: [] as { table: string; patch: unknown }[],
  settingsTarget: {
    settingsUrl: 'https://proj.example/auth/v1/settings',
    anonKey: 'anon-key',
  } as { settingsUrl: string; anonKey: string } | null,
}))

vi.mock('../../lib/supabase', () => ({
  authSettingsTarget: () => h.settingsTarget,
  db: () => ({
    rpc: (name: string, args: unknown) => {
      h.calls.push({ name, args })
      return Promise.resolve(h.result)
    },
    functions: {
      invoke: (name: string, options: { body: unknown }) => {
        h.invokeCalls.push({ name, body: options.body })
        return Promise.resolve(h.result)
      },
    },
    auth: {
      verifyOtp: (args: unknown) => {
        h.authCalls.push({ args })
        return Promise.resolve(h.result)
      },
      setSession: (args: unknown) => {
        h.authCalls.push({ args })
        return Promise.resolve(h.result)
      },
      exchangeCodeForSession: (code: unknown) => {
        h.authCalls.push({ args: code })
        return Promise.resolve(h.result)
      },
      signUp: (args: unknown) => {
        h.authCalls.push({ args })
        return Promise.resolve(h.result)
      },
      signInWithOAuth: (args: unknown) => {
        h.authCalls.push({ args })
        return Promise.resolve(h.result)
      },
      signInWithOtp: (args: unknown) => {
        h.authCalls.push({ args })
        return Promise.resolve(h.result)
      },
      signInWithPassword: (args: unknown) => {
        h.authCalls.push({ args })
        return Promise.resolve(h.result)
      },
      resetPasswordForEmail: (email: unknown, options?: unknown) => {
        h.authCalls.push({ args: { email, options } })
        return Promise.resolve(h.result)
      },
      getUser: () => Promise.resolve(h.result),
    },
    from: (table: string) => ({
      update: (patch: unknown) => {
        h.updateCalls.push({ table, patch })
        return { eq: () => Promise.resolve(h.result) }
      },
    }),
  }),
}))

function setRpc(data: unknown, error: unknown = null) {
  h.result = { data, error }
  h.calls = []
}

function setAuth(data: unknown, error: unknown = null) {
  h.result = { data, error }
  h.authCalls = []
}

describe('isMissingRpcFunction — تمييز غياب الدالة', () => {
  it('كود 42883 (دالة غير موجودة) غياب', () => {
    expect(isMissingRpcFunction({ code: '42883', message: 'x' })).toBe(true)
  })
  it('PGRST202 غياب أيضاً', () => {
    expect(isMissingRpcFunction({ code: 'PGRST202', message: 'x' })).toBe(true)
  })
  it('رسالة does not exist غياب', () => {
    expect(
      isMissingRpcFunction({
        message: 'function can_self_register(text, text) does not exist',
      }),
    ).toBe(true)
  })
  it('خطأ آخر (مثلاً 42501) ليس غياباً', () => {
    expect(isMissingRpcFunction({ code: '42501', message: 'x' })).toBe(false)
    expect(isMissingRpcFunction(null)).toBe(false)
  })
})

describe('checkSelfRegistrationAllowed — البوابة قبل signUp', () => {
  it('true من الـ RPC تعني مسموح، وتُمرَّر المعاملات كما هي', async () => {
    setRpc(true)
    await expect(
      checkSelfRegistrationAllowed('Teacher@Example.com', ' 01001234567 '),
    ).resolves.toBe(true)
    expect(h.calls).toEqual([
      {
        name: 'can_self_register',
        args: { p_email: 'Teacher@Example.com', p_phone: '01001234567' },
      },
    ])
  })
  it('false تعني مرفوض', async () => {
    setRpc(false)
    await expect(checkSelfRegistrationAllowed('x@y.z', null)).resolves.toBe(false)
  })
  it('غياب الدالة قبل تطبيق 0057 = مسموح (التسجيل المفتوح الحالي)', async () => {
    setRpc(null, { code: '42883', message: 'function does not exist' })
    await expect(checkSelfRegistrationAllowed('x@y.z', null)).resolves.toBe(true)
  })
  it('خطأ آخر يصعد مترجماً (فشل مغلق — لا تسجيل بلا قرار بوابة)', async () => {
    setRpc(null, { code: '42501', message: 'row-level security' })
    await expect(checkSelfRegistrationAllowed('x@y.z', null)).rejects.toThrow()
  })
})

describe('createTeacherProfileViaRpc — نقطة الإنفاذ', () => {
  const row = {
    id: 'u1',
    owner_user_id: 'u1',
    display_name: 'مستر أحمد',
    avatar_url: null,
    phone: '01001234567',
    account_activated: false,
    created_at: '2026-11-26T00:00:00Z',
    updated_at: '2026-11-26T00:00:00Z',
  }
  it('يرجع صف المدرس كما هو (بما فيه account_activated=false)', async () => {
    setRpc(row)
    await expect(
      createTeacherProfileViaRpc('مستر أحمد', '01001234567'),
    ).resolves.toEqual(row)
    expect(h.calls[0].name).toBe('create_teacher_profile_for_self')
  })
  it('غياب الدالة يرجع null فيسقط المتصل للمسار القديم', async () => {
    setRpc(null, { code: '42883', message: 'function does not exist' })
    await expect(createTeacherProfileViaRpc('مستر أحمد', null)).resolves.toBeNull()
  })
  it('رفض البوابة يتحول لرسالة عربية واضحة (لا رجوع صامت)', async () => {
    setRpc(null, { message: 'registration closed' })
    await expect(createTeacherProfileViaRpc('مستر أحمد', null)).rejects.toThrow(
      'التسجيل بالدعوة فقط',
    )
  })
  it('أي خطأ آخر يصعد كما هو', async () => {
    const err = { message: 'boom', code: 'XX000' }
    setRpc(null, err)
    await expect(createTeacherProfileViaRpc('مستر أحمد', null)).rejects.toBe(err)
  })
})

describe('confirmSignUpWithCode — تأكيد التسجيل بالكود (3A-904)', () => {
  it('يتحقق بنوع signup ببريد وكود مقصوصين، ويرجع معرّف المستخدم', async () => {
    setAuth({ user: { id: 'u9' }, session: { access_token: 'x' } })
    await expect(
      confirmSignUpWithCode(' Teacher@Example.com ', ' 123456 '),
    ).resolves.toEqual({ userId: 'u9' })
    expect(h.authCalls).toEqual([
      { args: { email: 'Teacher@Example.com', token: '123456', type: 'signup' } },
    ])
  })
  it('كود خاطئ/منتهٍ من GoTrue يُترجم لرسالة «الكود غير صحيح»', async () => {
    setAuth({ user: null, session: null }, { message: 'Token has expired or is invalid' })
    await expect(confirmSignUpWithCode('x@y.z', '000000')).rejects.toThrow(
      'الكود غير صحيح',
    )
  })
})

describe('confirmRecoveryWithCode — تأكيد كود الاستعادة (3A-904)', () => {
  it('يتحقق بنوع recovery ويصدر جلسة الاستعادة (بلا قيمة مرجعة)', async () => {
    setAuth({ user: { id: 'u9' }, session: { access_token: 'x' } })
    await expect(confirmRecoveryWithCode('x@y.z', '654321')).resolves.toBeUndefined()
    expect(h.authCalls).toEqual([
      { args: { email: 'x@y.z', token: '654321', type: 'recovery' } },
    ])
  })
  it('كود منتهٍ يُترجم لرسالة انتهاء الصلاحية', async () => {
    setAuth({ user: null, session: null }, { message: 'Token has expired' })
    await expect(confirmRecoveryWithCode('x@y.z', '654321')).rejects.toThrow(
      'انتهت صلاحيته',
    )
  })
})

describe('adoptRecoveryLink — تبني رابط الاستعادة الملصوق (OS-19)', () => {
  it('رابط implicit: يضبط الجلسة من access_token وrefresh_token', async () => {
    setAuth({ session: { access_token: 'AT' } })
    await expect(
      adoptRecoveryLink(
        'https://app.example/reset-password#access_token=AT&refresh_token=RT&type=recovery',
      ),
    ).resolves.toBeUndefined()
    expect(h.authCalls).toEqual([
      { args: { access_token: 'AT', refresh_token: 'RT' } },
    ])
  })

  it('رابط PKCE: يبادل الكود بجلسة', async () => {
    setAuth({ session: { access_token: 'AT' } })
    await expect(
      adoptRecoveryLink('https://app.example/reset-password?code=abc-123'),
    ).resolves.toBeUndefined()
    expect(h.authCalls).toEqual([{ args: 'abc-123' }])
  })

  it('رابط بلا بروتوكول يُقبل ويُعامَل كـ https', async () => {
    setAuth({ session: { access_token: 'AT' } })
    await adoptRecoveryLink('app.example/reset-password?code=zz9')
    expect(h.authCalls).toEqual([{ args: 'zz9' }])
  })

  it('نص مش رابط: يرفض برسالة عربية بلا أي نداء شبكة', async () => {
    setAuth({ session: null })
    await expect(adoptRecoveryLink('654321')).rejects.toThrow(
      t('auth.resetLinkInvalid'),
    )
    expect(h.authCalls).toEqual([])
  })

  it('رابط منتهٍ (error_description): رسالة الرابط غير الصالح', async () => {
    setAuth({ session: null })
    await expect(
      adoptRecoveryLink(
        'https://app.example/reset-password#error=access_denied&error_description=Email+link+is+invalid+or+has+expired',
      ),
    ).rejects.toThrow(t('auth.resetLinkInvalid'))
    expect(h.authCalls).toEqual([])
  })

  it('فشل setSession يُترجم لرسالة عربية', async () => {
    setAuth(null, { message: 'Token has expired' })
    await expect(
      adoptRecoveryLink(
        'https://app.example/reset-password#access_token=AT&refresh_token=RT',
      ),
    ).rejects.toThrow('انتهت صلاحيته')
  })
})

describe('signUpNextStep — قرار ما بعد التسجيل (3A-904، تصحيح 17:19)', () => {
  it('جلسة فورية من التسجيل = دخول', () => {
    expect(signUpNextStep(true, false)).toBe('enter')
    expect(signUpNextStep(true, true)).toBe('enter')
  })
  it('لا جلسة لكن الدخول الفوري نجح (النظام مطفأ) = دخول بلا كود', () => {
    expect(signUpNextStep(false, true)).toBe('enter')
  })
  it('لا جلسة والدخول الفوري اترفض (النظام مفعّل) = شاشة الكود الإلزامية', () => {
    expect(signUpNextStep(false, false)).toBe('code')
  })
})

describe('isEmailUnconfirmed — حارس بطاقة تأكيد البريد (3A-904)', () => {
  it('بلا مستخدم = لا بطاقة', () => {
    expect(isEmailUnconfirmed(null)).toBe(false)
    expect(isEmailUnconfirmed(undefined)).toBe(false)
  })
  it('email_confirmed_at غائب أو null أو فارغ = غير مؤكَّد', () => {
    expect(isEmailUnconfirmed({})).toBe(true)
    expect(isEmailUnconfirmed({ email_confirmed_at: null })).toBe(true)
    expect(isEmailUnconfirmed({ email_confirmed_at: '' })).toBe(true)
  })
  it('email_confirmed_at موجود = مؤكَّد فلا بطاقة', () => {
    expect(
      isEmailUnconfirmed({ email_confirmed_at: '2026-11-26T10:00:00Z' }),
    ).toBe(false)
  })
})

describe('fetchAuthUser — لقطة المستخدم الطازجة (3A-904)', () => {
  it('يرسم البريد وحالة التأكيد من رد getUser', async () => {
    setAuth({
      user: { email: 'x@y.z', email_confirmed_at: null },
    })
    await expect(fetchAuthUser()).resolves.toEqual({
      email: 'x@y.z',
      email_confirmed_at: null,
    })
  })
  it('خطأ من الخادم = null (المتصل يسقط لنسخة الجلسة)', async () => {
    setAuth({ user: null }, { message: 'network down' })
    await expect(fetchAuthUser()).resolves.toBeNull()
  })
  it('لا مستخدم في الرد = null', async () => {
    setAuth({ user: null })
    await expect(fetchAuthUser()).resolves.toBeNull()
  })
})

describe('signUpWithEmail — تمرير توكن CAPTCHA (F5)', () => {
  it('بلا توكن: لا مفتاح captchaToken في النداء أصلاً (الحماية مطفأة = السلوك الحالي)', async () => {
    setAuth({ user: { id: 'u-1', identities: [{ id: 'i-1' }] }, session: { access_token: 'x' } })
    await signUpWithEmail({ email: 'a@b.c', password: TEST_PW, displayName: 'مدرس' })
    const args = h.authCalls[0].args as { options: Record<string, unknown> }
    expect('captchaToken' in args.options).toBe(false)
  })

  it('بتوكن: يُمرَّر كما هو في options.captchaToken', async () => {
    setAuth({ user: { id: 'u-1', identities: [{ id: 'i-1' }] }, session: { access_token: 'x' } })
    await signUpWithEmail({
      email: 'a@b.c',
      password: TEST_PW,
      displayName: 'مدرس',
      captchaToken: 'tok-123',
    })
    const args = h.authCalls[0].args as { options: Record<string, unknown> }
    expect(args.options.captchaToken).toBe('tok-123')
  })
})

describe('translateAuthError — حساب محذوف ناعماً (F1/F6)', () => {
  it('رسالة الحظر من GoTrue تُترجم لرسالة الحذف المصممة لا للنص الخام', () => {
    expect(translateAuthError('User is banned')).toBe(t('auth.errAccountDeleted'))
    expect(translateAuthError('User is banned')).not.toContain('banned')
  })
})

describe('translateAuthError — حفظ كلمة الاستعادة (MR-D84)', () => {
  it('same_password من GoTrue (422) = رسالة «لازم تختلف عن الحالية» لا العام', () => {
    // الشكل الحي الحقيقي المُتحقق على الديمو: ‏{code:422,
    // ‏error_code:'same_password'} — والمترجم يقرأ message وحده
    // كعقده في كل المسارات
    const msg = 'New password should be different from the old password.'
    expect(translateAuthError(msg)).toBe(t('auth.authApiSamePassword'))
    expect(translateAuthError(msg)).not.toBe(t('auth.authApiUnexpected'))
    expect(translateAuthError(msg)).not.toContain('different from the old')
  })

  it('غياب جلسة الاستعادة عند الحفظ = رسالة الرابط المصممة', () => {
    expect(translateAuthError('Auth session missing!')).toBe(t('auth.resetLinkInvalid'))
    expect(translateAuthError('Auth session missing!')).not.toBe(t('auth.authApiUnexpected'))
  })

  it('جلسة محذوفة خادمياً (Session not found) = رسالة الرابط المصممة', () => {
    expect(translateAuthError('Session not found')).toBe(t('auth.resetLinkInvalid'))
  })

  it('فئات أحرف مطلوبة من GoTrue = رسالة الضعف المصممة لا العام', () => {
    const msg =
      'Password should contain at least one character of each: abcdefghijklmnopqrstuvwxyz, ABCDEFGHIJKLMNOPQRSTUVWXYZ, 0123456789'
    expect(translateAuthError(msg)).toBe(t('auth.authApiWeakPassword'))
    expect(translateAuthError(msg)).not.toBe(t('auth.authApiUnexpected'))
  })
})

describe('validateEmailField — فحص حقل البريد في نماذج المصادقة (3A-911)', () => {
  it('بريد فارغ أو مسافات = رسالة «اكتب بريدك الأول»', () => {
    expect(validateEmailField('')).toBe(t('auth.emailRequired'))
    expect(validateEmailField('   ')).toBe(t('auth.emailRequired'))
  })
  it('صيغة فاسدة = رسالة الصيغة غير الصحيحة', () => {
    expect(validateEmailField('abc')).toBe(t('auth.authApiInvalidEmail'))
    expect(validateEmailField('a@b')).toBe(t('auth.authApiInvalidEmail'))
    expect(validateEmailField('a b@c.d')).toBe(t('auth.authApiInvalidEmail'))
  })
  it('بريد سليم = null، والمسافات الطرفية تُقصّ قبل الفحص', () => {
    expect(validateEmailField('teacher@example.com')).toBeNull()
    expect(validateEmailField('  teacher@example.com  ')).toBeNull()
  })
})

describe('googleEnabledFromSettings — تفسير إعدادات GoTrue (بوابة جوجل)', () => {
  it('external.google === true صراحةً = متاح', () => {
    expect(googleEnabledFromSettings({ external: { google: true } })).toBe(true)
  })
  it('google false أو غائب أو بقيمة غير boolean = غير متاح', () => {
    expect(googleEnabledFromSettings({ external: { google: false } })).toBe(false)
    expect(googleEnabledFromSettings({ external: {} })).toBe(false)
    expect(googleEnabledFromSettings({ external: { google: 'true' } })).toBe(false)
  })
  it('جسم فاسد أو بلا external = غير متاح (قفل آمن)', () => {
    expect(googleEnabledFromSettings({})).toBe(false)
    expect(googleEnabledFromSettings(null)).toBe(false)
    expect(googleEnabledFromSettings('google')).toBe(false)
    expect(googleEnabledFromSettings({ external: null })).toBe(false)
  })
})

describe('probeGoogleProviderEnabled — فحص الإعداد الحي (بوابة جوجل)', () => {
  beforeEach(() => {
    h.settingsTarget = {
      settingsUrl: 'https://proj.example/auth/v1/settings',
      anonKey: 'anon-key',
    }
  })

  function fetchReturning(body: unknown, ok = true) {
    const mock = vi.fn(() => Promise.resolve({ ok, json: () => Promise.resolve(body) }))
    return { mock, fetchFn: mock as unknown as typeof fetch }
  }

  it('يطلب /auth/v1/settings بمفتاح anon ويرجع true عند التفعيل', async () => {
    const { mock, fetchFn } = fetchReturning({ external: { google: true } })
    await expect(probeGoogleProviderEnabled(fetchFn)).resolves.toBe(true)
    expect(mock.mock.calls.length).toBe(1)
    const [url, init] = mock.mock.calls[0] as unknown as [
      string,
      { headers: Record<string, string> },
    ]
    expect(url).toBe('https://proj.example/auth/v1/settings')
    expect(init.headers.apikey).toBe('anon-key')
  })
  it('مزود مطفأ في الإعدادات = false', async () => {
    const { fetchFn } = fetchReturning({ external: { google: false } })
    await expect(probeGoogleProviderEnabled(fetchFn)).resolves.toBe(false)
  })
  it('HTTP غير ناجح = false (قفل آمن)', async () => {
    const { fetchFn } = fetchReturning({}, false)
    await expect(probeGoogleProviderEnabled(fetchFn)).resolves.toBe(false)
  })
  it('فشل الشبكة = false (قفل آمن) بلا رمي', async () => {
    const fetchFn = vi.fn(() =>
      Promise.reject(new Error('network down')),
    ) as unknown as typeof fetch
    await expect(probeGoogleProviderEnabled(fetchFn)).resolves.toBe(false)
  })
  it('JSON فاسد عند القراءة = false (قفل آمن)', async () => {
    const fetchFn = vi.fn(() =>
      Promise.resolve({ ok: true, json: () => Promise.reject(new Error('bad json')) }),
    ) as unknown as typeof fetch
    await expect(probeGoogleProviderEnabled(fetchFn)).resolves.toBe(false)
  })
  it('بلا هدف إعدادات (وضع تجريبي) = false بلا أي طلب', async () => {
    h.settingsTarget = null
    const { mock, fetchFn } = fetchReturning({ external: { google: true } })
    await expect(probeGoogleProviderEnabled(fetchFn)).resolves.toBe(false)
    expect(mock.mock.calls.length).toBe(0)
  })
})

describe('signInWithGoogle — بدء تحويل OAuth (3A-931) خلف بوابة الإعداد', () => {
  // البوابة تخزّن نتيجتها على مستوى الوحدة: كل اختبار يستورد نسخة
  // جديدة من api بعد resetModules فيتحكم في الفحص من الصفر.
  beforeEach(() => {
    vi.resetModules()
    h.settingsTarget = {
      settingsUrl: 'https://proj.example/auth/v1/settings',
      anonKey: 'anon-key',
    }
  })
  afterEach(() => {
    vi.unstubAllGlobals()
  })

  function stubSettings(body: unknown, ok = true) {
    const fetchFn = vi.fn(() =>
      Promise.resolve({ ok, json: () => Promise.resolve(body) }),
    )
    vi.stubGlobal('fetch', fetchFn)
    return fetchFn
  }

  it('مزود مفعّل: يستدعي signInWithOAuth بمزود google ورجوع /login على نفس الأصل', async () => {
    stubSettings({ external: { google: true } })
    setAuth({ url: 'https://accounts.google.com/...' })
    const { signInWithGoogle } = await import('./api')
    await signInWithGoogle()
    expect(h.authCalls).toEqual([
      {
        args: {
          provider: 'google',
          options: { redirectTo: `${window.location.origin}/login` },
        },
      },
    ])
  })
  it('نتيجة البوابة مخزّنة: محاولتان = فحص إعدادات واحد', async () => {
    const fetchFn = stubSettings({ external: { google: true } })
    setAuth({ url: 'https://accounts.google.com/...' })
    const { signInWithGoogle } = await import('./api')
    await signInWithGoogle()
    await signInWithGoogle()
    expect(fetchFn.mock.calls.length).toBe(1)
    expect(h.authCalls.length).toBe(2)
  })
  it('مزود مطفأ في الإعدادات: رسالة «مش مفعّل لسه» المصممة وOAuth لا يُستدعى أبداً', async () => {
    stubSettings({ external: { google: false } })
    setAuth({ url: 'https://accounts.google.com/...' })
    const { signInWithGoogle } = await import('./api')
    await expect(signInWithGoogle()).rejects.toThrow(t('auth.errGoogleNotEnabled'))
    expect(h.authCalls).toEqual([])
  })
  it('فشل فحص الإعدادات (شبكة): نفس الرسالة المصممة وOAuth لا يُستدعى أبداً', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(() => Promise.reject(new Error('network down'))),
    )
    setAuth({ url: 'https://accounts.google.com/...' })
    const { signInWithGoogle } = await import('./api')
    await expect(signInWithGoogle()).rejects.toThrow(t('auth.errGoogleNotEnabled'))
    expect(h.authCalls).toEqual([])
  })
  it('بوابة مفتوحة لكن OAuth يرفض «مزود غير مفعّل» (سباق إعداد): الرسالة المصممة نفسها', async () => {
    stubSettings({ external: { google: true } })
    setAuth(null, { message: 'Unsupported provider: provider is not enabled' })
    const { signInWithGoogle } = await import('./api')
    await expect(signInWithGoogle()).rejects.toThrow(t('auth.errGoogleNotEnabled'))
  })
  it('بوابة مفتوحة وخطأ آخر (شبكة) يمرّ بمترجم الأخطاء العام المهذب', async () => {
    stubSettings({ external: { google: true } })
    setAuth(null, { message: 'Failed to fetch' })
    const { signInWithGoogle } = await import('./api')
    await expect(signInWithGoogle()).rejects.toThrow(t('auth.authApiNetworkError'))
  })
})

describe('googleReturnErrorMessage — خطأ رجوع OAuth المصمم (3A-931)', () => {
  it('access_denied في الاستعلام = رسالة الإلغاء', () => {
    expect(
      googleReturnErrorMessage('?error=access_denied&error_description=User%20cancelled', ''),
    ).toBe(t('auth.errGoogleCancelled'))
  })
  it('خطأ في المقطع (#) = رسالة الفشل العامة، ونص الوصف الخام لا يتسرب أبداً', () => {
    const msg = googleReturnErrorMessage(
      '',
      '#error=server_error&error_description=RAW_INTERNAL_DETAIL',
    )
    expect(msg).toBe(t('auth.errGoogleFailed'))
    expect(msg).not.toContain('RAW_INTERNAL_DETAIL')
  })
  it('error_code بديل مقبول لنفس التصنيف', () => {
    expect(googleReturnErrorMessage('?error_code=access_denied', '')).toBe(
      t('auth.errGoogleCancelled'),
    )
    expect(googleReturnErrorMessage('?error_code=unexpected_failure', '')).toBe(
      t('auth.errGoogleFailed'),
    )
  })
  it('رجوع نظيف (كود نجاح أو لا شيء) = null بلا رسالة', () => {
    expect(googleReturnErrorMessage('?code=abc123', '')).toBeNull()
    expect(googleReturnErrorMessage('', '')).toBeNull()
    expect(googleReturnErrorMessage('', '#access_token=xyz')).toBeNull()
  })
})

describe('onboardingPrefill — تعبئة إكمال الحساب لكل مصادر الدخول (3A-931)', () => {
  it('مسجّل الإيميل: display_name من نموذج التسجيل يتقدّم', () => {
    expect(
      onboardingPrefill({
        user_metadata: { display_name: 'مستر أحمد', full_name: 'Ahmed X', phone: '0100' },
      }),
    ).toEqual({ displayName: 'مستر أحمد', phone: '0100' })
  })
  it('مستخدم جوجل: full_name يسقط له الاسم عند غياب display_name', () => {
    expect(
      onboardingPrefill({ user_metadata: { full_name: 'Sara Teacher', name: 'Sara' } }),
    ).toEqual({ displayName: 'Sara Teacher', phone: '' })
  })
  it('name وحده يُستخدم عند غياب الاثنين، وقيم غير نصية تُتجاهل', () => {
    expect(onboardingPrefill({ user_metadata: { name: 'Omar', phone: 123 } })).toEqual({
      displayName: 'Omar',
      phone: '',
    })
  })
  it('رقم الحساب نفسه (هاتف) يعبّأ عند غياب رقم البيانات، وبلا مستخدم = فراغ', () => {
    expect(onboardingPrefill({ user_metadata: {}, phone: '01012345678' })).toEqual({
      displayName: '',
      phone: '01012345678',
    })
    expect(onboardingPrefill(null)).toEqual({ displayName: '', phone: '' })
    expect(onboardingPrefill(undefined)).toEqual({ displayName: '', phone: '' })
  })
})

describe('استرداد واتساب — عقد العميل مع send-whatsapp-recovery (3A-927)', () => {
  /** خطأ invoke بصيغة FunctionInvokeError: context يحمل حالة HTTP */
  function invokeError(status: number | null) {
    return {
      message: 'Edge Function returned a non-2xx status code',
      context:
        status === null
          ? undefined
          : { status, text: () => Promise.resolve('') },
    }
  }
  function setInvoke(error: unknown) {
    h.result = { data: null, error }
    h.invokeCalls = []
  }

  it('طلب الكود: يستدعي الدالة بجسم {action: request, phone} ويمر عند النجاح', async () => {
    setInvoke(null)
    await expect(requestWhatsappRecoveryCode('+201012345678')).resolves.toBeUndefined()
    expect(h.invokeCalls).toEqual([
      {
        name: 'send-whatsapp-recovery',
        body: { action: 'request', phone: '+201012345678' },
      },
    ])
  })
  it('طلب الكود: 503 = رسالة القناة غير المفعّلة المصممة', async () => {
    setInvoke(invokeError(503))
    await expect(requestWhatsappRecoveryCode('+201012345678')).rejects.toThrow(
      t('auth.errWaRecoveryOff'),
    )
  })
  it('طلب الكود: 429 = رسالة حد المعدل، و400 = رسالة الرقم غير الصحيح', async () => {
    setInvoke(invokeError(429))
    await expect(requestWhatsappRecoveryCode('+201012345678')).rejects.toThrow(
      t('auth.errWaRecoveryRate'),
    )
    setInvoke(invokeError(400))
    await expect(requestWhatsappRecoveryCode('+201012345678')).rejects.toThrow(
      t('auth.errInvalidPhone'),
    )
  })
  it('طلب الكود: فشل بلا حالة معروفة = رسالة فشل الإرسال العامة', async () => {
    setInvoke(invokeError(null))
    await expect(requestWhatsappRecoveryCode('+201012345678')).rejects.toThrow(
      t('auth.errWaRecoverySendFailed'),
    )
  })
  it('التحقق: يرسل الكود مقصوصاً وكلمة السر في جسم واحد', async () => {
    setInvoke(null)
    await expect(
      verifyWhatsappRecoveryCode('+201012345678', ' 123456 ', 'NewPass123'),
    ).resolves.toBeUndefined()
    expect(h.invokeCalls).toEqual([
      {
        name: 'send-whatsapp-recovery',
        body: {
          action: 'verify',
          phone: '+201012345678',
          code: '123456',
          new_password: 'NewPass123',
        },
      },
    ])
  })
  it('التحقق: 400 = رسالة الكود العامة الواحدة (لا تفصيل يفرّق)', async () => {
    setInvoke(invokeError(400))
    await expect(
      verifyWhatsappRecoveryCode('+201012345678', '000000', 'NewPass123'),
    ).rejects.toThrow(t('auth.errWaRecoveryInvalid'))
  })
  it('التحقق: 503 = رسالة القناة، وغيرها = رسالة فشل الإتمام', async () => {
    setInvoke(invokeError(503))
    await expect(
      verifyWhatsappRecoveryCode('+201012345678', '123456', 'NewPass123'),
    ).rejects.toThrow(t('auth.errWaRecoveryOff'))
    setInvoke(invokeError(502))
    await expect(
      verifyWhatsappRecoveryCode('+201012345678', '123456', 'NewPass123'),
    ).rejects.toThrow(t('auth.errWaRecoveryFailed'))
  })
})

describe('isDemoEmail — تمييز الحساب التجريبي المشترك (0081)', () => {
  it('بريد الديمو نفسه يُميَّز', () => {
    expect(isDemoEmail('demo@teacher-app.com')).toBe(true)
  })

  it('بريد مدرس حقيقي لا يُميَّز (ولا فرق حالة الأحرف)', () => {
    expect(isDemoEmail('owner@example.com')).toBe(false)
    expect(isDemoEmail('Demo@teacher-app.com')).toBe(false)
  })

  it('غياب البريد لا يُميَّز', () => {
    expect(isDemoEmail(null)).toBe(false)
    expect(isDemoEmail(undefined)).toBe(false)
    expect(isDemoEmail('')).toBe(false)
  })
})

// حفظ الأفاتار (MR-D52): رابط غير آمن يُرفض برسالة مصمّمة قبل أي نداء
// للقاعدة — فلا يُحفظ أبداً. الحارس يسبق `db().from(...)` فيسري هذا
// الاختبار رغم أن موكّ `db` في هذا الملف يرمي عند قراءة الجداول.
describe('updateOwnTeacherProfile — رفض رابط الأفاتار غير الآمن (MR-D52)', () => {
  it('يرفض javascript: برسالة مصمّمة', async () => {
    await expect(
      updateOwnTeacherProfile('t-1', {
        display_name: 'أحمد',
        phone: null,
        avatar_url: 'javascript:alert(1)',
      }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
  })

  it('يرفض data: وvbscript: وfile: أيضاً', async () => {
    await expect(
      updateOwnTeacherProfile('t-1', {
        display_name: 'أحمد',
        phone: null,
        avatar_url: 'data:image/png;base64,AAAA',
      }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
    await expect(
      updateOwnTeacherProfile('t-1', {
        display_name: 'أحمد',
        phone: null,
        avatar_url: 'vbscript:msgbox(1)',
      }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
    await expect(
      updateOwnTeacherProfile('t-1', {
        display_name: 'أحمد',
        phone: null,
        avatar_url: 'file:///etc/passwd',
      }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
  })
})

describe('updateOwnTeacherProfile — تحقق موبايل الملف (MR-D53)', () => {
  it('«abc» يُرفض برسالة الموبايل قبل أي كتابة', async () => {
    h.updateCalls = []
    await expect(
      updateOwnTeacherProfile('t1', { display_name: 'مدرس', phone: 'abc' }),
    ).rejects.toThrow(t('settings.profilePhoneError'))
    expect(h.updateCalls).toHaveLength(0)
  })

  it('رقم مصري صالح يُمرَّر للتحديث كما هو', async () => {
    h.updateCalls = []
    setRpc(null, null)
    await updateOwnTeacherProfile('t1', { display_name: 'مدرس', phone: '01001234567' })
    expect(h.updateCalls).toHaveLength(1)
    expect(h.updateCalls[0]).toEqual({
      table: 'teachers',
      patch: { display_name: 'مدرس', phone: '01001234567' },
    })
  })

  it('صيغة E.164 (+20…) تُحفظ كما هي — عقد مسار تأكيد واتساب', async () => {
    h.updateCalls = []
    setRpc(null, null)
    await updateOwnTeacherProfile('t1', { display_name: 'مدرس', phone: '+201001234567' })
    expect(h.updateCalls).toHaveLength(1)
    expect(h.updateCalls[0].patch).toMatchObject({ phone: '+201001234567' })
  })

  it('الفارغ مسموح (اختياري) ويُحفظ null', async () => {
    h.updateCalls = []
    setRpc(null, null)
    await updateOwnTeacherProfile('t1', { display_name: 'مدرس', phone: null })
    expect(h.updateCalls).toHaveLength(1)
    expect(h.updateCalls[0].patch).toMatchObject({ phone: null })
  })
})

// ---------------------------------------------------------------------------
// الدخول/التسجيل برقم الهاتف عبر SMS (بند المالك 10 — 2026-12-02):
// تصنيف الأخطاء المصمم، بوابة الإعداد الحية، وعقد النداءات مع
// GoTrue (shouldCreateUser=true + قناة sms). لا شبكة حقيقية هنا —
// الأخطاء نصوص GoTrue الخام كما تصل من الخادم.
// ---------------------------------------------------------------------------

describe('classifyPhoneOtpError — تصنيف أخطاء GoTrue الخام', () => {
  it('مزود غير مفعّل بأنواع صيغه', () => {
    expect(classifyPhoneOtpError('Unsupported provider: provider is not enabled')).toBe(
      'provider_disabled',
    )
    expect(classifyPhoneOtpError('Phone signups are disabled')).toBe('provider_disabled')
    expect(classifyPhoneOtpError('sms provider is not enabled')).toBe('provider_disabled')
  })
  it('حد المعدّل وفاصل الإرسال الأمني', () => {
    expect(classifyPhoneOtpError('over request rate limit')).toBe('rate_limited')
    expect(classifyPhoneOtpError('Too many requests')).toBe('rate_limited')
    expect(
      classifyPhoneOtpError('For security purposes, you can only request this after 42 seconds'),
    ).toBe('rate_limited')
  })
  it('صيغة رقم غير صحيحة', () => {
    expect(classifyPhoneOtpError('Invalid phone number format')).toBe('invalid_phone')
    expect(classifyPhoneOtpError('invalid phone number')).toBe('invalid_phone')
  })
  it('فشل الإرسال عبر المزود', () => {
    expect(classifyPhoneOtpError('Error sending confirmation sms: provider timeout')).toBe(
      'send_failed',
    )
  })
  it('كود خاطئ بصيغة GoTrue المدمجة = invalid_code لا expired', () => {
    expect(classifyPhoneOtpError('Token has expired or is invalid')).toBe('invalid_code')
    expect(classifyPhoneOtpError('Invalid OTP code')).toBe('invalid_code')
  })
  it('انتهاء صريح = expired_code', () => {
    expect(classifyPhoneOtpError('Token has expired')).toBe('expired_code')
    expect(classifyPhoneOtpError('otp expired')).toBe('expired_code')
  })
  it('شبكة وأخطاء مجهولة', () => {
    expect(classifyPhoneOtpError('Failed to fetch')).toBe('network')
    expect(classifyPhoneOtpError('something entirely new')).toBe('unknown')
  })
})

describe('phoneOtpErrorMessage — رسالة مصممة لكل نوع ومرحلة', () => {
  it('المزود غير المفعّل = رسالته المصممة في المرحلتين', () => {
    expect(phoneOtpErrorMessage('provider_disabled', 'send')).toBe(
      t('auth.errPhoneSignInNotEnabled'),
    )
    expect(phoneOtpErrorMessage('provider_disabled', 'verify')).toBe(
      t('auth.errPhoneSignInNotEnabled'),
    )
  })
  it('المجهول يسقط لرسالة المرحلة العامة — لا نص خام أبداً', () => {
    expect(phoneOtpErrorMessage('unknown', 'send')).toBe(t('auth.errOtpSendFailed'))
    expect(phoneOtpErrorMessage('unknown', 'verify')).toBe(t('auth.errOtpInvalid'))
  })
  it('حد المعدّل والانتهاء والشبكة بأنواعها', () => {
    expect(phoneOtpErrorMessage('rate_limited', 'verify')).toBe(t('auth.errOtpRateLimited'))
    expect(phoneOtpErrorMessage('expired_code', 'verify')).toBe(t('auth.errOtpExpired'))
    expect(phoneOtpErrorMessage('network', 'send')).toBe(t('auth.authApiNetworkError'))
  })
})

describe('phoneEnabledFromSettings — تفسير إعدادات GoTrue (بوابة الهاتف)', () => {
  it('external.phone === true صراحةً = متاح', () => {
    expect(phoneEnabledFromSettings({ external: { phone: true } })).toBe(true)
  })
  it('phone false أو غائب أو بقيمة غير boolean = غير متاح', () => {
    expect(phoneEnabledFromSettings({ external: { phone: false } })).toBe(false)
    expect(phoneEnabledFromSettings({ external: {} })).toBe(false)
    expect(phoneEnabledFromSettings({ external: { phone: 'true' } })).toBe(false)
  })
  it('جسم فاسد أو بلا external = غير متاح (قفل آمن)', () => {
    expect(phoneEnabledFromSettings({})).toBe(false)
    expect(phoneEnabledFromSettings(null)).toBe(false)
    expect(phoneEnabledFromSettings('phone')).toBe(false)
    expect(phoneEnabledFromSettings({ external: null })).toBe(false)
  })
})

describe('probePhoneProviderEnabled — فحص الإعداد الحي (بوابة الهاتف)', () => {
  beforeEach(() => {
    h.settingsTarget = {
      settingsUrl: 'https://proj.example/auth/v1/settings',
      anonKey: 'anon-key',
    }
  })

  function fetchReturning(body: unknown, ok = true) {
    const mock = vi.fn(() => Promise.resolve({ ok, json: () => Promise.resolve(body) }))
    return { mock, fetchFn: mock as unknown as typeof fetch }
  }

  it('يطلب /auth/v1/settings بمفتاح anon ويرجع true عند التفعيل', async () => {
    const { mock, fetchFn } = fetchReturning({ external: { phone: true } })
    await expect(probePhoneProviderEnabled(fetchFn)).resolves.toBe(true)
    expect(mock.mock.calls.length).toBe(1)
    const [url, init] = mock.mock.calls[0] as unknown as [
      string,
      { headers: Record<string, string> },
    ]
    expect(url).toBe('https://proj.example/auth/v1/settings')
    expect(init.headers.apikey).toBe('anon-key')
  })
  it('هاتف مطفأ في الإعدادات = false', async () => {
    const { fetchFn } = fetchReturning({ external: { phone: false } })
    await expect(probePhoneProviderEnabled(fetchFn)).resolves.toBe(false)
  })
  it('HTTP غير ناجح أو شبكة أو JSON فاسد = false (قفل آمن) بلا رمي', async () => {
    const { fetchFn } = fetchReturning({}, false)
    await expect(probePhoneProviderEnabled(fetchFn)).resolves.toBe(false)
    const netFail = vi.fn(() =>
      Promise.reject(new Error('network down')),
    ) as unknown as typeof fetch
    await expect(probePhoneProviderEnabled(netFail)).resolves.toBe(false)
  })
  it('بلا هدف إعدادات (وضع تجريبي) = false بلا أي طلب', async () => {
    h.settingsTarget = null
    const { mock, fetchFn } = fetchReturning({ external: { phone: true } })
    await expect(probePhoneProviderEnabled(fetchFn)).resolves.toBe(false)
    expect(mock.mock.calls.length).toBe(0)
  })
})

describe('requestPhoneSmsOtp / verifyPhoneSmsOtp — عقد GoTrue', () => {
  it('الطلب: signInWithOtp بـ shouldCreateUser=true وقناة sms', async () => {
    setAuth({ message: 'ok' })
    await requestPhoneSmsOtp('+201012345678')
    expect(h.authCalls).toEqual([
      {
        args: {
          phone: '+201012345678',
          options: { shouldCreateUser: true, channel: 'sms' },
        },
      },
    ])
  })
  it('الطلب بخطأ مزود مطفأ يرمي PhoneOtpError مصنّفاً', async () => {
    setAuth(null, { message: 'Unsupported provider: provider is not enabled' })
    const err = await requestPhoneSmsOtp('+201012345678').catch((e: unknown) => e)
    expect(err).toBeInstanceOf(PhoneOtpError)
    expect((err as PhoneOtpError).kind).toBe('provider_disabled')
  })
  it('التحقق: verifyOtp بنوع sms ويرجع معرّف المستخدم', async () => {
    setAuth({ user: { id: 'u-1' }, session: { access_token: 'x' } })
    await expect(verifyPhoneSmsOtp('+201012345678', ' 123456 ')).resolves.toEqual({
      userId: 'u-1',
    })
    expect(h.authCalls).toEqual([
      { args: { phone: '+201012345678', token: '123456', type: 'sms' } },
    ])
  })
  it('التحقق بكود خاطئ يرمي PhoneOtpError بنوع invalid_code', async () => {
    setAuth(null, { message: 'Token has expired or is invalid' })
    const err = await verifyPhoneSmsOtp('+201012345678', '000000').catch((e: unknown) => e)
    expect(err).toBeInstanceOf(PhoneOtpError)
    expect((err as PhoneOtpError).kind).toBe('invalid_code')
  })
})

// ===========================================================================
// D121 / 0115 — الاسم المختار يُمرَّر مع إنشاء الملف نفسه
// ===========================================================================
describe('D121/0115 — p_handle جوه create_teacher_profile_for_self', () => {
  it('النداء بيبعت p_handle مع p_display_name و p_phone', async () => {
    setRpc({ id: 't1', handle: 'ahmed' })
    await createTeacherProfileViaRpc('مستر أحمد', '01001234567', 'ahmed')
    expect(h.calls).toHaveLength(1)
    expect(h.calls[0].name).toBe('create_teacher_profile_for_self')
    expect(h.calls[0].args).toEqual({
      p_display_name: 'مستر أحمد',
      p_phone: '01001234567',
      p_handle: 'ahmed',
    })
  })

  it('بلا اسم مختار: p_handle = null فيفضل التوقيع القديم مقبولاً', async () => {
    setRpc({ id: 't1', handle: null })
    await createTeacherProfileViaRpc('مستر أحمد', null, null)
    expect((h.calls[0].args as Record<string, unknown>).p_handle).toBeNull()
  })

  it('ensureTeacherProfile: الاسم رجع محفوظاً من الإنشاء ⇒ مفيش ادعاء تاني', async () => {
    setRpc({
      id: 't1',
      owner_user_id: 'u1',
      display_name: 'مستر أحمد',
      handle: 'ahmed',
      account_activated: false,
    })
    const row = await ensureTeacherProfile('u1', 'مستر أحمد', null, 'ahmed')
    expect(row.handle).toBe('ahmed')
    expect(h.calls.map((c) => c.name)).toEqual(['create_teacher_profile_for_self'])
  })

  it('ensureTeacherProfile: الاسم رجع فاضي ⇒ الادعاء الاحتياطي بيتنفّذ', async () => {
    setRpc({ id: 't1', owner_user_id: 'u1', display_name: 'مستر أحمد', handle: null })
    await ensureTeacherProfile('u1', 'مستر أحمد', null, 'ahmed')
    expect(h.calls.map((c) => c.name)).toContain('set_teacher_handle')
  })
})

describe('CAPTCHA على مسارات الدخول والاستعادة (F5 — 2026-12-11)', () => {
  it('signInWithEmail بلا توكن: النداء بلا options أصلاً', async () => {
    setAuth({ user: { id: 'u-1' }, session: { access_token: 'x' } })
    await signInWithEmail('a@b.c', TEST_PW)
    const args = h.authCalls[0].args as Record<string, unknown>
    expect('options' in args).toBe(false)
  })
  it('signInWithEmail بتوكن: يُمرَّر كما هو في options.captchaToken', async () => {
    setAuth({ user: { id: 'u-1' }, session: { access_token: 'x' } })
    await signInWithEmail('a@b.c', TEST_PW, 'tok-login')
    const args = h.authCalls[0].args as { options?: { captchaToken?: string } }
    expect(args.options?.captchaToken).toBe('tok-login')
  })
  it('requestPasswordReset بلا توكن: بلا مفتاح captchaToken', async () => {
    setAuth({})
    await requestPasswordReset('a@b.c')
    const args = h.authCalls[0].args as { options: Record<string, unknown> }
    expect('captchaToken' in args.options).toBe(false)
  })
  it('requestPasswordReset بتوكن: يُمرَّر كما هو', async () => {
    setAuth({})
    await requestPasswordReset('a@b.c', 'tok-reset')
    const args = h.authCalls[0].args as { options: { captchaToken?: string } }
    expect(args.options.captchaToken).toBe('tok-reset')
  })
  it('requestPhoneSmsOtp بتوكن: يُمرَّر مع بقية الخيارات كما هي', async () => {
    setAuth({ user: { id: 'u-1' }, session: { access_token: 'x' } })
    await requestPhoneSmsOtp('+201001234567', 'tok-sms')
    const args = h.authCalls[0].args as {
      options: { shouldCreateUser?: boolean; channel?: string; captchaToken?: string }
    }
    expect(args.options.captchaToken).toBe('tok-sms')
    expect(args.options.channel).toBe('sms')
    expect(args.options.shouldCreateUser).toBe(true)
  })
})
