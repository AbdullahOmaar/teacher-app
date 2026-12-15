import { afterEach, describe, expect, it } from 'vitest'
import { clearPendingOp, consumePendingOp, markPendingOp } from './pendingOp'

// QA-3: علامة «عملية شغالة» هي اللي تخلي الشاشة تعرف بعد إعادة التحميل
// إن العملية ما تمتش. الاختبارات دي بتحرس الحالات الأربعة المهمة:
// نفس النوع، نوع مختلف، علامة قديمة، وعلامة ممسوحة.
const KEY = 'mister.pendingOp'

afterEach(() => {
  sessionStorage.clear()
})

describe('pendingOp — علامة العملية غير المكتملة', () => {
  it('العملية اللي بدأت وما خلصتش تُقرأ بعد إعادة التحميل', () => {
    markPendingOp('payment')
    expect(consumePendingOp('payment')).toBe(true)
  })

  it('التنبيه لنوع مختلف ما بيظهرش (علامة الدفعة ما تطلعش في إصدار الفواتير)', () => {
    markPendingOp('payment')
    expect(consumePendingOp('issueInvoices')).toBe(false)
  })

  it('العلامة تُستهلك مرة واحدة بس', () => {
    markPendingOp('issueInvoices')
    expect(consumePendingOp('issueInvoices')).toBe(true)
    expect(consumePendingOp('issueInvoices')).toBe(false)
  })

  it('الطلب اللي نجح بيمسح العلامة فمافيش تنبيه كاذب', () => {
    markPendingOp('payment')
    clearPendingOp()
    expect(consumePendingOp('payment')).toBe(false)
  })

  it('علامة أقدم من ساعة تُهمَل وتُمسح', () => {
    sessionStorage.setItem(
      KEY,
      JSON.stringify({ kind: 'payment', at: Date.now() - 61 * 60 * 1000 }),
    )
    expect(consumePendingOp('payment')).toBe(false)
    expect(sessionStorage.getItem(KEY)).toBe(null)
  })

  it('علامة تالفة (JSON غلط) ما بتكسرش الشاشة', () => {
    sessionStorage.setItem(KEY, '{not json')
    expect(consumePendingOp('payment')).toBe(false)
  })
})
