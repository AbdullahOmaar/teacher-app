import { describe, expect, it, vi } from 'vitest'
import {
  createStudentWithEnrollments,
  fetchStudentsCount,
  findFullGroupForRestore,
  isGroupFull,
  updateStudent,
  validateStudentPhones,
} from './api'
import { t } from '../../i18n'
import type { StudentInput } from '../../types/database'

const h = vi.hoisted(() => ({
  rpcResult: { data: null as unknown, error: null as unknown },
  rpcCalls: [] as { name: string; args: unknown }[],
  eqCalls: [] as [string, unknown][],
  singleResult: { data: null as unknown, error: null as unknown },
  countResult: 0 as number | null,
  insertRows: [] as unknown[],
  upsertRows: [] as unknown[],
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    rpc: (name: string, args: unknown) => {
      h.rpcCalls.push({ name, args })
      if (name === 'check_usage_limit') return Promise.resolve({ data: null, error: null })
      return Promise.resolve(h.rpcResult)
    },
    from: (_table: string) => {
      const chain: Record<string, unknown> = {}
      chain.select = () => chain
      chain.eq = (col: string, val: unknown) => {
        h.eqCalls.push([col, val])
        return chain
      }
      chain.insert = (row: unknown) => {
        h.insertRows.push(row)
        return chain
      }
      chain.update = (_row: unknown) => chain
      chain.upsert = (row: unknown) => {
        h.upsertRows.push(row)
        return chain
      }
      chain.maybeSingle = () => Promise.resolve({ data: null, error: null })
      chain.then = (resolve: (v: unknown) => void) =>
        resolve({ data: null, count: h.countResult, error: null })
      chain.single = () => Promise.resolve(h.singleResult)
      return chain
    },
  }),
}))

function resetMocks() {
  h.rpcResult = { data: null, error: null }
  h.rpcCalls = []
  h.eqCalls = []
  h.singleResult = { data: null, error: null }
  h.countResult = 0
  h.insertRows = []
  h.upsertRows = []
}

const studentJson = {
  id: 's1',
  teacher_id: 't1',
  public_code: 'ABCD1234',
  name: 'طالب اختبار',
  grade: null,
  school: null,
  paused: false,
  phone: null,
  guardian_name: null,
  guardian_phone: null,
  level_note: null,
  created_at: '2026-11-28T10:00:00Z',
  updated_at: '2026-11-28T10:00:00Z',
}

const input: StudentInput = {
  name: 'طالب اختبار',
  grade: null,
  school: null,
  phone: null,
  guardian_name: 'ولي أمر',
  guardian_phone: '01001234567',
  level_note: null,
  paused: false,
}

describe('updateStudent — حماية تفاؤلية ضد الكتابة المتزامنة (MR-D15)', () => {
  it('يمرّر updated_at المتوقع في شرط التحديث ويعيد الصف', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    const row = await updateStudent('t1', 's1', input, '2026-11-28T10:00:00Z')
    expect(row.id).toBe('s1')
    expect(h.eqCalls).toContainEqual(['teacher_id', 't1'])
    expect(h.eqCalls).toContainEqual(['id', 's1'])
    expect(h.eqCalls).toContainEqual(['updated_at', '2026-11-28T10:00:00Z'])
  })

  it('صف متغيّر في تبويب آخر (0 صفوف — PGRST116) يُرفض برسالة التعارض', async () => {
    resetMocks()
    h.singleResult = {
      data: null,
      error: { code: 'PGRST116', message: 'The result contains 0 rows' },
    }
    await expect(updateStudent('t1', 's1', input, '2026-11-28T10:00:00Z')).rejects.toThrow(
      t('students.formConflictError'),
    )
  })

  it('خطأ قاعدة آخر يمرّ عبر الترجمة الودودة لا رسالة التعارض', async () => {
    resetMocks()
    h.singleResult = {
      data: null,
      error: { code: '23503', message: 'violates foreign key constraint' },
    }
    await expect(updateStudent('t1', 's1', input, '2026-11-28T10:00:00Z')).rejects.toThrow(
      t('common.saveBlockedByMissingLink'),
    )
  })
})

describe('createStudentWithEnrollments — ذرية 0082 (MR-D16)', () => {
  const enrolments = [{ group_id: 'g1', price_override: null, prepaid_sessions: null }]

  it('نداء RPC واحد بالمعاملات الكاملة ويعيد صف الطالب', async () => {
    resetMocks()
    h.rpcResult = { data: studentJson, error: null }
    const row = await createStudentWithEnrollments('t1', input, enrolments)
    expect(row.id).toBe('s1')
    const call = h.rpcCalls.find((c) => c.name === 'create_student_with_enrollments')
    expect(call).toBeDefined()
    const args = call?.args as Record<string, unknown>
    expect(args.p_teacher_id).toBe('t1')
    expect(args.p_enrollments).toEqual(enrolments)
    expect(args.p_public_code).toBeNull()
  })

  it('مجموعة ممتلئة (group_full:30) تُترجم لرسالة السعة بالسعة', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: 'P0001', message: 'group_full:30' } }
    await expect(createStudentWithEnrollments('t1', input, enrolments)).rejects.toThrow(
      t('students.enrollGroupFull', { capacity: 30 }),
    )
  })

  it('مجموعة مؤرشفة تُترجم لرسالة الأرشفة باسم المجموعة', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: 'P0001', message: 'group_archived:مجموعة أ' } }
    await expect(createStudentWithEnrollments('t1', input, enrolments)).rejects.toThrow(
      t('students.enrollGroupArchived', { name: 'مجموعة أ' }),
    )
  })

  it('هاتف غير صالح من الخادم يُترجم لرسالة الهاتف', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: 'P0001', message: 'invalid phone' } }
    await expect(createStudentWithEnrollments('t1', input, enrolments)).rejects.toThrow(
      t('students.formPhoneError'),
    )
  })

  it('حمولة RPC مشوّهة تُرفض برسالة التسجيل العامة', async () => {
    resetMocks()
    h.rpcResult = { data: { name: 'بلا هوية' }, error: null }
    await expect(createStudentWithEnrollments('t1', input, enrolments)).rejects.toThrow(
      t('students.enrollError'),
    )
  })

  it('الدالة غائبة قبل تطبيق 0082 (PGRST202) — مسار قديم خطوتين بلا كسر', async () => {
    resetMocks()
    h.rpcResult = {
      data: null,
      error: { code: 'PGRST202', message: 'function does not exist' },
    }
    h.singleResult = { data: studentJson, error: null }
    const row = await createStudentWithEnrollments('t1', input, enrolments)
    expect(row.id).toBe('s1')
    expect(h.insertRows).toHaveLength(1)
    expect(h.upsertRows).toHaveLength(1)
    expect(h.upsertRows[0]).toMatchObject({ student_id: 's1', group_id: 'g1' })
  })
})

