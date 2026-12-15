import { beforeEach, describe, expect, it, vi } from 'vitest'
import { quickImportStudents, normalizeImportPhone } from './apiImport'
import type { BulkImportRow, BulkImportRowResult } from '../students/api'
import type { StudentRow } from '../../types/database'

/**
 * الاستيراد السريع (نص) — جماعي (0088، MR-D38): الأسطر كلها دفعة
 * واحدة؛ فشل السطر يفشل السطر وحده برسالة عربية ولا يوقف الباقي.
 *
 * كشف التكرار (طلب المالك 2026-12-13 — جولة E2E ٣): المفتاح = موبايل
 * الطالب بعد التطبيع؛ الاسم وحده ليس مفتاحاً؛ المكرر يُتخطّى افتراضياً
 * أو يُحدَّث باختيار المدرس.
 */

const h = vi.hoisted(() => ({
  bulkRows: [] as BulkImportRow[],
  bulkResults: [] as BulkImportRowResult[],
  groups: [] as { id: string; name: string }[],
  existing: [] as unknown[],
  updates: [] as { studentId: string; name: string }[],
  enrolls: [] as { student_id: string; group_id: string }[],
}))

vi.mock('../students/api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../students/api')>()
  return {
    ...actual,
    fetchStudents: async () => h.existing,
    importStudentsBulk: async (_teacherId: string, rows: BulkImportRow[]) => {
      h.bulkRows.push(...rows)
      return h.bulkResults
    },
    updateStudent: async (_t: string, studentId: string, input: { name: string }) => {
      h.updates.push({ studentId, name: input.name })
      return { id: studentId }
    },
    upsertEnrollment: async (_t: string, input: { student_id: string; group_id: string }) => {
      h.enrolls.push({ student_id: input.student_id, group_id: input.group_id })
      return { id: 'e1' }
    },
  }
})

vi.mock('../groups/api', () => ({
  fetchGroups: async () => h.groups,
}))

function okResult(n: number): BulkImportRowResult {
  return { row_number: n, ok: true, student_id: `s${n}`, public_code: `C${n}`, error: null }
}

function student(over: Partial<StudentRow>): StudentRow {
  return {
    id: 's1',
    teacher_id: 't1',
    public_code: 'AAA111',
    name: 'طالب موجود',
    grade: null,
    school: null,
    paused: false,
    phone: '01001234567',
    guardian_name: null,
    guardian_phone: null,
    level_note: null,
    created_at: '2026-12-01T00:00:00Z',
    updated_at: '2026-12-01T00:00:00Z',
    ...over,
  } as StudentRow
}

beforeEach(() => {
  h.bulkRows = []
  h.bulkResults = []
  h.existing = []
  h.updates = []
  h.enrolls = []
  h.groups = [
    { id: 'g-a', name: 'مجموعة أ' },
    { id: 'g-b', name: 'مجموعة ب' },
  ]
})

describe('quickImportStudents — جماعي 0088 (MR-D38)', () => {
  it('سطران بمجموعتين: دفعة واحدة بحمولة سليمة ومطابقة بالاسم', async () => {
    h.bulkResults = [okResult(1), okResult(2)]
    const result = await quickImportStudents(
      't1',
      'طالب أول, 01001234567, مجموعة أ\nطالب ثانٍ, 01112223334, مجموعة ب',
    )
    expect(result.created).toBe(2)
    expect(result.enrolled).toBe(2)
    expect(result.errors).toHaveLength(0)
    expect(h.bulkRows).toHaveLength(2)
    expect(h.bulkRows[0].rowNumber).toBe(1)
    expect(h.bulkRows[0].student.name).toBe('طالب أول')
    expect(h.bulkRows[0].student.phone).toBe('01001234567')
    expect(h.bulkRows[0].enrollments[0]?.group_id).toBe('g-a')
    expect(h.bulkRows[1].enrollments[0]?.group_id).toBe('g-b')
  })

  it('سطر فاشل (سعة) لا يوقف بقية الأسطر', async () => {
    // (QA-3) الاسم لازم يطابق مجموعة موجودة — مفيش «أول مجموعة» بديل
    h.groups = [{ id: 'g1', name: 'مجموعة أ' }]
    h.bulkResults = [
      okResult(1),
      { row_number: 2, ok: false, student_id: null, public_code: null, error: 'group_full:30' },
    ]
    const result = await quickImportStudents('t1', 'طالب أول, , مجموعة أ\nطالب ثانٍ, , مجموعة أ')
    expect(result.created).toBe(1)
    expect(result.enrolled).toBe(1)
    expect(result.errors).toHaveLength(1)
    expect(result.errors[0]).toContain('طالب ثانٍ')
    expect(result.errors[0]).toContain('30')
  })

  it('سطر بلا اسم يُتخطى ويُحسب؛ وسطر بلا مجموعة يُنشأ بلا تسجيل', async () => {
    h.bulkRows = []
    h.bulkResults = [okResult(1)]
    h.groups = []
    const result = await quickImportStudents('t1', 'طالب وحيد\n, 01001234567\n')
    expect(result.created).toBe(1)
    expect(result.enrolled).toBe(0)
    expect(result.skippedLines).toBe(1)
    expect(h.bulkRows[0].enrollments).toHaveLength(0)
  })

  it('صف بلا نتيجة في المخرجات يُحسب خطأً لا مفقوداً', async () => {
    h.bulkResults = [okResult(1)]
    const result = await quickImportStudents('t1', 'طالب أول\nطالب ثانٍ')
    expect(result.created).toBe(1)
    expect(result.errors).toHaveLength(1)
    expect(result.errors[0]).toContain('طالب ثانٍ')
  })
})

