import { afterEach, describe, expect, it } from 'vitest'
import { ADMIN_INTRO_KEY, dismissAdminIntro, isAdminIntroDismissed } from './adminIntro'

// كارت «أول زيارة» في منطقة الأدمن (التصميم أ — قرار مالك 2026-12-12):
// الإغلاق تفضيل عرض على الجهاز، وغياب التخزين المحلي ما بيكسرش الصفحة.

afterEach(() => {
  localStorage.clear()
})

describe('adminIntro — إغلاق كارت الشرح', () => {
  it('افتراضياً الكارت ظاهر (مافيش مفتاح محفوظ)', () => {
    expect(isAdminIntroDismissed()).toBe(false)
  })

  it('الإغلاق بيتحفظ ويُقرأ تاني', () => {
    dismissAdminIntro()
    expect(localStorage.getItem(ADMIN_INTRO_KEY)).toBe('1')
    expect(isAdminIntroDismissed()).toBe(true)
  })

  it('قيمة غير متوقعة في المفتاح ما تُعتبرش إغلاقاً', () => {
    localStorage.setItem(ADMIN_INTRO_KEY, '0')
    expect(isAdminIntroDismissed()).toBe(false)
  })
})
