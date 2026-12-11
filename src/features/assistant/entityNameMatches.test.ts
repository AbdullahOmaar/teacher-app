import { describe, expect, it } from 'vitest'
import { entityNameMatches } from '../../../supabase/functions/assistant-chat/core'

// عيب المالك 2026-12-11: البحث عن «محمد» كان بيرجّع أسماء غلط —
// «أحمد» و«محمود» و«حمدي» — لأن التشابه الضبابي على رمز من ٤ حروف
// بيعتبر فرق حرف واحد مطابقة. القاعدة بعد الإصلاح: الرمز القصير
// (أقل من ٥ حروف) لازم يطابق بالحرف، والضبابي للأسماء الطويلة بس.
describe('entityNameMatches — بحث الأسماء العربي (عيب 2026-12-11)', () => {
  it('«محمد» يرجّع اللي اسمهم محمد بس', () => {
    expect(entityNameMatches('محمد', 'محمد أحمد')).toBe(true)
    expect(entityNameMatches('محمد', 'أحمد محمد')).toBe(true)
    expect(entityNameMatches('محمد', 'محمد')).toBe(true)
    expect(entityNameMatches('محمد', 'محمّد علي')).toBe(true)
  })

  it('«محمد» ما يرجّعش أحمد ولا محمود ولا حمدي ولا محمود سيد', () => {
    expect(entityNameMatches('محمد', 'أحمد')).toBe(false)
    expect(entityNameMatches('محمد', 'محمود')).toBe(false)
    expect(entityNameMatches('محمد', 'محمود سيد')).toBe(false)
    expect(entityNameMatches('محمد', 'حمدي')).toBe(false)
    expect(entityNameMatches('محمد', 'حمادة')).toBe(false)
  })

  it('«أحمد» ما يرجّعش محمد (الاتجاه التاني)', () => {
    expect(entityNameMatches('أحمد', 'محمد أحمد')).toBe(true)
    expect(entityNameMatches('أحمد', 'محمد')).toBe(false)
  })

  it('الاسم الطويل لسه بيتسامح مع خطأ حرف واحد', () => {
    // ٥ حروف أو أكثر: التشابه الضبابي شغال زي ما كان
    expect(entityNameMatches('مصطفي', 'مصطفى علي')).toBe(true)
    expect(entityNameMatches('عبدالرحمن', 'عبد الرحمن')).toBe(true)
  })

  it('الاحتواء المباشر لسه شغال', () => {
    expect(entityNameMatches('سيد', 'محمود سيد')).toBe(true)
    expect(entityNameMatches('مجموعة السبت', 'مجموعة السبت')).toBe(true)
  })
})
