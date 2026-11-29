import { beforeEach, describe, expect, it, vi } from 'vitest'
import { quickImportStudents } from './apiImport'
import type { BulkImportRow, BulkImportRowResult } from '../students/api'

/**
 * الاستيراد السريع (نص) — جماعي (0088، MR-D38): الأسطر كلها دفعة
 * واحدة؛ فشل السطر يفشل السطر وحده برسالة عربية ولا يوقف الباقي.
 */

const h = vi.hoisted(() => ({
  bulkRows: [] as BulkImportRow[],
  bulkResults: [] as BulkImportRowResult[],
  groups: [] as { id: string; name: string }[],
}))

vi.mock('../students/api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../students/api')>()
  return {
    ...actual,
    importStudentsBulk: async (_teacherId: string, rows: BulkImportRow[]) => {
      h.bulkRows.push(...rows)
      return h.bulkResults
    },
  }
})

vi.mock('../groups/api', () => ({
  fetchGroups: async () => h.groups,
}))

function okResult(n: number): BulkImportRowResult {
  return { row_number: n, ok: true, student_id: `s${n}`, public_code: `C${n}`, error: null }
}

beforeEach(() => {
  h.bulkRows = []
  h.bulkResults = []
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
    h.bulkResults = [
      okResult(1),
      { row_number: 2, ok: false, student_id: null, public_code: null, error: 'group_full:30' },
    ]
    const result = await quickImportStudents('t1', 'طالب أول\nطالب ثانٍ, , مجموعة أ')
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
