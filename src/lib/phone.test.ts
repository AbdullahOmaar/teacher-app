import { describe, expect, it } from 'vitest'
import {
  isValidEgyptianMobile,
  normalizeEgyptianLocal,
  normalizeEgyptianPhone,
  normalizeStoredPhone,
  phoneSignInEnabledFromEnv,
  toLatinDigits,
  validateEgyptianMobile,
} from './phone'

// تطبيع أرقام الموبايل المصرية (P5-3): كل الصيغ الشائعة لصيغة E.164
// واحدة، وأي رقم خارج بادئات الموبايل المصرية يُرفض قبل أي طلب OTP.
describe('normalizeEgyptianPhone', () => {
  it('يقبل الصيغة المحلية 01xxxxxxxxx', () => {
    expect(normalizeEgyptianPhone('01012345678')).toBe('+201012345678')
    expect(normalizeEgyptianPhone('01112345678')).toBe('+201112345678')
    expect(normalizeEgyptianPhone('01212345678')).toBe('+201212345678')
    expect(normalizeEgyptianPhone('01512345678')).toBe('+201512345678')
  })

  it('يقبل الصيغ الدولية +20 و0020 و20', () => {
    expect(normalizeEgyptianPhone('+201012345678')).toBe('+201012345678')
    expect(normalizeEgyptianPhone('00201012345678')).toBe('+201012345678')
    expect(normalizeEgyptianPhone('201012345678')).toBe('+201012345678')
  })

  it('يقبل الجزء الوطني وحده ويتجاهل المسافات والشرطات', () => {
    expect(normalizeEgyptianPhone('1012345678')).toBe('+201012345678')
    expect(normalizeEgyptianPhone('010 1234 5678')).toBe('+201012345678')
    expect(normalizeEgyptianPhone('+20 101-234-5678')).toBe('+201012345678')
  })

  it('يرفض البادئات غير الموبايلية والأطوال الخاطئة', () => {
    expect(normalizeEgyptianPhone('01312345678')).toBeNull() // ليست بادئة موبايل
    expect(normalizeEgyptianPhone('01812345678')).toBeNull()
    expect(normalizeEgyptianPhone('0101234567')).toBeNull() // ناقص رقم
    expect(normalizeEgyptianPhone('010123456789')).toBeNull() // زائد رقم
    expect(normalizeEgyptianPhone('0223456789')).toBeNull() // خط أرضي قاهري
  })

  it('يرفض الأرقام الأجنبية والفراغ والحروف', () => {
    expect(normalizeEgyptianPhone('+441234567890')).toBeNull()
    expect(normalizeEgyptianPhone('')).toBeNull()
    expect(normalizeEgyptianPhone('010abcd5678')).toBeNull()
  })

  it('isValidEgyptianMobile يطابق التطبيع', () => {
    expect(isValidEgyptianMobile('01012345678')).toBe(true)
    expect(isValidEgyptianMobile('01312345678')).toBe(false)
  })
})

// تطبيع دفعة 11 (140/177): أرقام عربية تُقبل، والصفر المفقود يُستعاد
describe('toLatinDigits', () => {
  it('يحوّل الأرقام المشرقية والممتدة للاتينية ويترك الباقي', () => {
    expect(toLatinDigits('٠١٢٣٤٥٦٧٨٩')).toBe('0123456789')
    expect(toLatinDigits('۰۱۲۳۴۵۶۷۸۹')).toBe('0123456789')
    expect(toLatinDigits('٠١٠-١٢٣٤')).toBe('010-1234')
    expect(toLatinDigits('01012345678')).toBe('01012345678')
    expect(toLatinDigits('')).toBe('')
  })
})

describe('normalizeEgyptianPhone — أرقام عربية (140)', () => {
  it('يقبل موبايلاً كاملاً بأرقام عربية مشرقية', () => {
    expect(normalizeEgyptianPhone('٠١٠١٢٣٤٥٦٧٨')).toBe('+201012345678')
    expect(normalizeEgyptianPhone('٠١١١٢٢٢٣٣٣٤')).toBe('+201112223334')
  })
  it('يقبل الأرقام الممتدة (۰-۹)', () => {
    expect(normalizeEgyptianPhone('۰۱۰۱۲۳۴۵۶۷۸')).toBe('+201012345678')
  })
  it('يرفض رقماً عربياً ببادئة غير موبايلية', () => {
    expect(normalizeEgyptianPhone('٠١٣١٢٣٤٥٦٧٨')).toBeNull()
  })
})

