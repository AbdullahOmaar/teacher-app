/**
 * إصلاح بحث المساعد (١١ ديسمبر): الدقيق الأول والتقريبي احتياطي.
 * المشكلة: البحث عن «محمد» كان يرجّع «أحمد» في نفس القائمة لأن
 * entityNameMatches كانت boolean بلا ترتيب ولا درجة.
 */
import { describe, expect, it } from 'vitest'
import { entityNameMatchTier } from '../../../supabase/functions/assistant-chat/core'

const NAMES = [
  'محمد ريم حسن',
  'محمد كريم محمود',
  'أحمد سامي',
  'أحمد محمد علي',
  'محمود عبد الله',
]

const classify = (q: string) =>
  NAMES.map((n) => ({ n, tier: entityNameMatchTier(q, n) }))

describe('entityNameMatchTier — دقيق أولاً', () => {
  it('«محمد» تطابق بالحرف الأسماء اللي فيها «محمد» كلمة، و«أحمد سامي» برّه', () => {
    const exact = classify('محمد').filter((x) => x.tier === 'exact').map((x) => x.n)
    // «أحمد محمد علي» فيه «محمد» كلمة كاملة → دقيق. «أحمد سامي» مفيهوش → لا.
    expect(exact).toEqual(['محمد ريم حسن', 'محمد كريم محمود', 'أحمد محمد علي'])
    expect(exact).not.toContain('أحمد سامي')
  })

  it('«أحمد» لا تُصنَّف دقيقة لأي اسم فيه «محمد» — ولا العكس', () => {
    const tiers = Object.fromEntries(classify('أحمد').map((x) => [x.n, x.tier]))
    expect(tiers['محمد ريم حسن']).not.toBe('exact')
    expect(tiers['أحمد سامي']).toBe('exact')
    expect(tiers['أحمد محمد علي']).toBe('exact')
  })

  it('فرق حرف واحد لا يصنع مطابقة دقيقة', () => {
    expect(entityNameMatchTier('محمدد', 'محمد ريم')).not.toBe('exact')
    expect(entityNameMatchTier('احمد', 'أحمد سامي')).toBe('exact') // تطبيع الهمزة
    expect(entityNameMatchTier('حمد', 'أحمد سامي')).not.toBe('exact')
  })

  // قرار المالك ١١ ديسمبر: التشابه الضبابي على رمز أقل من ٥ حروف هو نفسه
  // العيب اللي «محمد» كانت بترجّع بيه «أحمد» و«محمود» و«حمدي». فالرمز
  // القصير لازم يطابق بالحرف، والتقريبي يفضل للرموز الطويلة بس.
  it('«محمد» لا تعطي «أحمد سامي» حتى كـnear (رمز قصير)', () => {
    expect(entityNameMatchTier('محمد', 'أحمد سامي')).toBe('none')
  })

  it('التقريبي احتياطي للرموز الطويلة: خطأ حرف واحد في اسم طويل يبقى near', () => {
    expect(entityNameMatchTier('محمود', 'محمود')).toBe('exact')
    expect(entityNameMatchTier('عبدالرحمن', 'عبدالرحمان')).toBe('near')
  })

  it('اسم لا يشبه الاستعلام يرجع none', () => {
    expect(entityNameMatchTier('محمد', 'سارة مريم النجار')).toBe('none')
  })

  it('مطابقة الاسم الكامل داخل اسم أطول دقيقة', () => {
    expect(entityNameMatchTier('محمد ريم', 'محمد ريم حسن')).toBe('exact')
  })
})

describe('عنوان الإجابة — «نتائج قريبة»', () => {
  it('near لازم يظهر في العنوان صراحةً', async () => {
    const { buildReadAnswerText } = await import(
      '../../../supabase/functions/assistant-chat/core'
    )
    const data = {
      query: 'محمدد',
      students: [{ id: 's1', name: 'يوسف أحمد عزيز' }],
      groups: [],
      sessions: [],
      match_quality: 'near',
      note: 'نتائج قريبة',
    }
    const out = buildReadAnswerText('entity_search', data) ?? ''
    expect(out).toContain('نتائج قريبة')
    expect(out).toContain('مفيش اسم مطابق بالحرف')
  })
})
