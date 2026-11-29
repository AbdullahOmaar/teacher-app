import { describe, expect, it, vi } from 'vitest'
import {
  fetchActiveStudentsCount,
  fetchInvoiceBalances,
  fetchMonthlyAttendance,
  getHomePayload,
  monthEndStr,
  monthStartStr,
  todayStr,
  type HomePayload,
} from './api'

// PR-04: كاش حمولة الرئيسية المشترك + الجالِبات العاملة على شرائحها.
// القاعدة الحرجة: نسخة عضو مخزّنة لا تخدم طلب مالك (شرائحها المالية
// غائبة)، ونسخة مالك تخدم العضو (شرائحه موجودة فيها).
const h = vi.hoisted(() => ({
  result: { data: null as unknown, error: null as unknown },
  calls: 0,
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    rpc: () => {
      h.calls += 1
      return Promise.resolve(h.result)
    },
  }),
}))

function fixture(overrides: Partial<HomePayload> = {}): HomePayload {
  return {
    active_students_count: 7,
    month_attendance: { marked: 10, attended: 8 },
    any_attendance_count: 42,
    whatsapp_config_count: 1,
    month_payments: { collected_month: 900, collected_today: 150 },
    deltas: {
      att_prev: { marked: 5, attended: 5 },
      joins_cur: 2,
      joins_prev: 1,
      collected_prev: 300,
    },
    invoice_balances: [],
    group_active_counts: {},
    sessions_2d_marks: [],
    atrisk: {
      students: [],
      groups: [],
      sessions: [],
      overdue_balances: [],
      enrollments: [],
      marks: [],
      invoice_created: [],
      followups: [],
      guardian_contacts: [],
    },
    ...overrides,
  }
}

describe('getHomePayload — كاش مشترك بمهلة وقاعدة مالك', () => {
  it('يدمج النداءات المتزامنة في نداء RPC واحد', async () => {
    h.result = { data: fixture(), error: null }
    h.calls = 0
    const [a, b] = await Promise.all([
      getHomePayload('teacher-dedupe', false),
      getHomePayload('teacher-dedupe', false),
    ])
    expect(h.calls).toBe(1)
    expect(a).toBe(b)
  })

  it('لا يخدم طلب مالك من نسخة عضو مخزّنة، ويخدم العضو من نسخة المالك', async () => {
    h.result = { data: fixture(), error: null }
    h.calls = 0
    await getHomePayload('teacher-roles', false)
    await getHomePayload('teacher-roles', false)
    expect(h.calls).toBe(1)
    // طلب المالك يجلب نسخته (فيها الشرائح المالية)
    await getHomePayload('teacher-roles', true)
    expect(h.calls).toBe(2)
    // وبعدها نسخة المالك تخدم العضو والمالك معاً
    await getHomePayload('teacher-roles', false)
    await getHomePayload('teacher-roles', true)
    expect(h.calls).toBe(2)
  })

  it('يرمي خطأ الـ RPC ولا يخزّن الفشل', async () => {
    h.result = { data: null, error: new Error('boom') }
    await expect(getHomePayload('teacher-err', false)).rejects.toThrow('boom')
    h.result = { data: fixture(), error: null }
    await expect(getHomePayload('teacher-err', false)).resolves.toBeTruthy()
  })
})

describe('جالِبات الرئيسية على الحمولة', () => {
  it('fetchActiveStudentsCount يقرأ العدّاد من الحمولة', async () => {
    h.result = { data: fixture({ active_students_count: 33 }), error: null }
    await expect(fetchActiveStudentsCount('teacher-count')).resolves.toBe(33)
  })

  it('fetchMonthlyAttendance للشهر الحالي يشتق النسبة من عدّادات الحمولة', async () => {
    h.result = { data: fixture(), error: null }
    const today = todayStr()
    await expect(
      fetchMonthlyAttendance('teacher-att', monthStartStr(today), monthEndStr(today)),
    ).resolves.toEqual({ marked: 10, attended: 8, rate: 80 })
  })

  it('fetchInvoiceBalances يحوّل صفوف الحمولة بنفس قواعد الـ view', async () => {
    h.result = {
      data: fixture({
        invoice_balances: [
          {
            invoice_id: 'inv-1',
            teacher_id: 'teacher-bal',
            student_id: 'st-1',
            group_id: 'g-1',
            period_month: '2026-11-01',
            total: '300.00',
            paid: 100,
            balance: 200,
            is_paid: false,
            status: 'issued',
            voided_at: null,
            void_reason: null,
          },
        ] as unknown as HomePayload['invoice_balances'],
      }),
      error: null,
    }
    await expect(fetchInvoiceBalances('teacher-bal')).resolves.toEqual([
      {
        invoice_id: 'inv-1',
        teacher_id: 'teacher-bal',
        student_id: 'st-1',
        group_id: 'g-1',
        period_month: '2026-11-01',
        total: 300,
        paid: 100,
        balance: 200,
        is_paid: false,
        status: 'issued',
        voided_at: null,
        void_reason: null,
      },
    ])
  })
})
