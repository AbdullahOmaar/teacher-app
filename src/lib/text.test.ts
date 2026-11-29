import { describe, expect, it } from 'vitest'
import { cleanText } from './text'

// تنظيف النصوص الحرة عند الحفظ (دفعة 11 — 143): قصّ + دمج مسافات داخلية.
describe('cleanText', () => {
  it('يقصّ الأطراف', () => {
    expect(cleanText('  أحمد  ')).toBe('أحمد')
    expect(cleanText('\n\tاسم\n')).toBe('اسم')
  })

  it('يدمج المسافات الداخلية المتتابعة في مسافة واحدة', () => {
    expect(cleanText('أحمد   محمد  علي')).toBe('أحمد محمد علي')
    expect(cleanText('اسم\t\tوسط\nاسم')).toBe('اسم وسط اسم')
  })

  it('يترك النص النظيف كما هو والفارغ فارغاً', () => {
    expect(cleanText('أحمد محمد')).toBe('أحمد محمد')
    expect(cleanText('')).toBe('')
    expect(cleanText('   ')).toBe('')
  })

  it('لا يمسّ المحتوى غير المسافات', () => {
    expect(cleanText('  01001234567  ')).toBe('01001234567')
    expect(cleanText('مدرسة  النيل  الخاصة')).toBe('مدرسة النيل الخاصة')
  })
})
