import { describe, expect, it } from 'vitest'
import { isValidEgPhone, normalizeEgPhoneInput } from './api'

/**
 * تطبيع/تحقق رقم التليفون المصري (بند المالك 24 — 0109):
 * مرآة العميل لتطبيع المهاجرة الخادمي. الحلّ نفسه خادمي دائماً —
 * دي فحوص الشكل الودودة قبل النداء بس.
 */
describe('normalizeEgPhoneInput', () => {
  it('الرقم الوطني كما هو يبقى كما هو', () => {
    expect(normalizeEgPhoneInput('01001234567')).toBe('01001234567')
  })

  it('الدولي +20 / 0020 يرجع وطني', () => {
    expect(normalizeEgPhoneInput('+201001234567')).toBe('01001234567')
    expect(normalizeEgPhoneInput('00201001234567')).toBe('01001234567')
  })

  it('أرقام عربية ومشرقية ومسافات وشرطات تتطبيع', () => {
    expect(normalizeEgPhoneInput('٠١٠٠ ١٢٣٤٥٦٧')).toBe('01001234567')
    expect(normalizeEgPhoneInput('۰۱۰۰-۱۲۳۴۵۶۷')).toBe('01001234567')
  })

  it('صفر وطني ناقص بيرجع', () => {
    expect(normalizeEgPhoneInput('1001234567')).toBe('01001234567')
  })
})

describe('isValidEgPhone', () => {
  it('بيقبل شبكات 010/011/012/015 ويرفض غيرها والناقص', () => {
    expect(isValidEgPhone('01001234567')).toBe(true)
    expect(isValidEgPhone('01112345678')).toBe(true)
    expect(isValidEgPhone('01221234567')).toBe(true)
    expect(isValidEgPhone('01551234567')).toBe(true)
    expect(isValidEgPhone('01301234567')).toBe(false)
    expect(isValidEgPhone('0100123456')).toBe(false)
    expect(isValidEgPhone('')).toBe(false)
  })
})
