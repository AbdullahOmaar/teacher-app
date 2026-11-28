import { beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../../i18n'
import { importStudentsFromFile, type FileImportItem } from './api'
import type { ClassifiedRow, ParsedStudentRow } from './logic'

/**
 * تنفيذ الاستيراد — الذرية (0082، MR-D16): صف يستهدف مجموعة مؤرشفة
 * يفشل كله (بلا طالب يتيم) برسالة واضحة، وبقية الصفوف تكمل بلا توقف.
 * هذا يستبدل سابقة حارس السعة/الأرشفة القديمة (الطالب يُنشأ ثم يُرفض
 * تسجيله) — السابقة المذكورة في تعليق PR #95.
 */

const h = vi.hoisted(() => ({
  createdIds: [] as string[],
  enrollCalls: [] as string[],
  publicCodes: [] as (string | null | undefined)[],
}))

vi.mock('../api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../api')>()
  return {
    ...actual,
    createStudentWithEnrollments: async (
      _teacherId: string,
      input: { name: string },
      enrollments: { group_id: string }[],
      publicCode?: string | null,
    ) => {
      const id = `stu-${input.name}`
      h.publicCodes.push(publicCode)
      if (enrollments[0]?.group_id === 'g-archived') {
        throw new Error(t('students.enrollGroupArchived', { name: 'مجموعة مؤرشفة' }))
      }
      h.createdIds.push(id)
      if (enrollments[0]) h.enrollCalls.push(enrollments[0].group_id)
      return { id, name: input.name }
    },
  }
})

function row(over: Partial<ParsedStudentRow> & { name: string }): ParsedStudentRow {
  return {
    rowNumber: 1,
    code: null,
    grade: null,
    school: null,
    phone: null,
    guardian_name: null,
    guardian_phone: null,
    group_name: null,
    level_note: null,
    price_raw: null,
    ...over,
  }
}

function item(name: string, code: string | null = null): FileImportItem {
  const classified: ClassifiedRow = {
    row: row({ name, code }),
    status: 'ready',
    reason: '',
    price_override: null,
  }
  return { classified, includeDuplicate: false }
}

beforeEach(() => {
  h.createdIds = []
  h.enrollCalls = []
  h.publicCodes = []
})

describe('importStudentsFromFile — صف يستهدف مجموعة مؤرشفة (ذري 0082)', () => {
  it('صفان يستهدفان مجموعة مؤرشفة: كل صف يفشل كله بلا طالب يتيم ولا يوقف الاستيراد', async () => {
    const result = await importStudentsFromFile(
      't1',
      [item('طالب مؤرشف'), item('طالب مؤرشف ٢')],
      'g-archived',
    )
    // ذري (0082): فشل التسجيل يُفشل الصف كله — صفر طالب يُنشأ،
    // وكل رفض مسجَّل برسالة تسمّي المجموعة المؤرشفة واسم الطالب.
    expect(result.created).toBe(0)
    expect(result.enrolled).toBe(0)
    expect(result.failed).toBe(2)
    expect(h.createdIds).toHaveLength(0)
    expect(result.errors).toHaveLength(2)
    expect(result.errors[0]).toContain('مجموعة مؤرشفة')
    expect(result.errors[0]).toContain('طالب مؤرشف')
    expect(result.errors[1]).toContain('طالب مؤرشف ٢')
  })

  it('صف إلى مجموعة نشطة يُسجَّل بنجاح', async () => {
    const result = await importStudentsFromFile('t1', [item('طالب نشط')], 'g-active')
    expect(result.created).toBe(1)
    expect(result.enrolled).toBe(1)
    expect(result.errors).toHaveLength(0)
    expect(h.enrollCalls).toContain('g-active')
  })

  it('بلا مجموعة: يُنشأ الطالب بلا تسجيل وبلا خطأ', async () => {
    const result = await importStudentsFromFile('t1', [item('طالب بلا مجموعة')], null)
    expect(result.created).toBe(1)
    expect(result.enrolled).toBe(0)
    expect(result.errors).toHaveLength(0)
  })

  it('كود عام في الصف يُمرَّر للدالة صراحة (ذهاباً وإياباً)', async () => {
    const result = await importStudentsFromFile('t1', [item('طالب بكود', 'ABC12345')], 'g-active')
    expect(result.created).toBe(1)
    expect(h.publicCodes).toContain('ABC12345')
  })
})
