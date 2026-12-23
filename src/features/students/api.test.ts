import { describe, expect, it, vi } from 'vitest'
import {
  createStudent,
  createStudentWithEnrollments,
  createStudentWithPublicCode,
  fetchStudentsCount,
  findFullGroupForRestore,
  importStudentsBulk,
  isGroupFull,
  mapBulkImportRowError,
  guardianPhoneChanged,
  normalizeStudentInput,
  normalizeStudentPhones,
  updateStudent,
  upsertEnrollment,
  validateStudentName,
  validateStudentPhones,
  type BulkImportRow,
} from './api'
import { t } from '../../i18n'
import type { StudentInput } from '../../types/database'

const h = vi.hoisted(() => ({
  rpcResult: { data: null as unknown, error: null as unknown },
  rpcCalls: [] as { name: string; args: unknown }[],
  bulkQueue: [] as { data: unknown; error: unknown }[],
  eqCalls: [] as [string, unknown][],
  singleResult: { data: null as unknown, error: null as unknown },
  countResult: 0 as number | null,
  insertRows: [] as unknown[],
  updateRows: [] as unknown[],
  upsertRows: [] as unknown[],
  fromTables: [] as string[],
  beforeRow: null as unknown,
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    rpc: (name: string, args: unknown) => {
      h.rpcCalls.push({ name, args })
      if (name === 'check_usage_limit') return Promise.resolve({ data: null, error: null })
      if (name === 'import_students_bulk' && h.bulkQueue.length > 0) {
        return Promise.resolve(h.bulkQueue.shift())
      }
      return Promise.resolve(h.rpcResult)
    },
    from: (table: string) => {
      h.fromTables.push(table)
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
      chain.update = (row: unknown) => {
        h.updateRows.push(row)
        return chain
      }
      chain.upsert = (row: unknown) => {
        h.upsertRows.push(row)
        return chain
      }
      chain.is = () => chain
      chain.maybeSingle = () => Promise.resolve({ data: h.beforeRow, error: null })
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
  h.bulkQueue = []
  h.eqCalls = []
  h.singleResult = { data: null, error: null }
  h.countResult = 0
  h.insertRows = []
  h.updateRows = []
  h.upsertRows = []
  h.fromTables = []
  h.beforeRow = null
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

  it('الموبايلات تُخزَّن موحّدة 01… في حمولة RPC (MR-D44)', async () => {
    resetMocks()
    h.rpcResult = { data: studentJson, error: null }
    const row = await createStudentWithEnrollments(
      't1',
      { ...input, phone: '+201001234567', guardian_phone: '٠١١١٢٢٢٣٣٣٤' },
      enrolments,
    )
    expect(row.id).toBe('s1')
    const call = h.rpcCalls.find((c) => c.name === 'create_student_with_enrollments')
    const args = call?.args as { p_student: { phone: string; guardian_phone: string } }
    expect(args.p_student.phone).toBe('01001234567')
    expect(args.p_student.guardian_phone).toBe('+201112223334')
  })

  it('مجموعة ممتلئة (group_full:30) تُترجم لرسالة السعة بالسعة', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: 'P0001', message: 'group_full:30' } }
    await expect(createStudentWithEnrollments('t1', input, enrolments)).rejects.toThrow(
      t('students.enrollGroupFull', { capacity: 30 }),
    )
  })

  // عيب e2e ١١ ديسمبر: التسجيل المباشر في مجموعة ممتلئة كان بيعدي بلا
  // رسالة. التريجر 0147 بيرفع group_full على الجدول نفسه، والعميل لازم
  // يترجمها لنفس الرسالة العربية.
  it('التسجيل المباشر في مجموعة ممتلئة (0147) يترجم لرسالة السعة', async () => {
    resetMocks()
    h.singleResult = { data: null, error: { code: 'P0001', message: 'group_full:2' } }
    await expect(
      upsertEnrollment('t1', { student_id: 's1', group_id: 'g1', price_override: null, prepaid_sessions: null }),
    ).rejects.toThrow(t('students.enrollGroupFull', { capacity: 2 }))
  })

  it('التسجيل المباشر في مجموعة مؤرشفة يترجم لرسالة الأرشفة', async () => {
    resetMocks()
    h.singleResult = { data: null, error: { code: 'P0001', message: 'group_archived:مجموعة السبت' } }
    await expect(
      upsertEnrollment('t1', { student_id: 's1', group_id: 'g1', price_override: null, prepaid_sessions: null }),
    ).rejects.toThrow(t('students.enrollGroupArchived', { name: 'مجموعة السبت' }))
  })

  it('اسم أطول من الحد (name too long) تُترجم لرسالة الطول لا «إلزامي» (MR-D107)', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: 'P0001', message: 'name too long' } }
    await expect(createStudentWithEnrollments('t1', input, enrolments)).rejects.toThrow(
      t('students.formNameTooLong'),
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

describe('normalizeStudentInput — تطبيع دفعة 11 (140/177/143)', () => {
  it('موبايل ولي أمر بأرقام عربية ⇒ لاتيني موحّد', () => {
    const out = normalizeStudentInput({ ...input, guardian_phone: '٠١٠١٢٣٤٥٦٧٨' })
    expect(out.guardian_phone).toBe('+201012345678')
  })
  it('رقم بلا صفر أول (10 أرقام تبدأ بـ 1) ⇒ يُستعاد صفره', () => {
    const out = normalizeStudentInput({ ...input, phone: '1000000098' })
    expect(out.phone).toBe('01000000098')
  })
  it('نصوص بمسافات زيادة ⇒ مقصوصة ومدمجة', () => {
    const out = normalizeStudentInput({
      ...input,
      name: '  أحمد   محمد  ',
      school: 'مدرسة   النيل  الخاصة ',
      guardian_name: '  ولي   أمر ',
    })
    expect(out.name).toBe('أحمد محمد')
    expect(out.school).toBe('مدرسة النيل الخاصة')
    expect(out.guardian_name).toBe('ولي أمر')
  })
  it('رقم غير صالح يُترك خاماً ليرفضه التحقق، والفارغ يُترك كما هو', () => {
    const out = normalizeStudentInput({ ...input, phone: 'xyz789', guardian_phone: '' })
    expect(out.phone).toBe('xyz789')
    expect(out.guardian_phone).toBe('')
  })
})

describe('createStudent — حفظ موحَّد (دفعة 11)', () => {
  it('يخزّن موبايل ولي الأمر العربي لاتينياً موحّداً', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudent('t1', { ...input, guardian_phone: '٠١٠١٢٣٤٥٦٧٨' })
    expect(h.insertRows).toHaveLength(1)
    expect(h.insertRows[0]).toMatchObject({ guardian_phone: '+201012345678' })
  })
  it('يخزّن رقماً بلا صفر أول بصيغة 01xxxxxxxxx', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudent('t1', { ...input, phone: '1000000098' })
    expect(h.insertRows[0]).toMatchObject({ phone: '01000000098' })
  })
  it('يخزّن الاسم منظفاً من المسافات الزيادة', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudent('t1', { ...input, name: '  أحمد   محمد  ' })
    expect(h.insertRows[0]).toMatchObject({ name: 'أحمد محمد' })
  })
  it('رقم غير صالح بعد التطبيع يُرفض برسالة عربية ولا يصل للقاعدة', async () => {
    resetMocks()
    await expect(createStudent('t1', { ...input, phone: 'xyz789' })).rejects.toThrow(
      t('students.formPhoneError'),
    )
    expect(h.insertRows).toHaveLength(0)
  })
})

