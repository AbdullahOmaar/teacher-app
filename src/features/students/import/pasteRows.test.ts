import { describe, expect, it } from 'vitest'

import { looksLikeHeader, normalizeDigits, parsePastedText, splitPasteLine } from './pasteRows'
import { TEMPLATE_HEADERS } from './logic'

// ===========================================================================
// OS-2020: لصق قائمة أسماء وأرقام مرة واحدة
// ===========================================================================
describe('splitPasteLine — فصل سطر واحد', () => {
  it('بيفصل بالتاب والفاصلة والشرطة والنقطتين', () => {
    expect(splitPasteLine('أحمد محمد\t01000000001')).toEqual(['أحمد محمد', '01000000001'])
    expect(splitPasteLine('أحمد محمد, 01000000001')).toEqual(['أحمد محمد', '01000000001'])
    expect(splitPasteLine('أحمد محمد - 01000000001')).toEqual(['أحمد محمد', '01000000001'])
    expect(splitPasteLine('أحمد محمد: 01000000001')).toEqual(['أحمد محمد', '01000000001'])
  })

  it('بيحوّل الأرقام العربية-الهندية للاتينية', () => {
    expect(splitPasteLine('أحمد ٠١٠٠٠٠٠٠٠٠١')).toEqual(['أحمد', '01000000001'])
    expect(normalizeDigits('١٢٣٤')).toBe('1234')
  })

  it('سطر باسم واحد بس بيرجع خانة واحدة (بلا رقم)', () => {
    expect(splitPasteLine('أحمد محمد')).toEqual(['أحمد محمد'])
  })
})

describe('looksLikeHeader — هل السطر الأول ترويسة', () => {
  it('بيعرف الترويسة العربية والإنجليزية', () => {
    expect(looksLikeHeader(['الاسم', 'رقم الموبايل'])).toBe(true)
    expect(looksLikeHeader(['Name', 'Phone'])).toBe(true)
  })

  it('مش ترويسة لو فيها رقم طويل أو مفيهاش كلمة اسم', () => {
    expect(looksLikeHeader(['أحمد محمد', '01000000001'])).toBe(false)
    expect(looksLikeHeader(['ملاحظات', 'حاجة'])).toBe(false)
  })
})

describe('parsePastedText — نص ملزوق → صفوف للمعاينة', () => {
  it('بيتجاهل الترويسة لو موجودة ويستخدم ترويسات النص', () => {
    const p = parsePastedText('الاسم\tرقم الموبايل\nأحمد\t01000000001\nمنى\t01000000002')
    expect(p.headers).toEqual(['الاسم', 'رقم الموبايل'])
    expect(p.rawRows).toEqual([
      ['أحمد', '01000000001'],
      ['منى', '01000000002'],
    ])
  })

  it('سطر فيه اسم ورقم = مفهوم، مش بيتعلّم في unclearRows', () => {
    const p = parsePastedText('أحمد 01000000001\nمنى 01000000002')
    expect(p.unclearRows).toEqual([])
  })

  it('بلا ترويسة: بيستخدم الترويسات الافتراضية وياخد كل السطور', () => {
    const p = parsePastedText('أحمد 01000000001\nمنى 01000000002')
    expect(p.headers).toEqual([TEMPLATE_HEADERS[1], TEMPLATE_HEADERS[4]])
    expect(p.rawRows.length).toBe(2)
  })

  it('بيتخطى السطور الفاضية', () => {
    const p = parsePastedText('أحمد 01000000001\n\n\nمنى 01000000002\n')
    expect(p.rawRows.length).toBe(2)
  })

  it('سطر بخانة واحدة يفضل صف لوحده عشان التصنيف يعلّمه خطأ', () => {
    const p = parsePastedText('أحمد 01000000001\nسطر غلط')
    expect(p.rawRows.length).toBe(2)
    expect(p.rawRows[1]).toEqual(['سطر غلط'])
    expect(p.unclearRows).toEqual([2])
  })

  it('نص فاضي = خطأ واضح مش صفر صفوف صامت', () => {
    expect(() => parsePastedText('   \n\n ')).toThrow()
  })
})
