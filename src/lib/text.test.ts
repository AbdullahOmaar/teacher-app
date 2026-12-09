import { describe, expect, it } from 'vitest'
import { cleanText, stripHtmlTags } from './text'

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

// نزع الوسوم من الأسماء عند الحفظ (D6) — الوسم يزول ويبقى النص.
describe('stripHtmlTags', () => {
  it('ينزع الوسوم ويبقي المحتوى النصي', () => {
    expect(stripHtmlTags('<b>x</b> TEST')).toBe('x TEST')
    expect(stripHtmlTags('<p>أحمد</p> محمد')).toBe('أحمد محمد')
    expect(stripHtmlTags('<a href="https://x">اسم</a>')).toBe('اسم')
  })

  it('يترك الاسم النظيف وعلامات المقارنة كما هي', () => {
    expect(stripHtmlTags('أحمد محمد')).toBe('أحمد محمد')
    expect(stripHtmlTags('أصغر من 5 > 3')).toBe('أصغر من 5 > 3')
    expect(stripHtmlTags('')).toBe('')
  })

  it('مع cleanText: الاسم الملصوق بوسوم يخرج نظيفاً', () => {
    expect(cleanText(stripHtmlTags('  <b>أحمد</b>   محمد  '))).toBe('أحمد محمد')
  })
})
