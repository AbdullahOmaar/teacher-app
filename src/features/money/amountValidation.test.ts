import { describe, expect, it } from 'vitest'
import { amountError, parseAmount, MAX_MONEY_AMOUNT } from './amountValidation'

// مدقق مبالغ المال المشترك (MR-D86/MR-D87/MR-D89): كل حالة غير صالحة
// من جولة زين — فاضي/سالب/صفر/غير رقمي/ضخم — ليها نوع خطأ محدد برسالة
// مصممة، ومفيش قيمة بتتحوّل بصمت زي ما كان parseFloat || 0 بيعمل.
describe('amountError', () => {
  it('يرفض الفاضي كمطلوب', () => {
    expect(amountError('')).toBe('required')
    expect(amountError('   ')).toBe('required')
  })

  it('يرفض غير الرقمي كغير صالح — بما فيه «12ab» اللي parseFloat كان بيقصّها', () => {
    expect(amountError('abc')).toBe('invalid')
    expect(amountError('12ab')).toBe('invalid')
  })

  it('يرفض الصفر والسالب كـ«لازم أكبر من صفر» في الوضع العادي', () => {
    expect(amountError('0')).toBe('notPositive')
    expect(amountError('-5')).toBe('notPositive')
    expect(amountError('-0.01')).toBe('notPositive')
  })

  it('وضع allowZero يقبل الصفر ويرفض السالب كسالب', () => {
    expect(amountError('0', { allowZero: true })).toBeNull()
    expect(amountError('-5', { allowZero: true })).toBe('negative')
  })

  it('يرفض ما فوق سقف numeric(12,2) كأكبر من الحد', () => {
    expect(amountError('99999999999999')).toBe('tooLarge')
    expect(amountError(String(MAX_MONEY_AMOUNT))).toBeNull()
  })

  it('يقبل الصالح — بما فيه الأرقام العربية المطبّعة', () => {
    expect(amountError('250')).toBeNull()
    expect(amountError('250.75')).toBeNull()
    expect(amountError('٢٥٠')).toBeNull()
  })
})

describe('parseAmount', () => {
  it('يرجع القيمة للصالح وnull لغير الرقمي', () => {
    expect(parseAmount('250.5')).toBe(250.5)
    expect(parseAmount('abc')).toBeNull()
    expect(parseAmount('')).toBeNull()
  })
})
