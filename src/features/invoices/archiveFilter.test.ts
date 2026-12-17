import { describe, expect, it } from 'vitest'
import { filterInvoiceList } from './apiHelpers'
import type { InvoiceListItem } from './apiQueries'

// أرشفة الفواتير (0167 — طلب المالك 2026-12-18): المؤرشف يختفي من كل
// الفلاتر ويظهر في «المؤرشفة» وحده. لا حذف ولا تغيير مبالغ.
function inv(over: Partial<InvoiceListItem> = {}): InvoiceListItem {
  return {
    invoice_id: over.invoice_id ?? 'i1',
    teacher_id: 't1',
    student_id: 's1',
    group_id: 'g1',
    period_month: '2026-12-01',
    total: 450,
    paid: 0,
    balance: 450,
    is_paid: false,
    status: 'issued',
    voided_at: null,
    void_reason: null,
    archived_at: null,
    created_at: '2026-12-01T10:00:00Z',
    student_name: 'طالب تجريبي',
    student_code: 'ST-1',
    group_name: 'مجموعة أ',
    ...over,
  }
}

const opts = (status: Parameters<typeof filterInvoiceList>[1]['status']) => ({
  month: 'all',
  status,
  query: '',
})

describe('filterInvoiceList — الأرشفة (0167)', () => {
  const live = inv({ invoice_id: 'live' })
  const archived = inv({ invoice_id: 'archived', archived_at: '2026-12-18T00:10:00Z' })

  it('«الكل» لا يعرض المؤرشف', () => {
    const out = filterInvoiceList([live, archived], opts('all'))
    expect(out.map((i) => i.invoice_id)).toEqual(['live'])
  })

  it('«مستحقة» لا تعرض المؤرشف حتى لو رصيده موجب', () => {
    const out = filterInvoiceList([live, archived], opts('due'))
    expect(out.map((i) => i.invoice_id)).toEqual(['live'])
  })

  it('«المؤرشفة» تعرض المؤرشف وحده', () => {
    const out = filterInvoiceList([live, archived], opts('archived'))
    expect(out.map((i) => i.invoice_id)).toEqual(['archived'])
  })

  it('البحث يعمل داخل المؤرشفة', () => {
    const other = inv({ invoice_id: 'other', student_name: 'اسم تاني', archived_at: '2026-12-18T00:11:00Z' })
    const out = filterInvoiceList([archived, other], {
      month: 'all',
      status: 'archived',
      query: 'اسم تاني',
    })
    expect(out.map((i) => i.invoice_id)).toEqual(['other'])
  })

  it('صف بلا العمود (قاعدة من غير 0167) يُعامل كغير مؤرشف', () => {
    const legacy = inv({ invoice_id: 'legacy' })
    delete (legacy as { archived_at?: string | null }).archived_at
    const out = filterInvoiceList([legacy], opts('all'))
    expect(out.map((i) => i.invoice_id)).toEqual(['legacy'])
  })
})
