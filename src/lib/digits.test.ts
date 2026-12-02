import { describe, expect, it } from 'vitest'
import { normalizeArabicNumberText } from './digits'

// تطبيع النصوص الرقمية العربية (MR-D80): ما تكتبه لوحات المفاتيح العربية
// لازم يصل للتحليل العددي بصيغة لاتينية، والقيم الفاسدة تفضل فاسدة.
describe('normalizeArabicNumberText — MR-D80', () => {
  it('يحوّل الأرقام المشرقية (٠-٩) للاتينية', () => {
    expect(normalizeArabicNumberText('٠١٢٣٤٥٦٧٨٩')).toBe('0123456789')
    expect(normalizeArabicNumberText('١٨')).toBe('18')
  })

  it('يحوّل الأرقام الممتدة/الفارسية (۰-۹) للاتينية', () => {
    expect(normalizeArabicNumberText('۰۱۲۳۴۵۶۷۸۹')).toBe('0123456789')
    expect(normalizeArabicNumberText('۱۸')).toBe('18')
  })

  it('الفاصلة العشرية العربية «٫» تصبح نقطة', () => {
    expect(normalizeArabicNumberText('١٢٫٥')).toBe('12.5')
    expect(normalizeArabicNumberText('۱۲٫۵')).toBe('12.5')
  })

  it('فاصلة الآلاف العربية «٬» تُحذف', () => {
    expect(normalizeArabicNumberText('١٬٢٥٠')).toBe('1250')
    expect(normalizeArabicNumberText('١٬٢٥٠٫٥')).toBe('1250.5')
  })

  it('خليط لاتيني/عربي في نفس النص يُحوَّل كله', () => {
    expect(normalizeArabicNumberText('1٨')).toBe('18')
    expect(normalizeArabicNumberText('١2')).toBe('12')
  })

  it('النص اللاتيني والحروف غير الرقمية يمرّان بلا تغيير (الرفض شغل التحليل بعده)', () => {
    expect(normalizeArabicNumberText('12.5')).toBe('12.5')
    expect(normalizeArabicNumberText('abc')).toBe('abc')
    expect(normalizeArabicNumberText('-٥')).toBe('-5')
    expect(normalizeArabicNumberText('')).toBe('')
  })
})
