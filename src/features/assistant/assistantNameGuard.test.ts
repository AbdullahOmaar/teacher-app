import { describe, expect, it } from 'vitest'
import {
  extractNameCandidate,
  normalizeArabicText,
} from '../../../supabase/functions/assistant-chat/core'

// عيب 2026-12-11: حارس الأسماء كان بيقرا «الفواتير المستحقة بكام؟» اسم
// طالب ويرد «مفيش طالب اسمه «الفواتير المستحقه بكام» في المركز» — بدل ما
// يجاوب بإجمالي المستحقات. القاعدة: مفردات المجال (فواتير/مستحقات/مبلغ/
// حضور/غياب…) مش أسماء ناس، فالحارس ما يشتغلش عليها.
const cand = (s: string) => extractNameCandidate(normalizeArabicText(s))

describe('extractNameCandidate — مفردات المجال مش أسماء (عيب 2026-12-11)', () => {
  it('«الفواتير المستحقة بكام؟» مش اسم طالب', () => {
    expect(cand('الفواتير المستحقة بكام؟')).toBeNull()
  })

  it('«المدفوعات المتأخرة» و«إجمالي المستحقات» مش أسماء', () => {
    expect(cand('المدفوعات المتأخرة')).toBeNull()
    expect(cand('إجمالي المستحقات')).toBeNull()
    expect(cand('رصيد الطلاب')).toBeNull()
  })

  it('«مين عليه متأخرات؟» و«حضور الشهر ده» مش أسماء', () => {
    expect(cand('مين عليه متأخرات؟')).toBeNull()
    expect(cand('حضور الشهر ده')).toBeNull()
    expect(cand('غياب المجموعة')).toBeNull()
  })

  it('الاسم الحقيقي لسه بيتقرا صح', () => {
    expect(cand('متأخرات محمد احمد')).toBe('محمد احمد')
    expect(cand('غياب محمد')).toBe('محمد')
    expect(cand('محمد احمد عليه متأخرات؟')).toBe('محمد احمد')
  })

  it('سؤال بلا اسم بيرجع null', () => {
    expect(cand('مين عليه متأخرات')).toBeNull()
    expect(cand('كام حصّلت الشهر ده')).toBeNull()
  })
})