describe('validateStudentPhones — موبايل مصري إلزامي الصيغة (3A-913)', () => {
  it('فارغ/غائب يمر (الحقلان اختياريان)', () => {
    expect(validateStudentPhones({ phone: null, guardian_phone: null })).toBeNull()
    expect(validateStudentPhones({ phone: '', guardian_phone: '   ' })).toBeNull()
  })
  it('أرقام مصرية بكل الصيغ تمر', () => {
    expect(
      validateStudentPhones({ phone: '01001234567', guardian_phone: '01112223334' }),
    ).toBeNull()
    expect(
      validateStudentPhones({ phone: '+201001234567', guardian_phone: '01512345678' }),
    ).toBeNull()
    expect(validateStudentPhones({ phone: '012 1234 5678', guardian_phone: null })).toBeNull()
  })
  it('«123» مرفوض — الحالة المرصودة', () => {
    expect(validateStudentPhones({ phone: '123', guardian_phone: null })).toBe(
      t('students.formPhoneError'),
    )
  })
  it('موبايل ولي الأمر غير الصالح مرفوض برسالة ولي الأمر', () => {
    expect(validateStudentPhones({ phone: '01001234567', guardian_phone: '123' })).toBe(
      t('students.formGuardianPhoneError'),
    )
  })
  it('بادئة أرضية/أجنبية مرفوضة', () => {
    expect(validateStudentPhones({ phone: '0223456789', guardian_phone: null })).toBe(
      t('students.formPhoneError'),
    )
    expect(validateStudentPhones({ phone: '+447911123456', guardian_phone: null })).toBe(
      t('students.formPhoneError'),
    )
  })
})

describe('isGroupFull — حارس سعة المجموعة (3A-925 بند ١)', () => {
  it('بلا سعة (null) لا تمتلئ أبداً مهما كبر العدد', () => {
    expect(isGroupFull(null, 0)).toBe(false)
    expect(isGroupFull(null, 500)).toBe(false)
  })
  it('أقل من السعة = مكان متاح', () => {
    expect(isGroupFull(10, 0)).toBe(false)
    expect(isGroupFull(10, 9)).toBe(false)
  })
  it('عند السعة أو فوقها = ممتلئة (حالة المالك: سعة 1 وطالب ثانٍ)', () => {
    expect(isGroupFull(1, 1)).toBe(true)
    expect(isGroupFull(10, 10)).toBe(true)
    expect(isGroupFull(10, 11)).toBe(true)
  })
})

describe('findFullGroupForRestore — حارس الاستئناف (MR-D32)', () => {
  const groups = [
    { id: 'g1', name: 'فيزياء', capacity: 5 },
    { id: 'g2', name: 'كيمياء', capacity: 1 },
    { id: 'g3', name: 'أحياء', capacity: null },
  ]
  it('كرسي شاغر في كل المجموعات = لا حاجب', () => {
    expect(
      findFullGroupForRestore(groups, new Map([['g1', 2], ['g2', 0]])),
    ).toBeNull()
  })
  it('مجموعة ممتلئة تُرجَع باسمها وسعتها', () => {
    expect(
      findFullGroupForRestore(groups, new Map([['g1', 2], ['g2', 1]])),
    ).toEqual({ id: 'g2', name: 'كيمياء', capacity: 1 })
  })
  it('بلا سعة (null) لا تمتلئ أبداً مهما كبر العدد', () => {
    expect(
      findFullGroupForRestore(groups, new Map([['g3', 500]])),
    ).toBeNull()
  })
  it('مجموعة غائبة من الخريطة تُعامل كصفر نشطين', () => {
    expect(findFullGroupForRestore(groups, new Map())).toBeNull()
  })
})

describe('fetchStudentsCount — عدّ الطلاب النشطين (3A-953)', () => {
  it('يُرجع العدّ ويفلتر teacher_id + paused=false فقط', async () => {
    resetMocks()
    h.countResult = 12
    const count = await fetchStudentsCount('t1')
    expect(count).toBe(12)
    expect(h.eqCalls).toContainEqual(['teacher_id', 't1'])
    expect(h.eqCalls).toContainEqual(['paused', false])
  })

  it('عدّ null يُرجَع صفراً', async () => {
    resetMocks()
    h.countResult = null
    const count = await fetchStudentsCount('t1')
    expect(count).toBe(0)
  })
})
