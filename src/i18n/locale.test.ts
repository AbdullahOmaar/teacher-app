import { afterEach, describe, expect, it, vi } from 'vitest'
import {
  LOCALE_STORAGE_KEY,
  dirFor,
  getLocale,
  isLocale,
  setLocale,
  subscribeLocale,
} from './locale'
import { setEnDictForTest, t } from './t'
import { ar } from './ar'
import { en } from './en'

/**
 * لغة العرض (MR-D65): الافتراضي العربي، التبديل يقلب اللغة والاتجاه
 * معاً، والاختيار تفضيل جهاز في localStorage يبقى بعد تسجيل الخروج
 * (تصنيفه في lib/logoutCleanup) فيعود بعد إعادة الدخول — وتكافؤ
 * القاموسين مفتاحاً بمفتاح حتى لا تسقط أي شاشة للعربية صامتاً.
 */

afterEach(() => {
  setEnDictForTest(null)
  setLocale('ar')
  localStorage.removeItem(LOCALE_STORAGE_KEY)
})

describe('الافتراضي والاتجاه', () => {
  it('الافتراضي عربي واتجاه المستند rtl', () => {
    expect(getLocale()).toBe('ar')
    expect(document.documentElement.lang).toBe('ar')
    expect(document.documentElement.dir).toBe('rtl')
  })

  it('dirFor: العربية rtl والإنجليزية ltr', () => {
    expect(dirFor('ar')).toBe('rtl')
    expect(dirFor('en')).toBe('ltr')
  })

  it('isLocale يقبل ar/en فقط', () => {
    expect(isLocale('ar')).toBe(true)
    expect(isLocale('en')).toBe(true)
    expect(isLocale('fr')).toBe(false)
    expect(isLocale(null)).toBe(false)
    expect(isLocale(undefined)).toBe(false)
  })
})

describe('التبديل', () => {
  it('setLocale(en) يطبّق lang/dir على المستند فوراً', () => {
    setLocale('en')
    expect(getLocale()).toBe('en')
    expect(document.documentElement.lang).toBe('en')
    expect(document.documentElement.dir).toBe('ltr')
  })

  it('الرجوع للعربية يعيد rtl', () => {
    setLocale('en')
    setLocale('ar')
    expect(document.documentElement.lang).toBe('ar')
    expect(document.documentElement.dir).toBe('rtl')
  })

  it('المشتركون يُبلَّغون عند كل تبديل', () => {
    const cb = vi.fn()
    const off = subscribeLocale(cb)
    setLocale('en')
    setLocale('ar')
    expect(cb).toHaveBeenCalledTimes(2)
    off()
    setLocale('en')
    expect(cb).toHaveBeenCalledTimes(2)
  })

  it('t() تقرأ من القاموس الإنجليزي بعد التبديل وتحميله', () => {
    setEnDictForTest(en)
    setLocale('en')
    expect(t('shell.toggleLanguage')).toBe('Switch language')
    expect(t('settings.languageLabel')).toBe('Display language')
  })

  it('جمع الإنجليزية بقواعد en: مفرد one وباقي الأعداد other', () => {
    setEnDictForTest(en)
    setLocale('en')
    expect(t('common.resultsCount', { count: 1 })).toBe('One result')
    expect(t('common.resultsCount', { count: 5 })).toBe('5 results')
    expect(t('atrisk.sessions', { count: 1 })).toBe('1 session')
    expect(t('atrisk.sessions', { count: 3 })).toBe('3 sessions')
  })

  it('بلا قاموس إنجليزي محمّل تسقط t() للعربية لا لفراغ', () => {
    setLocale('en')
    expect(t('shell.toggleLanguage')).toBe('تبديل اللغة')
  })

  it('العربية لا تتغير: t() بالافتراضي كما كانت قبل الخاصية', () => {
    expect(t('common.retry')).toBe('إعادة المحاولة')
    expect(t('shell.appName')).toBe('مستر')
  })
})

describe('الحفظ والبقاء بعد إعادة الدخول', () => {
  it('setLocale يكتب الاختيار في localStorage بمفتاح الثيم نفسه نمطاً', () => {
    setLocale('en')
    expect(localStorage.getItem(LOCALE_STORAGE_KEY)).toBe('en')
    setLocale('ar')
    expect(localStorage.getItem(LOCALE_STORAGE_KEY)).toBe('ar')
  })

  it('اختيار محفوظ يُقرأ عند إقلاع جديد (إعادة استيراد الوحدة = دخول جديد)', async () => {
    localStorage.setItem(LOCALE_STORAGE_KEY, 'en')
    vi.resetModules()
    const fresh = await import('./locale')
    expect(fresh.getLocale()).toBe('en')
    expect(document.documentElement.lang).toBe('en')
    expect(document.documentElement.dir).toBe('ltr')
  })

  it('قيمة مخزّنة فاسدة تسقط للعربية الآمنة', async () => {
    localStorage.setItem(LOCALE_STORAGE_KEY, 'fr')
    vi.resetModules()
    const fresh = await import('./locale')
    expect(fresh.getLocale()).toBe('ar')
    expect(document.documentElement.dir).toBe('rtl')
  })
})

describe('تكافؤ القاموسين', () => {
  function flatten(node: unknown, prefix = '', out = new Map<string, unknown>()) {
    if (typeof node !== 'object' || node === null) return out
    for (const [k, v] of Object.entries(node)) {
      const key = prefix ? `${prefix}.${k}` : k
      if (typeof v === 'object' && v !== null && !('other' in v)) {
        flatten(v, key, out)
      } else {
        out.set(key, v)
      }
    }
    return out
  }
  const phOf = (v: unknown): string[] => {
    const texts = typeof v === 'string' ? [v] : Object.values(v as Record<string, string>)
    const ph = new Set<string>()
    for (const s of texts) for (const m of s.matchAll(/\{(\w+)\}/g)) ph.add(m[1])
    return [...ph].sort()
  }

  it('نفس مجموعة المفاتيح حرفياً في اللغتين', () => {
    const arFlat = flatten(ar)
    const enFlat = flatten(en)
    expect([...enFlat.keys()].sort()).toEqual([...arFlat.keys()].sort())
    expect(enFlat.size).toBeGreaterThan(3000)
  })

  it('نفس وسائط {…} لكل مفتاح في اللغتين', () => {
    const arFlat = flatten(ar)
    const enFlat = flatten(en)
    for (const [k, v] of arFlat) {
      expect(phOf(enFlat.get(k)), k).toEqual(phOf(v))
    }
  })
})