describe('normalizeEgyptianLocal — صيغة التخزين الموحدة (177)', () => {
  it('يعيد 01xxxxxxxxx لكل صيغة إدخال صالحة', () => {
    expect(normalizeEgyptianLocal('01012345678')).toBe('01012345678')
    expect(normalizeEgyptianLocal('+201012345678')).toBe('01012345678')
    expect(normalizeEgyptianLocal('00201012345678')).toBe('01012345678')
    expect(normalizeEgyptianLocal('201012345678')).toBe('01012345678')
    expect(normalizeEgyptianLocal('010 1234 5678')).toBe('01012345678')
  })
  it('يستعيد الصفر المفقود لرقم وطني 10 أرقام يبدأ بـ 1', () => {
    expect(normalizeEgyptianLocal('1000000098')).toBe('01000000098')
    expect(normalizeEgyptianLocal('1012345678')).toBe('01012345678')
  })
  it('يحوّل الأرقام العربية ثم يوحّد الصيغة', () => {
    expect(normalizeEgyptianLocal('٠١٠١٢٣٤٥٦٧٨')).toBe('01012345678')
    expect(normalizeEgyptianLocal('١٠٠٠٠٠٠٠٩٨')).toBe('01000000098')
  })
  it('يرجع null لغير الصالح', () => {
    expect(normalizeEgyptianLocal('01312345678')).toBeNull()
    expect(normalizeEgyptianLocal('0101234567')).toBeNull()
    expect(normalizeEgyptianLocal('xyz789')).toBeNull()
    expect(normalizeEgyptianLocal('')).toBeNull()
  })
})

describe('normalizeStoredPhone — سياسة الحفظ', () => {
  it('الفارغ/الغائب يُترك كما هو', () => {
    expect(normalizeStoredPhone(null)).toBeNull()
    expect(normalizeStoredPhone('')).toBe('')
    expect(normalizeStoredPhone('   ')).toBe('   ')
  })
  it('الصالح يُوحَّد والغير صالح يُترك خاماً ليرفضه التحقق', () => {
    expect(normalizeStoredPhone('1000000098')).toBe('01000000098')
    expect(normalizeStoredPhone('٠١٠١٢٣٤٥٦٧٨')).toBe('01012345678')
    expect(normalizeStoredPhone('xyz789')).toBe('xyz789')
  })
})

// المدقق المشترك لمسارات الكتابة (MR-D44/MR-D53): يعيد الصيغة الموحدة
// ‏01xxxxxxxxx أو null — والفارغ أيضاً null (الحقل اختياري).
describe('validateEgyptianMobile', () => {
  it('الصيغة المحلية تمر كما هي موحّدة', () => {
    expect(validateEgyptianMobile('01001234567')).toBe('01001234567')
    expect(validateEgyptianMobile('01512345678')).toBe('01512345678')
  })

  it('الصيغة الدولية +20 تتوحّد محلية', () => {
    expect(validateEgyptianMobile('+201001234567')).toBe('01001234567')
    expect(validateEgyptianMobile('00201001234567')).toBe('01001234567')
  })

  it('الجزء الوطني وحده يُستعاد صفره المفقود', () => {
    expect(validateEgyptianMobile('1001234567')).toBe('01001234567')
    expect(validateEgyptianMobile('010 1234 5678')).toBe('01012345678')
  })

  it('الأرقام العربية المشرقية تُحوَّل للاتينية أولاً', () => {
    expect(validateEgyptianMobile('٠١٠٠١٢٣٤٥٦٧')).toBe('01001234567')
    expect(validateEgyptianMobile('۰۱۰۰۱۲۳۴۵۶۷')).toBe('01001234567')
  })

  it('«xyz789» مرفوض — إدخال عيب MR-D44 حرفياً', () => {
    expect(validateEgyptianMobile('xyz789')).toBeNull()
  })

  it('«abc» مرفوض — إدخال عيب MR-D53 حرفياً', () => {
    expect(validateEgyptianMobile('abc')).toBeNull()
  })

  it('خط أرضي/أجنبي/فراغ مرفوض', () => {
    expect(validateEgyptianMobile('0223456789')).toBeNull()
    expect(validateEgyptianMobile('+447911123456')).toBeNull()
    expect(validateEgyptianMobile('')).toBeNull()
    expect(validateEgyptianMobile('   ')).toBeNull()
  })
})

describe('phoneSignInEnabledFromEnv — علم الدخول بالهاتف عبر SMS', () => {
  it("لا يفتح إلا بالقيمة 'true' حرفياً", () => {
    expect(phoneSignInEnabledFromEnv({ VITE_PHONE_SIGNIN_ENABLED: 'true' })).toBe(true)
    expect(phoneSignInEnabledFromEnv({ VITE_PHONE_SIGNIN_ENABLED: 'false' })).toBe(false)
    expect(phoneSignInEnabledFromEnv({ VITE_PHONE_SIGNIN_ENABLED: '1' })).toBe(false)
    expect(phoneSignInEnabledFromEnv({})).toBe(false)
    expect(phoneSignInEnabledFromEnv({ VITE_PHONE_SIGNIN_ENABLED: true })).toBe(false)
  })
})
