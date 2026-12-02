import { describe, expect, it } from 'vitest'
import {
  clearPhoneVerifyFailures,
  isCompleteOtpCode,
  phoneVerifyWaitSeconds,
  recordPhoneVerifyFailure,
} from './phoneSignIn'

/**
 * منطق تدفق هاتف SMS النقي (بند المالك 10): تشكيل الكود وخنق
 * محاولات التحقق — مرآة سياسة F2 (lib/loginThrottle) بمفتاح
 * الرقم: أول فشلين بلا قفل، الثالث يقفل 15 ثانية تصاعدياً،
 * والنجاح يصفّر. التخزين وهمي في الذاكرة بلا أي شبكة.
 */

function fakeStorage() {
  const map = new Map<string, string>()
  return {
    getItem: (k: string) => map.get(k) ?? null,
    setItem: (k: string, v: string) => {
      map.set(k, v)
    },
    removeItem: (k: string) => {
      map.delete(k)
    },
  }
}

const PHONE = '+201012345678'
const T0 = 1_700_000_000_000

describe('isCompleteOtpCode — تشكيل الكود', () => {
  it('6 أرقام (مع قصّ المسافات) = مكتمل', () => {
    expect(isCompleteOtpCode('123456')).toBe(true)
    expect(isCompleteOtpCode(' 123456 ')).toBe(true)
  })
  it('أقصر/أطول/حروف = غير مكتمل', () => {
    expect(isCompleteOtpCode('12345')).toBe(false)
    expect(isCompleteOtpCode('1234567')).toBe(false)
    expect(isCompleteOtpCode('12345a')).toBe(false)
    expect(isCompleteOtpCode('')).toBe(false)
  })
})

describe('خنق محاولات التحقق — سياسة F2 بمفتاح الرقم', () => {
  it('أول فشلين بلا قفل، والثالث يقفل 15 ثانية', () => {
    const s = fakeStorage()
    expect(recordPhoneVerifyFailure(s, PHONE, T0)).toBe(0)
    expect(recordPhoneVerifyFailure(s, PHONE, T0)).toBe(0)
    expect(recordPhoneVerifyFailure(s, PHONE, T0)).toBe(15)
    expect(phoneVerifyWaitSeconds(s, PHONE, T0 + 1000)).toBe(14)
  })
  it('القفل يتصاعد مع استمرار الفشل وينتهي بمرور وقته', () => {
    const s = fakeStorage()
    recordPhoneVerifyFailure(s, PHONE, T0)
    recordPhoneVerifyFailure(s, PHONE, T0)
    recordPhoneVerifyFailure(s, PHONE, T0) // قفل 15ث
    const after = T0 + 16_000
    expect(phoneVerifyWaitSeconds(s, PHONE, after)).toBe(0)
    expect(recordPhoneVerifyFailure(s, PHONE, after)).toBe(30)
  })
  it('النجاح يصفّر العدّاد نهائياً', () => {
    const s = fakeStorage()
    recordPhoneVerifyFailure(s, PHONE, T0)
    recordPhoneVerifyFailure(s, PHONE, T0)
    recordPhoneVerifyFailure(s, PHONE, T0)
    clearPhoneVerifyFailures(s, PHONE)
    expect(phoneVerifyWaitSeconds(s, PHONE, T0)).toBe(0)
    expect(recordPhoneVerifyFailure(s, PHONE, T0)).toBe(0)
  })
  it('أرقام مختلفة عدّادات مستقلة', () => {
    const s = fakeStorage()
    recordPhoneVerifyFailure(s, PHONE, T0)
    recordPhoneVerifyFailure(s, PHONE, T0)
    recordPhoneVerifyFailure(s, PHONE, T0)
    expect(phoneVerifyWaitSeconds(s, '+201112345678', T0)).toBe(0)
  })
})