describe('كشف التكرار بالموبايل (طلب المالك 2026-12-13)', () => {
  it('نفس الموبايل باسم مختلف ⇒ لا طالب جديد (يُتخطّى ويُذكر)', async () => {
    h.existing = [student({ id: 's1', name: 'طالب موجود', phone: '01001234567' })]
    const result = await quickImportStudents('t1', 'اسم مختلف تماما, 01001234567, مجموعة أ')
    expect(result.created).toBe(0)
    expect(result.duplicates).toBe(1)
    expect(result.duplicateNames).toEqual(['اسم مختلف تماما'])
    expect(h.bulkRows).toHaveLength(0)
  })

  it('نفس الاسم برقم مختلف ⇒ طالب جديد عادي (الاسم ليس مفتاح تكرار)', async () => {
    h.existing = [student({ id: 's1', name: 'طالب موجود', phone: '01001234567' })]
    h.bulkResults = [okResult(1)]
    const result = await quickImportStudents('t1', 'طالب موجود, 01099998888, مجموعة أ')
    expect(result.created).toBe(1)
    expect(result.duplicates).toBe(0)
    expect(h.bulkRows).toHaveLength(1)
  })

  it('نفس الرقم بصيغتين مختلفتين (+20 / 0020 / مسافات) ⇒ مكرر', async () => {
    h.existing = [student({ id: 's1', name: 'طالب موجود', phone: '01001234567' })]
    const result = await quickImportStudents(
      't1',
      'طالب أ, +201001234567, مجموعة أ\nطالب ب, 00201001234567, مجموعة أ\nطالب ج, 0100 123 4567, مجموعة أ',
    )
    expect(result.created).toBe(0)
    expect(result.duplicates).toBe(3)
  })

  it('نفس الموبايل مرتين داخل النص نفسه ⇒ السطر الثاني مكرر', async () => {
    h.bulkResults = [okResult(1)]
    const result = await quickImportStudents(
      't1',
      'طالب أول, 01112223334, مجموعة أ\nطالب ثانٍ, 01112223334, مجموعة أ',
    )
    expect(result.created).toBe(1)
    expect(result.duplicates).toBe(1)
    expect(h.bulkRows).toHaveLength(1)
  })

  it('وضع «حدّث بياناته»: يحدّث الاسم ويسجّل الطالب الموجود في المجموعة', async () => {
    h.existing = [student({ id: 's1', name: 'اسم قديم', phone: '01001234567' })]
    const result = await quickImportStudents('t1', 'اسم جديد, 01001234567, مجموعة ب', {
      mode: 'update',
    })
    expect(result.created).toBe(0)
    expect(result.duplicates).toBe(1)
    expect(result.updated).toBe(1)
    expect(h.updates).toEqual([{ studentId: 's1', name: 'اسم جديد' }])
    expect(h.enrolls).toEqual([{ student_id: 's1', group_id: 'g-b' }])
  })

  it('تطبيع الموبايل: صيغة واحدة لكل الحالات', () => {
    expect(normalizeImportPhone('01001234567')).toBe('01001234567')
    expect(normalizeImportPhone('+201001234567')).toBe('01001234567')
    expect(normalizeImportPhone('00201001234567')).toBe('01001234567')
    expect(normalizeImportPhone('0100 123 4567')).toBe('01001234567')
    expect(normalizeImportPhone('')).toBeNull()
    expect(normalizeImportPhone(null)).toBeNull()
  })
})

describe('(QA-3) الاستيراد السريع — اسم مجموعة مش موجود', () => {
  it('السطر يترفض برسالة باسم المجموعة، مش يسقط في أول مجموعة', async () => {
    h.groups = [{ id: 'g1', name: 'مجموعة أ' }]
    h.bulkRows = []
    h.bulkResults = [okResult(1)]
    const result = await quickImportStudents('t1', 'طالب تجريبي, 01001234567, مجموعة وهمية')
    expect(result.created).toBe(0)
    expect(result.errors).toHaveLength(1)
    expect(result.errors[0]).toContain('مجموعة وهمية')
    expect(h.bulkRows).toHaveLength(0)
  })
})
