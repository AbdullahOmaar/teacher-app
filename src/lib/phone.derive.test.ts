import { describe, expect, it } from 'vitest'
import {
  PHONE_EMAIL_DOMAIN,
  identifierFieldLabels,
  derivePhoneEmail,
  phonePasswordEnabledFromEnv,
  stripDerivedPhoneEmail,
} from './phone'

describe('derivePhoneEmail — البريد الداخلي المشتق من رقم الهاتف', () => {
  it('يبني بريداً من أرقام E.164 المصرية', () => {
    expect(derivePhoneEmail('+201012345678')).toBe(`201012345678@${PHONE_EMAIL_DOMAIN}`)
    expect(derivePhoneEmail('+201500000000')).toBe(`201500000000@${PHONE_EMAIL_DOMAIN}`)
  })

  it('يرفض أي رقم غير مصري أو غير مكتمل', () => {
    expect(derivePhoneEmail('')).toBeNull()
    expect(derivePhoneEmail(null)).toBeNull()
    expect(derivePhoneEmail(undefined)).toBeNull()
    expect(derivePhoneEmail('+15551234567')).toBeNull()
    expect(derivePhoneEmail('+2010123456')).toBeNull()
    expect(derivePhoneEmail('+2010123456789')).toBeNull()
    expect(derivePhoneEmail('abc')).toBeNull()
  })

  it('النطاق ثابت ولا يتغيّر', () => {
    expect(PHONE_EMAIL_DOMAIN).toBe('phone.mister.app')
  })
})

describe('stripDerivedPhoneEmail — لا بريد مشتق يوصل للمستخدم', () => {
  it('يستبدل البريد المشتق داخل رسالة خطأ', () => {
    const raw = 'User 201012345678@phone.mister.app already registered'
    const out = stripDerivedPhoneEmail(raw)
    expect(out).not.toContain('@phone.mister.app')
    expect(out).toContain('User')
  })

  it('يترك النصوص التي لا تحتوي بريداً مشتقاً كما هي', () => {
    expect(stripDerivedPhoneEmail('Invalid login credentials')).toBe('Invalid login credentials')
  })

  it('ينقّي أكثر من بريد في نفس النص', () => {
    const raw = 'a 201012345678@phone.mister.app b 201500000000@phone.mister.app'
    expect(stripDerivedPhoneEmail(raw)).not.toContain('@phone.mister.app')
  })
})

describe('phonePasswordEnabledFromEnv — العلم مقفول افتراضياً ويُفتح بـtrue', () => {
  it('مقفول عند غياب المتغيّر', () => {
    expect(phonePasswordEnabledFromEnv({})).toBe(false)
  })
  it('يُقفل بـfalse حرفياً', () => {
    expect(phonePasswordEnabledFromEnv({ VITE_PHONE_PASSWORD_ENABLED: 'false' })).toBe(false)
  })
  it('أي قيمة غير true تبقيه مقفولاً', () => {
    expect(phonePasswordEnabledFromEnv({ VITE_PHONE_PASSWORD_ENABLED: 'true' })).toBe(true)
    expect(phonePasswordEnabledFromEnv({ VITE_PHONE_PASSWORD_ENABLED: 'yes' })).toBe(false)
  })
})

describe('identifierFieldLabels — ليب خانة الدخول حسب العلم', () => {
  it('العلم مفتوح (الديمو): الخانة تقول إيميل أو رقم موبايل', () => {
    const l = identifierFieldLabels(true)
    expect(l.labelKey).toBe('auth.identifierLabel')
    expect(l.placeholderKey).toBe('auth.identifierPlaceholder')
  })
  it('العلم مقفول (البرودكشن): الخانة تقول بريد إلكتروني بس — مفيش وعد برقم', () => {
    const l = identifierFieldLabels(false)
    expect(l.labelKey).toBe('auth.emailLabel')
    expect(l.placeholderKey).toBeNull()
  })
})
