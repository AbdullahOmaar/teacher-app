import { describe, expect, it } from 'vitest'
import { displayAssistantName } from './assistantName'

describe('displayAssistantName — تجريد بادئة «مساعد:» المكررة قبل العرض (MR-D36)', () => {
  it('اسم نظيف يمر كما هو', () => {
    expect(displayAssistantName('أستاذة منى')).toBe('أستاذة منى')
  })

  it('بادئة واحدة تُجرَّد — لا تتضاعف مع قالب العرض', () => {
    expect(displayAssistantName('مساعد: أستاذة منى')).toBe('أستاذة منى')
  })

  it('بادئتان متتاليتان تُجرَّدان معاً (قيمة البذرة المضاعفة)', () => {
    expect(displayAssistantName('مساعد: مساعد: أستاذة منى')).toBe('أستاذة منى')
  })

  it('مسافة قبل النقطتين تُقبل', () => {
    expect(displayAssistantName('مساعد : أستاذة منى')).toBe('أستاذة منى')
  })

  it('مسافات زائدة حول الاسم تُقصّ', () => {
    expect(displayAssistantName('  مساعد:  أستاذة منى  ')).toBe('أستاذة منى')
  })

  it('اسم «مساعد» وحده بلا نقطتين يُترك كما هو', () => {
    expect(displayAssistantName('مساعد')).toBe('مساعد')
  })

  it('قيمة فارغة أو بادئة وحدها = فارغة (لا سطر «مساعد:» فارغ)', () => {
    expect(displayAssistantName('')).toBe('')
    expect(displayAssistantName('مساعد:')).toBe('')
  })
})