describe('updateStudent — التطبيع يمر في التحديث أيضاً (دفعة 11)', () => {
  it('موبايل غير صالح بعد التطبيع يُرفض قبل أي كتابة', async () => {
    resetMocks()
    await expect(
      updateStudent('t1', 's1', { ...input, guardian_phone: 'xyz789' }, '2026-11-28T10:00:00Z'),
    ).rejects.toThrow(t('students.formGuardianPhoneError'))
  })
})

describe('MR-D82 — موبايل 10 أرقام يُحفظ مطبّعاً 01… في كل مسار كتابة', () => {
  it('createStudent: «1012345678» ⇒ «01012345678» للطالب وولي الأمر معاً', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudent('t1', { ...input, phone: '1012345678', guardian_phone: '1012345678' })
    expect(h.insertRows).toHaveLength(1)
    expect(h.insertRows[0]).toMatchObject({
      phone: '01012345678',
      guardian_phone: '+201012345678',
    })
  })

  it('createStudent: صيغ +20 و0020 تتوحّد لنفس صيغة التخزين', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudent('t1', {
      ...input,
      phone: '+201012345678',
      guardian_phone: '00201012345678',
    })
    expect(h.insertRows[0]).toMatchObject({
      phone: '01012345678',
      guardian_phone: '+201012345678',
    })
  })

  it('createStudent: الفارغ يبقى كما هو (null و«» — الحقلان اختياريان)', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudent('t1', { ...input, phone: null, guardian_phone: '' })
    expect(h.insertRows[0]).toMatchObject({ phone: null, guardian_phone: '' })
  })

  it('updateStudent: «1012345678» ⇒ «01012345678» في حمولة التحديث نفسها', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await updateStudent(
      't1',
      's1',
      { ...input, phone: '1012345678', guardian_phone: '+201012345678' },
      '2026-11-28T10:00:00Z',
    )
    expect(h.updateRows).toHaveLength(1)
    expect(h.updateRows[0]).toMatchObject({
      phone: '01012345678',
      guardian_phone: '+201012345678',
    })
  })

  it('createStudentWithPublicCode: التطبيع يسري مع الكود الصريح', async () => {
    resetMocks()
    h.singleResult = { data: studentJson, error: null }
    await createStudentWithPublicCode(
      't1',
      { ...input, phone: '1012345678', guardian_phone: '00201012345678' },
      'XYZ12345',
    )
    expect(h.insertRows[0]).toMatchObject({
      public_code: 'XYZ12345',
      phone: '01012345678',
      guardian_phone: '+201012345678',
    })
  })

  it('createStudentWithEnrollments: الجزء الوطني وحده يُطبّع في حمولة RPC', async () => {
    resetMocks()
    h.rpcResult = { data: studentJson, error: null }
    await createStudentWithEnrollments(
      't1',
      { ...input, phone: '1012345678', guardian_phone: '1012345678' },
      [{ group_id: 'g1', price_override: null, prepaid_sessions: null }],
    )
    const call = h.rpcCalls.find((c) => c.name === 'create_student_with_enrollments')
    const args = call?.args as { p_student: { phone: string; guardian_phone: string } }
    expect(args.p_student.phone).toBe('01012345678')
    expect(args.p_student.guardian_phone).toBe('+201012345678')
  })

  it('importStudentsBulk: حمولة RPC تُطبّع الموبايلات والفارغ يبقى فارغاً', async () => {
    resetMocks()
    const rows: BulkImportRow[] = [
      {
        rowNumber: 1,
        student: { ...input, phone: '1012345678', guardian_phone: '+201112223334' },
        enrollments: [{ group_id: 'g1', price_override: null, prepaid_sessions: null }],
        publicCode: null,
      },
      {
        rowNumber: 2,
        student: { ...input, phone: '00201012345678', guardian_phone: '' },
        enrollments: [{ group_id: 'g1', price_override: null, prepaid_sessions: null }],
        publicCode: null,
      },
    ]
    h.bulkQueue.push({
      data: {
        results: [
          { row_number: 1, ok: true, student_id: 's1', public_code: 'C1', error: null },
          { row_number: 2, ok: true, student_id: 's2', public_code: 'C2', error: null },
        ],
      },
      error: null,
    })
    const out = await importStudentsBulk('t1', rows)
    expect(out.map((r) => r.ok)).toEqual([true, true])
    const call = h.rpcCalls.find((c) => c.name === 'import_students_bulk')
    const payload = (
      call?.args as { p_rows: { student: { phone: unknown; guardian_phone: unknown } }[] }
    ).p_rows
    expect(payload[0].student.phone).toBe('01012345678')
    expect(payload[0].student.guardian_phone).toBe('+201112223334')
    expect(payload[1].student.phone).toBe('01012345678')
    expect(payload[1].student.guardian_phone).toBe('')
  })
})

