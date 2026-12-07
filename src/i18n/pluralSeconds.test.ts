import { describe, expect, it } from 'vitest'
import { t } from './index'

/**
 * MR-D123: رسائل عدّاد الثواني (خنق الدخول وإعادة إرسال الكود) كانت
 * بصيغة ثابتة «5 ثانية» — الصيغة الصحيحة في العربية تتغير بالفئة
 * (ثانية واحدة / ثانيتين / ثواني / ثانية). الاختبار يثبّت النص الظاهر
 * للمستخدم لكل فئة.
 */
describe('MR-D123 — صيغ الجمع العربية لرسائل الثواني', () => {
  const throttle = (n: number) => t('auth.errLoginThrottled', { seconds: n, count: n })
  const resend = (n: number) => t('auth.resendIn', { seconds: n, count: n })

  it('الخنق: 5 ثواني لا «5 ثانية»', () => {
    expect(throttle(5)).toContain('5 ثواني')
    expect(throttle(5)).not.toContain('5 ثانية')
  })

  it('الخنق: اثنتان بصيغة المثنى', () => {
    expect(throttle(2)).toContain('ثانيتين')
  })

  it('الخنق: واحدة بصيغة المفرد', () => {
    expect(throttle(1)).toContain('ثانية واحدة')
  })

  it('الخنق: 11 وأكثر بصيغة «ثانية»', () => {
    expect(throttle(11)).toContain('11 ثانية')
  })

  it('إعادة الإرسال: نفس القاعدة', () => {
    expect(resend(5)).toContain('5 ثواني')
    expect(resend(2)).toContain('ثانيتين')
    expect(resend(1)).toContain('ثانية واحدة')
  })
})
