import { describe, expect, it } from 'vitest'
import { postLoginTarget } from './postLoginTarget'

/**
 * وجهة ما بعد الدخول (3A-949 بند 6): الرئيسية دائماً — آخر صفحة
 * كان يقف عليها المستخدم لا تُستعاد، والاستثناء الوحيد فتح بارد
 * على رابط عميق (إشعار/رابط مباشر) علّمه الحارس بـ deepLink.
 */
describe('postLoginTarget — الدخول يفتح على الهوم دايمًا (3A-949)', () => {
  it('بلا حالة تنقّل (فتح مباشر لشاشة الدخول) = الرئيسية', () => {
    expect(postLoginTarget(null)).toBe('/')
    expect(postLoginTarget(undefined)).toBe('/')
  })

  it('مسار محفوظ بلا علم رابط عميق (استعادة جلسة) = الرئيسية لا آخر صفحة', () => {
    expect(postLoginTarget({ from: '/students' })).toBe('/')
    expect(postLoginTarget({ from: '/money' })).toBe('/')
  })

  it('علم رابط عميق صريح false (تنقّل داخلي) = الرئيسية', () => {
    expect(postLoginTarget({ from: '/students', deepLink: false })).toBe('/')
  })

  it('فتح بارد على رابط عميق (deepLink) = المسار المطلوب نفسه', () => {
    expect(postLoginTarget({ from: '/students', deepLink: true })).toBe('/students')
    expect(postLoginTarget({ from: '/invoices/abc', deepLink: true })).toBe('/invoices/abc')
  })

  it('المسار المطلوب هو /login نفسه = الرئيسية (لا حلقة توجيه)', () => {
    expect(postLoginTarget({ from: '/login', deepLink: true })).toBe('/')
  })

  it('مسار خارجي (http أو //) حتى مع علم الرابط العميق = الرئيسية', () => {
    expect(postLoginTarget({ from: 'https://example.com/x', deepLink: true })).toBe('/')
    expect(postLoginTarget({ from: '//example.com/x', deepLink: true })).toBe('/')
  })

  it('حالة فاسدة الصيغة (from غير نصي أو علم غير بولياني) = الرئيسية', () => {
    expect(postLoginTarget({ from: 42, deepLink: true })).toBe('/')
    expect(postLoginTarget({ from: '/students', deepLink: 'yes' })).toBe('/')
    expect(postLoginTarget('garbage')).toBe('/')
  })
})
