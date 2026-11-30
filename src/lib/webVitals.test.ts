import { describe, expect, it } from 'vitest'
import { rateWebVital, reportWebVital } from './webVitals'

// اختبارات عتبات تقييم Web Vitals (PR-08 / P-21): العتبات القياسية
// (web.dev) — عند الحد بالضبط = الشريحة الأدنى (جيد/يحتاج تحسين).
describe('تقييم LCP', () => {
  it('2500 أو أقل = good', () => {
    expect(rateWebVital('LCP', 1200)).toBe('good')
  })
  it('حتى 4000 = needs-improvement', () => {
    expect(rateWebVital('LCP', 3200)).toBe('needs-improvement')
  })
  it('فوق 4000 = poor', () => {
    expect(rateWebVital('LCP', 5100)).toBe('poor')
  })
})

describe('تقييم CLS', () => {
  it('0.1 أو أقل = good', () => {
    expect(rateWebVital('CLS', 0.04)).toBe('good')
  })
  it('حتى 0.25 = needs-improvement', () => {
    expect(rateWebVital('CLS', 0.18)).toBe('needs-improvement')
  })
  it('فوق 0.25 = poor', () => {
    expect(rateWebVital('CLS', 0.4)).toBe('poor')
  })
})

describe('تقييم INP', () => {
  it('200 أو أقل = good', () => {
    expect(rateWebVital('INP', 120)).toBe('good')
  })
  it('حتى 500 = needs-improvement', () => {
    expect(rateWebVital('INP', 340)).toBe('needs-improvement')
  })
  it('فوق 500 = poor', () => {
    expect(rateWebVital('INP', 900)).toBe('poor')
  })
})

describe('تقييم FCP', () => {
  it('1800 أو أقل = good', () => {
    expect(rateWebVital('FCP', 900)).toBe('good')
  })
  it('حتى 3000 = needs-improvement', () => {
    expect(rateWebVital('FCP', 2400)).toBe('needs-improvement')
  })
  it('فوق 3000 = poor', () => {
    expect(rateWebVital('FCP', 4200)).toBe('poor')
  })
})

describe('تقييم TTFB', () => {
  it('800 أو أقل = good', () => {
    expect(rateWebVital('TTFB', 300)).toBe('good')
  })
  it('حتى 1800 = needs-improvement', () => {
    expect(rateWebVital('TTFB', 1200)).toBe('needs-improvement')
  })
  it('فوق 1800 = poor', () => {
    expect(rateWebVital('TTFB', 2600)).toBe('poor')
  })
})

describe('حدود العتبات', () => {
  it('القيمة عند حد good بالضبط تبقى good', () => {
    expect(rateWebVital('LCP', 2500)).toBe('good')
    expect(rateWebVital('CLS', 0.1)).toBe('good')
  })
})

describe('حارس الإرسال', () => {
  it('بلا إعداد Supabase لا يرمي ولا يفعل شيئاً', () => {
    expect(() => reportWebVital('LCP', 1000)).not.toThrow()
  })
  it('القيم السالبة تُتجاهل بصمت', () => {
    expect(() => reportWebVital('CLS', -1)).not.toThrow()
  })
  it('القيم غير المحددة (NaN) تُتجاهل بصمت', () => {
    expect(() => reportWebVital('INP', Number.NaN)).not.toThrow()
  })
})
