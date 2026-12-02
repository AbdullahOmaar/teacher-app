import { beforeEach, describe, expect, it, vi } from 'vitest'
import {
  buildCentreCsv,
  centreExportCounts,
  CentreImportUnavailableError,
  fetchCentreExport,
  importStudentsBulkAdmin,
  parseCentreExport,
  type CentreExportData,
} from './centreExcel'
import type { BulkImportRow } from '../students/api'

/**
 * اختبارات تصدير/استيراد مركز الأدمن (0117): تحليل اللقطة دفاعياً،
 * إعادة استعمال تشكيل CSV المدرس حرفياً، وتقطيع منفّذ الاستيراد
 * الإداري ومحاسبته — db() موهوم بالكامل، بلا اتصال حي.
 */

type RpcArgs = { p_teacher_id: string; p_rows?: Record<string, unknown>[] }
type RpcResult = { data: unknown; error: unknown }

const h = vi.hoisted(() => ({
  rpcCalls: [] as Array<{ name: string; args: RpcArgs }>,
  rpcImpl: null as null | ((name: string, args: RpcArgs) => Promise<RpcResult>),
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    rpc: (name: string, args: RpcArgs) => {
      h.rpcCalls.push({ name, args })
      if (!h.rpcImpl) return Promise.resolve({ data: null, error: null })
      return h.rpcImpl(name, args)
    },
  }),
}))

beforeEach(() => {
  h.rpcCalls.length = 0
  h.rpcImpl = null
})

function payload(over: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    students: [
      {
        id: 's-1',
        teacher_id: 't-1',
        public_code: 'STU1',
        name: 'طالب أول',
        grade: 'الأول',
        school: null,
        paused: false,
        phone: '01001234567',
        guardian_name: 'ولي الأول',
        guardian_phone: '01007654321',
        level_note: null,
        created_at: '2026-01-01T00:00:00Z',
        updated_at: '2026-01-01T00:00:00Z',
      },
    ],
    groups: [{ id: 'g-1', name: 'مجموعة أ' }],
    enrollments: [{ student_id: 's-1', group_id: 'g-1' }],
    invoices: [
      {
        id: 'inv-1',
        period_month: '2026-11-01',
        students: { name: 'طالب أول', public_code: 'STU1' },
        groups: { name: 'مجموعة أ' },
      },
    ],
    invoice_balances: [
      { invoice_id: 'inv-1', total: 500, paid: 200, balance: 300 },
    ],
    payments: [
      {
        paid_on: '2026-11-05',
        receipt_no: 'R-1',
        amount: 200,
        method: 'cash',
        invoices: { period_month: '2026-11-01', students: { name: 'طالب أول' } },
      },
    ],
    attendance: [
      {
        status: 'present',
        sessions: { session_date: '2026-11-03', groups: { name: 'مجموعة أ' } },
        students: { name: 'طالب أول' },
      },
    ],
    scores: [
      {
        score: 15,
        assessments: {
          title: 'اختبار 1',
          assess_date: '2026-11-10',
          max_score: 20,
          groups: { name: 'مجموعة أ' },
        },
        students: { name: 'طالب أول' },
      },
    ],
    expenses: [
      { expense_date: '2026-11-02', category: 'rent', amount: 1000, note: 'إيجار' },
    ],
    ...over,
  }
}

function bulkRow(rowNumber: number): BulkImportRow {
  return {
    rowNumber,
    student: {
      name: `طالب ${rowNumber}`,
      grade: null,
      school: null,
      phone: null,
      guardian_name: 'ولي أمر',
      guardian_phone: null,
      level_note: null,
      paused: false,
    },
    enrollments: [],
    publicCode: null,
  }
}

function okResults(rows: Record<string, unknown>[]): RpcResult {
  return {
    data: {
      results: rows.map((r) => ({
        row_number: r.row_number,
        ok: true,
        student_id: 'new-id',
        public_code: 'CODE',
        error: null,
      })),
    },
    error: null,
  }
}

describe('parseCentreExport', () => {
  it('يحلّل الحمولة الكاملة ويربط invoice_balances بمفتاحها', () => {
    const data = parseCentreExport(payload())
    expect(data).not.toBeNull()
    expect(data?.students).toHaveLength(1)
    expect(data?.groups).toEqual([{ id: 'g-1', name: 'مجموعة أ' }])
    expect(data?.invoiceBalances).toHaveLength(1)
    expect(centreExportCounts(data as CentreExportData)).toEqual({
      students: 1,
      invoices: 1,
      payments: 1,
      attendance: 1,
      scores: 1,
      expenses: 1,
    })
  })

  it('حمولة غير كائنية ترجع null', () => {
    expect(parseCentreExport(null)).toBeNull()
    expect(parseCentreExport('x')).toBeNull()
    expect(parseCentreExport([1, 2])).toBeNull()
  })

  it('مفاتيح ناقصة أو مشوّهة تُقرأ كمصفوفات فارغة وصفوف المجموعات الفاسدة تُرشّح', () => {
    const data = parseCentreExport({
      students: 'not-an-array',
      groups: [{ id: 'g-1', name: 'أ' }, { id: 5, name: 'ب' }, 'junk'],
      enrollments: [{ student_id: 's-1' }, { student_id: 's-1', group_id: 'g-1' }],
    })
    expect(data?.students).toEqual([])
    expect(data?.invoices).toEqual([])
    expect(data?.groups).toEqual([{ id: 'g-1', name: 'أ' }])
    expect(data?.enrollments).toEqual([{ student_id: 's-1', group_id: 'g-1' }])
  })
})