describe('validateStudentPhones — موبايل مصري إلزامي الصيغة (3A-913)', () => {
  it('فارغ/غائب يمر (الحقلان اختياريان)', () => {
    expect(validateStudentPhones({ phone: null, guardian_phone: null })).toBeNull()
    expect(validateStudentPhones({ phone: '', guardian_phone: '   ' })).toBeNull()
  })
  it('أرقام مصرية بكل الصيغ تمر', () => {
    expect(
      validateStudentPhones({ phone: '01001234567', guardian_phone: '+201112223334' }),
    ).toBeNull()
    expect(
      validateStudentPhones({ phone: '+201001234567', guardian_phone: '01512345678' }),
    ).toBeNull()
    expect(validateStudentPhones({ phone: '012 1234 5678', guardian_phone: null })).toBeNull()
  })
  it('أرقام عربية مشرقية/ممتدة تمر بعد تحويلها (دفعة 11 — 140)', () => {
    expect(validateStudentPhones({ phone: '٠١٠١٢٣٤٥٦٧٨', guardian_phone: null })).toBeNull()
    expect(validateStudentPhones({ phone: null, guardian_phone: '۰۱۱۱۲۲۲۳۳۳۴' })).toBeNull()
  })
  it('رقم وطني بلا صفر أول يمر (دفعة 11 — 177)', () => {
    expect(validateStudentPhones({ phone: '1000000098', guardian_phone: null })).toBeNull()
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
  it('«xyz789» مرفوض — إدخال عيب MR-D44 حرفياً (FAIL 237)', () => {
    expect(validateStudentPhones({ phone: 'xyz789', guardian_phone: null })).toBe(
      t('students.formPhoneError'),
    )
  })
  it('موبايل ولي الأمر «xyz789» مرفوض برسالة ولي الأمر', () => {
    expect(validateStudentPhones({ phone: '01001234567', guardian_phone: 'xyz789' })).toBe(
      t('students.formGuardianPhoneError'),
    )
  })
  it('الأرقام العربية صالحة بعد تحويلها للاتينية (MR-D44)', () => {
    expect(validateStudentPhones({ phone: '٠١٠٠١٢٣٤٥٦٧', guardian_phone: null })).toBeNull()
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

describe('normalizeStudentPhones — student local, guardian E.164 (MR-D44)', () => {
  it('كل الصيغ الصالحة تتوحّد 01xxxxxxxxx', () => {
    expect(
      normalizeStudentPhones({ phone: '+201001234567', guardian_phone: '1001234567' }),
    ).toEqual({ phone: '01001234567', guardian_phone: '+201001234567' })
    expect(
      normalizeStudentPhones({ phone: '٠١٠٠١٢٣٤٥٦٧', guardian_phone: '011 1222 3334' }),
    ).toEqual({ phone: '01001234567', guardian_phone: '+201112223334' })
  })
  it('الفارغ/الغائب يبقى كما هو (الحقلان اختياريان)', () => {
    expect(normalizeStudentPhones({ phone: null, guardian_phone: '' })).toEqual({
      phone: null,
      guardian_phone: '',
    })
  })
  it('غير الصالح يُترك خاماً ليرفضه التحقق (لا كتابة مشوّهة)', () => {
    expect(normalizeStudentPhones({ phone: 'xyz789', guardian_phone: null })).toEqual({
      phone: 'xyz789',
      guardian_phone: null,
    })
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

describe('importStudentsBulk — استيراد جماعي عبر 0088 (MR-D38)', () => {
  const bulkRow = (n: number): BulkImportRow => ({
    rowNumber: n,
    student: { ...input, name: `طالب ${n}` },
    enrollments: [{ group_id: 'g1', price_override: null, prepaid_sessions: null }],
    publicCode: null,
  })
  const okResult = (n: number) => ({
    row_number: n,
    ok: true,
    student_id: `s${n}`,
    public_code: `C${n}`,
    error: null,
  })

  it('120 صفاً = 3 نداءات RPC فقط (50/50/20) بترقيم صفوف محفوظ', async () => {
    resetMocks()
    const rows = Array.from({ length: 120 }, (_, i) => bulkRow(i + 1))
    h.bulkQueue.push(
      { data: { results: rows.slice(0, 50).map((r) => okResult(r.rowNumber)) }, error: null },
      { data: { results: rows.slice(50, 100).map((r) => okResult(r.rowNumber)) }, error: null },
      { data: { results: rows.slice(100).map((r) => okResult(r.rowNumber)) }, error: null },
    )
    const out = await importStudentsBulk('t1', rows)
    expect(out).toHaveLength(120)
    const bulkCalls = h.rpcCalls.filter((c) => c.name === 'import_students_bulk')
    expect(bulkCalls).toHaveLength(3)
    const chunkSizes = bulkCalls.map(
      (c) => (c.args as { p_rows: unknown[] }).p_rows.length,
    )
    expect(chunkSizes).toEqual([50, 50, 20])
    const firstRows = (bulkCalls[0].args as { p_rows: { row_number: number }[] }).p_rows
    const lastRows = (bulkCalls[2].args as { p_rows: { row_number: number }[] }).p_rows
    expect(firstRows[0].row_number).toBe(1)
    expect(lastRows[19].row_number).toBe(120)
  })

  it('صف فاشل لا يوقف بقية الدفعة — النتائج 1:1 بالترتيب', async () => {
    resetMocks()
    const rows = [bulkRow(1), bulkRow(2), bulkRow(3)]
    h.bulkQueue.push({
      data: {
        results: [
          okResult(1),
          { row_number: 2, ok: false, student_id: null, public_code: null, error: 'group_full:30' },
          okResult(3),
        ],
      },
      error: null,
    })
    const out = await importStudentsBulk('t1', rows)
    expect(out.map((r) => r.ok)).toEqual([true, false, true])
    expect(out[1].error).toBe('group_full:30')
    expect(h.rpcCalls.filter((c) => c.name === 'import_students_bulk')).toHaveLength(1)
  })

  it('الدالة غائبة (PGRST202) — مسار رجوع صفاً صفاً بنفس النتائج', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: 'PGRST202', message: 'function does not exist' } }
    h.singleResult = { data: studentJson, error: null }
    const out = await importStudentsBulk('t1', [bulkRow(1), bulkRow(2)])
    expect(out.map((r) => r.ok)).toEqual([true, true])
    expect(h.insertRows).toHaveLength(2)
    expect(h.upsertRows).toHaveLength(2)
  })

  it('فشل نداء مقطّع بعد نجاح سابقه — صفه فاشلة والسابق محفوظ', async () => {
    resetMocks()
    const rows = Array.from({ length: 60 }, (_, i) => bulkRow(i + 1))
    h.bulkQueue.push(
      { data: { results: rows.slice(0, 50).map((r) => okResult(r.rowNumber)) }, error: null },
      { data: null, error: { code: 'XX000', message: 'boom' } },
    )
    const out = await importStudentsBulk('t1', rows)
    expect(out.filter((r) => r.ok)).toHaveLength(50)
    expect(out.filter((r) => !r.ok)).toHaveLength(10)
    expect(out.slice(50).every((r) => r.error === 'boom')).toBe(true)
  })

  it('ردّ مشوّه من الدالة — المقطع فاشل برسالة عامة لا استثناء', async () => {
    resetMocks()
    h.bulkQueue.push({ data: { nope: true }, error: null })
    const out = await importStudentsBulk('t1', [bulkRow(1)])
    expect(out).toHaveLength(1)
    expect(out[0].ok).toBe(false)
    expect(out[0].error).toBe(t('students.importErrorFallback'))
  })

  it('دفعة فارغة = بلا أي نداء', async () => {
    resetMocks()
    const out = await importStudentsBulk('t1', [])
    expect(out).toEqual([])
    expect(h.rpcCalls).toHaveLength(0)
  })
})

describe('mapBulkImportRowError — ترجمة علامات صف الدفعة', () => {
  it('group_full بالسعة', () => {
    expect(mapBulkImportRowError('group_full:30')).toBe(
      t('students.enrollGroupFull', { capacity: 30 }),
    )
  })
  it('group_archived بالاسم', () => {
    expect(mapBulkImportRowError('group_archived:مجموعة أ')).toBe(
      t('students.enrollGroupArchived', { name: 'مجموعة أ' }),
    )
  })
  it('duplicate_code بالكود', () => {
    expect(mapBulkImportRowError('duplicate_code', 'ABC12345')).toBe(
      t('students.impReasonCodeExists', { code: 'ABC12345' }),
    )
  })
  it('limit_reached برسالة الترقية', () => {
    expect(mapBulkImportRowError('limit_reached:max_students')).toBe(
      t('settings.usageLimitStudentsReached'),
    )
  })
  it('هاتف غير صالح برسالة الهاتف', () => {
    expect(mapBulkImportRowError('invalid phone')).toBe(t('students.formPhoneError'))
  })
  it('رسالة عربية جاهزة من مسار الرجوع تمر كما هي', () => {
    expect(mapBulkImportRowError('المجموعة ممتلئة')).toBe('المجموعة ممتلئة')
  })
  it('بلا خطأ = null', () => {
    expect(mapBulkImportRowError(null)).toBeNull()
    expect(mapBulkImportRowError('')).toBeNull()
  })
})

describe('createStudentWithEnrollments — توكن التكرار (MR-D116)', () => {
  const enrolments = [{ group_id: 'g1', price_override: null, prepaid_sessions: null }]
  const creates = () => h.rpcCalls.filter((c) => c.name === 'create_student_with_enrollments')

  it('ضغطتان في نفس اللحظة بنفس التوكن = نداء إنشاء واحد وطالب واحد', async () => {
    resetMocks()
    h.rpcResult = { data: studentJson, error: null }
    const token = 'form-open-1'
    const [first, second] = await Promise.all([
      createStudentWithEnrollments('t1', input, enrolments, null, token),
      createStudentWithEnrollments('t1', input, enrolments, null, token),
    ])
    expect(creates()).toHaveLength(1)
    expect(first.id).toBe('s1')
    expect(second.id).toBe('s1')
  })

  it('توكنان مختلفان = نداءان (الحارس لا يمنع إنشاءين مقصودين)', async () => {
    resetMocks()
    h.rpcResult = { data: studentJson, error: null }
    await Promise.all([
      createStudentWithEnrollments('t1', input, enrolments, null, 'form-a'),
      createStudentWithEnrollments('t1', input, enrolments, null, 'form-b'),
    ])
    expect(creates()).toHaveLength(2)
  })

  it('بعد فشل النداء يُحرَّر التوكن فتعمل إعادة المحاولة', async () => {
    resetMocks()
    h.rpcResult = { data: null, error: { code: '23514', message: 'group_full:30' } }
    await expect(
      createStudentWithEnrollments('t1', input, enrolments, null, 'form-retry'),
    ).rejects.toThrow()
    h.rpcResult = { data: studentJson, error: null }
    const row = await createStudentWithEnrollments('t1', input, enrolments, null, 'form-retry')
    expect(row.id).toBe('s1')
    expect(creates()).toHaveLength(2)
  })
})

describe('validateStudentName — أرقام ورموز بس مرفوضة (طلب المالك 2026-12-11)', () => {
  it('يقبل الأسماء الحقيقية عربي وإنجليزي وأسماء فيها أرقام كجزء', () => {
    expect(validateStudentName('محمد أحمد')).toBeNull()
    expect(validateStudentName('عبد الرحمن')).toBeNull()
    expect(validateStudentName('Muhammad Ali')).toBeNull()
    expect(validateStudentName("أ. محمد-سامي")).toBeNull()
    expect(validateStudentName('طالب 1')).toBeNull()
  })
  it('يرفض الاسم اللي كله أرقام (العيب الأصلي)', () => {
    expect(validateStudentName('1234567890')).not.toBeNull()
    expect(validateStudentName('١٢٣٤')).not.toBeNull()
    expect(validateStudentName('123 456')).not.toBeNull()
  })
  it('يرفض الرموز', () => {
    expect(validateStudentName('@#$%')).not.toBeNull()
    expect(validateStudentName('محمد!!!')).not.toBeNull()
    expect(validateStudentName('<b>محمد</b>')).not.toBeNull()
  })
  it('الفاضي مش مسؤوليته (له رسالة الإلزام)', () => {
    expect(validateStudentName('   ')).toBeNull()
  })
})

// ============================================================================
// QA-3 #1 — تغيير رقم ولي الأمر يلغي روابط بوابة ولي الأمر الحية.
// ============================================================================
describe('guardianPhoneChanged — تطبيع قبل المقارنة', () => {
  it('نفس الرقم بصيغ مختلفة مش تغيير', () => {
    expect(guardianPhoneChanged('0100 123 4567', '01001234567')).toBe(false)
  })

  it('رقم جديد فعلاً تغيير', () => {
    expect(guardianPhoneChanged('01000000000', '01001234567')).toBe(true)
  })

  it('فراغ على أي ناحية مش تغيير', () => {
    expect(guardianPhoneChanged(null, '01001234567')).toBe(false)
    expect(guardianPhoneChanged('01001234567', null)).toBe(false)
  })
})

describe('updateStudent — إلغاء روابط البوابة عند تغيير رقم ولي الأمر', () => {
  it('الرقم اتغيّر: تحديث ثانٍ على guardian_access_tokens بـrevoked_at', async () => {
    resetMocks()
    h.beforeRow = { guardian_phone: '01000000000' }
    h.singleResult = { data: studentJson, error: null }
    await updateStudent('t1', 's1', input, '2026-11-28T10:00:00Z')
    expect(h.fromTables).toContain('guardian_access_tokens')
    const revoke = h.updateRows.find(
      (r) => typeof r === 'object' && r !== null && 'revoked_at' in (r as Record<string, unknown>),
    ) as Record<string, unknown> | undefined
    expect(revoke?.revoked_at).toBeTruthy()
  })

  it('الرقم زي ما هو: مفيش أي تحديث على روابط البوابة', async () => {
    resetMocks()
    h.beforeRow = { guardian_phone: input.guardian_phone }
    h.singleResult = { data: studentJson, error: null }
    await updateStudent('t1', 's1', input, '2026-11-28T10:00:00Z')
    expect(h.fromTables).not.toContain('guardian_access_tokens')
  })
})
