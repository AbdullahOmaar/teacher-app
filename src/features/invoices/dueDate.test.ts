import { describe, expect, it } from 'vitest'
import { dueDateLabel, invoiceDueDate } from './apiHelpers'
import { isMissingDueDateColumn, selectInvoices } from './apiQueries'

// 0142 — تاريخ الاستحقاق: العمود due_date لو موجود، وإلا آخر يوم في شهر الفاتورة.
describe('invoiceDueDate', () => {
  it('بيستخدم due_date لو القيمة موجودة', () => {
    expect(invoiceDueDate({ period_month: '2026-12-01', due_date: '2027-01-15' })).toBe('2027-01-15')
  })

  it('بيسقط لآخر يوم في الشهر لو due_date فاضي أو العمود لسه مش موجود', () => {
    expect(invoiceDueDate({ period_month: '2026-12-01', due_date: null })).toBe('2026-12-31')
    expect(invoiceDueDate({ period_month: '2026-12-01' })).toBe('2026-12-31')
  })

  it('بيمشي على period_month بالشكلين YYYY-MM وYYYY-MM-DD', () => {
    expect(invoiceDueDate({ period_month: '2026-12' })).toBe('2026-12-31')
    expect(invoiceDueDate({ period_month: '2026-12-01' })).toBe('2026-12-31')
  })

  it('فبراير: ٢٩ في السنة الكبيسة و٢٨ في العادية', () => {
    expect(invoiceDueDate({ period_month: '2024-02-01' })).toBe('2024-02-29')
    expect(invoiceDueDate({ period_month: '2025-02-01' })).toBe('2025-02-28')
  })

  it('شهور ٣٠ و٣١ يوم', () => {
    expect(invoiceDueDate({ period_month: '2026-01-01' })).toBe('2026-01-31')
    expect(invoiceDueDate({ period_month: '2026-04-01' })).toBe('2026-04-30')
  })
})

describe('dueDateLabel', () => {
  it('بيعرض اليوم والشهر بالعربي المصري', () => {
    expect(dueDateLabel('2026-12-31')).toBe('٣١ ديسمبر')
    expect(dueDateLabel('2024-02-29')).toBe('٢٩ فبراير')
  })
})

describe('selectInvoices — القراءة المتسامحة لعمود due_date (0142)', () => {
  it('بيجرّب due_date الأول، وبيرجع للأعمدة القديمة لو PGRST204', async () => {
    const calls: string[] = []
    const build = (cols: string) => {
      calls.push(cols)
      return Promise.resolve(
        cols.includes('due_date')
          ? { data: null, error: { code: 'PGRST204', message: "Could not find the 'due_date' column" } }
          : { data: [{ id: 'inv-1' }], error: null },
      )
    }
    const r = await selectInvoices<{ id: string }[]>(build)
    // 0167: السلسلة بقت ثلاث درجات — due_date + archived_at ← due_date فقط
    // ← الأعمدة القديمة. البيئة اللي فيها due_date بلا archived_at (قبل
    // مهاجرة الأرشفة) كانت هتقع من غير الدرجة الوسطى.
    expect(calls).toHaveLength(3)
    expect(calls[0]).toContain('due_date')
    expect(calls[0]).toContain('archived_at')
    expect(calls[1]).toContain('due_date')
    expect(calls[1]).not.toContain('archived_at')
    expect(calls[2]).not.toContain('due_date')
    expect(calls[2]).not.toContain('archived_at')
    expect(r.data).toEqual([{ id: 'inv-1' }])
  })

  it('مش بيرجع لورا لو الخطأ مش بسبب العمود', async () => {
    const calls: string[] = []
    const build = (cols: string) => {
      calls.push(cols)
      return Promise.resolve({ data: null, error: { code: '42501', message: 'permission denied' } })
    }
    const r = await selectInvoices<{ id: string }[]>(build)
    expect(calls).toHaveLength(1)
    expect(r.error?.code).toBe('42501')
  })

  it('isMissingDueDateColumn بيميّز الحالتين', () => {
    expect(isMissingDueDateColumn({ code: 'PGRST204', message: 'x' })).toBe(true)
    expect(isMissingDueDateColumn({ code: '42703', message: "column invoices.due_date does not exist" })).toBe(true)
    expect(isMissingDueDateColumn({ code: '42501', message: 'permission denied' })).toBe(false)
    expect(isMissingDueDateColumn(null)).toBe(false)
  })
})