describe('fetchCentreExport', () => {
  it('يرجع اللقطة المحلّلة وينادي دالة الأدمن بمعرّف المدرس', async () => {
    h.rpcImpl = () => Promise.resolve({ data: payload(), error: null })
    const data = await fetchCentreExport('t-1')
    expect(data?.students).toHaveLength(1)
    expect(h.rpcCalls).toEqual([
      { name: 'platform_centre_export', args: { p_teacher_id: 't-1' } },
    ])
  })

  it('الدالة غائبة (قبل 0117) ترجع null — حالة «قريباً» لا خطأ', async () => {
    h.rpcImpl = () =>
      Promise.resolve({
        data: null,
        error: { code: 'PGRST202', message: 'Could not find the function' },
      })
    await expect(fetchCentreExport('t-1')).resolves.toBeNull()
  })

  it('أي خطأ آخر يصعد كما هو', async () => {
    const boom = { code: '42501', message: 'forbidden' }
    h.rpcImpl = () => Promise.resolve({ data: null, error: boom })
    await expect(fetchCentreExport('t-1')).rejects.toBe(boom)
  })
})

describe('buildCentreCsv — نفس تشكيل مسار المدرس', () => {
  it('طلاب: BOM وصف يحمل اسم المجموعة من التسجيلات', () => {
    const data = parseCentreExport(payload()) as CentreExportData
    const file = buildCentreCsv(data, 'students')
    expect(file.rowCount).toBe(1)
    expect(file.filename).toMatch(/^students-\d{4}-\d{2}-\d{2}\.csv$/)
    expect(file.content.startsWith('\uFEFF')).toBe(true)
    expect(file.content).toContain('طالب أول')
    expect(file.content).toContain('مجموعة أ')
    expect(file.content).toContain('STU1')
  })

  it('فواتير: الشهر مختصر والأرصدة من invoice_balances', () => {
    const data = parseCentreExport(payload()) as CentreExportData
    const file = buildCentreCsv(data, 'invoices')
    expect(file.rowCount).toBe(1)
    expect(file.content).toContain('2026-11')
    expect(file.content).toContain('500')
    expect(file.content).toContain('300')
  })

  it('درجات: النسبة محسوبة من الدرجة والنهائية', () => {
    const data = parseCentreExport(payload()) as CentreExportData
    const file = buildCentreCsv(data, 'scores')
    expect(file.rowCount).toBe(1)
    expect(file.content).toContain('75')
  })

  it('لقطة فارغة: صفر صفوف لكل الأنواع بلا انهيار', () => {
    const data = parseCentreExport({}) as CentreExportData
    for (const kind of ['students', 'invoices', 'payments', 'attendance', 'scores', 'expenses'] as const) {
      expect(buildCentreCsv(data, kind).rowCount).toBe(0)
    }
  })
})

describe('importStudentsBulkAdmin', () => {
  it('يقطّع 51 صفاً على نداءين لنقطة دخول الأدمن (50 + 1)', async () => {
    h.rpcImpl = (_name, args) => Promise.resolve(okResults(args.p_rows ?? []))
    const rows = Array.from({ length: 51 }, (_, i) => bulkRow(i + 2))
    const out = await importStudentsBulkAdmin('t-1', rows)
    expect(out).toHaveLength(51)
    expect(out.every((r) => r.ok)).toBe(true)
    expect(h.rpcCalls.map((c) => c.name)).toEqual([
      'platform_import_students_bulk',
      'platform_import_students_bulk',
    ])
    expect(h.rpcCalls[0]?.args.p_rows).toHaveLength(50)
    expect(h.rpcCalls[1]?.args.p_rows).toHaveLength(1)
    expect(h.rpcCalls[0]?.args.p_teacher_id).toBe('t-1')
  })

  it('الدالة غائبة قبل 0117: CentreImportUnavailableError بلا أي مسار رجوع', async () => {
    h.rpcImpl = () =>
      Promise.resolve({
        data: null,
        error: { code: 'PGRST202', message: 'Could not find the function' },
      })
    await expect(importStudentsBulkAdmin('t-1', [bulkRow(2)])).rejects.toBeInstanceOf(
      CentreImportUnavailableError,
    )
    // نداء واحد فقط — لا رجوع لإدراجات مباشرة أبداً بحساب أدمن
    expect(h.rpcCalls).toHaveLength(1)
  })

  it('خطأ مقطع عام: صفوف المقطع فاشلة بالرسالة والدالة كلية', async () => {
    h.rpcImpl = () =>
      Promise.resolve({ data: null, error: { code: 'XX000', message: 'boom' } })
    const out = await importStudentsBulkAdmin('t-1', [bulkRow(2), bulkRow(3)])
    expect(out).toHaveLength(2)
    expect(out.every((r) => !r.ok && r.error === 'boom')).toBe(true)
  })

  it('صفر صفوف: لا نداءات ونتيجة فارغة', async () => {
    await expect(importStudentsBulkAdmin('t-1', [])).resolves.toEqual([])
    expect(h.rpcCalls).toHaveLength(0)
  })
})
