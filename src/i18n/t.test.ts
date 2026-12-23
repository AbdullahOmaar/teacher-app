import { describe, expect, it } from 'vitest'
import { t } from './t'
import { pluralCategory } from './format'

describe('t — قاموس i18n المنزلي (W7 — R-4/R-5)', () => {
  it('مفتاح بسيط يطابق النص القائم حرفياً', () => {
    expect(t('common.retry')).toBe('إعادة المحاولة')
    expect(t('common.loading')).toBe('بنحمّل…')
    expect(t('shell.title.money')).toBe('المصروفات والأرباح')
    expect(t('common.invoices')).toBe('الفواتير')
  })
  it('استيفاء {name} من الوسائط', () => {
    expect(t('common.resultsCount', { count: 0 })).toBe('0 نتيجة')
  })
  it('صيغ جمع CLDR لعدّاد النتائج (PAT-7)', () => {
    expect(t('common.resultsCount', { count: 1 })).toBe('نتيجة واحدة')
    expect(t('common.resultsCount', { count: 2 })).toBe('نتيجتان')
    expect(t('common.resultsCount', { count: 7 })).toBe('7 نتائج')
    expect(t('common.resultsCount', { count: 50 })).toBe('50 نتيجة')
    expect(t('common.resultsCount', { count: 100 })).toBe('100 نتيجة')
  })
  it('وسيط مفقود يبقى ظاهراً بدل فراغ صامت', () => {
    expect(t('common.resultsCount')).toBe('{count} نتيجة')
  })
  it('أجزاء بروتوتايب لا تتسرب من سلسلة الوراثة (تصليب 3A-302)', () => {
    const raw = t as unknown as (k: string) => string
    expect(raw('__proto__')).toBe('__proto__')
    expect(raw('common.__proto__')).toBe('common.__proto__')
    expect(raw('common.constructor')).toBe('common.constructor')
    expect(raw('common.toString')).toBe('common.toString')
  })
})

describe('support.messagesCount — صيغة عدد الرسائل (طلب المالك 2026-12-13)', () => {
  it('واحدة/اثنتان/3–10/11–99/100+', () => {
    expect(t('support.messagesCount', { count: 1 })).toBe('رسالة واحدة')
    expect(t('support.messagesCount', { count: 2 })).toBe('رسالتان')
    expect(t('support.messagesCount', { count: 3 })).toBe('3 رسائل')
    expect(t('support.messagesCount', { count: 10 })).toBe('10 رسائل')
    expect(t('support.messagesCount', { count: 11 })).toBe('11 رسالة')
    expect(t('support.messagesCount', { count: 50 })).toBe('50 رسالة')
    expect(t('support.messagesCount', { count: 100 })).toBe('100 رسالة')
    expect(t('support.messagesCount', { count: 0 })).toBe('لا رسائل')
  })
})

describe('pluralCategory — فئات CLDR العربية الست', () => {
  it('zero/one/two/few/many/other', () => {
    expect(pluralCategory(0)).toBe('zero')
    expect(pluralCategory(1)).toBe('one')
    expect(pluralCategory(2)).toBe('two')
    expect(pluralCategory(5)).toBe('few')
    expect(pluralCategory(50)).toBe('many')
    expect(pluralCategory(100)).toBe('other')
    expect(pluralCategory(102)).toBe('other')
  })
})
