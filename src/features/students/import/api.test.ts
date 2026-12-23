import { beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../../i18n'
import { importStudentsFromFile, type FileImportItem } from './api'
import type { BulkImportRow, BulkImportRowResult } from '../api'
import type { ClassifiedRow, ParsedStudentRow } from './logic'

/**
 * تنفيذ الاستيراد — جماعي (0088، MR-D38): الدفعة كلها نداء واحد
 * (مقاطع 50 صفاً داخل importStudentsBulk)؛ وترجمة نتائج الصفوف
 * لعدّادات الاستيراد بلا أي تغيير في الدلالات: صف فاشل (سعة/أرشفة/
 * كود مكرر/حد) يفشل وحده برسالة عربية ولا يوقف بقية الصفوف، والصف
 * بلا نتيجة في المخرجات يُحسب فاشلاً لا مفقوداً.
 */

const h = vi.hoisted(() => ({
  bulkRows: [] as BulkImportRow[],
  bulkResults: [] as BulkImportRowResult[],
}))

vi.mock('../api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../api')>()
  return {
    ...actual,
    importStudentsBulk: async (_teacherId: string, rows: BulkImportRow[]) => {
      h.bulkRows.push(...rows)
      return h.bulkResults
    },
  }
})

function okResult(n: number): BulkImportRowResult {
  return { row_number: n, ok: true, student_id: `s${n}`, public_code: `C${n}`, error: null }
}

function failResult(n: number, error: string): BulkImportRowResult {
  return { row_number: n, ok: false, student_id: null, public_code: null, error }
}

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

function item(name: string, code: string | null = null, rowNumber = 1): FileImportItem {
  const classified: ClassifiedRow = {
    row: row({ name, code, rowNumber }),
    status: 'ready',
    reason: '',
    price_override: null,
  }
  return { classified, includeDuplicate: false }
}

beforeEach(() => {
  h.bulkRows = []
  h.bulkResults = []
})

describe('importStudentsFromFile — جماعي 0088 (MR-D38)', () => {
  it('صفان يستهدفان مجموعة مؤرشفة: كل صف يفشل وحده برسالة تسمّي المجموعة ولا يوقف الاستيراد', async () => {
    h.bulkResults = [failResult(1, 'group_archived:مجموعة مؤرشفة'), failResult(2, 'group_archived:مجموعة مؤرشفة')]
    const result = await importStudentsFromFile(
      't1',
      [item('طالب مؤرشف', null, 1), item('طالب مؤرشف ٢', null, 2)],
      'g-archived',
    )
    expect(h.bulkRows).toHaveLength(2)
    expect(result.created).toBe(0)
    expect(result.enrolled).toBe(0)
    expect(result.failed).toBe(2)
    expect(result.errors).toHaveLength(2)
    expect(result.errors[0]).toContain('مجموعة مؤرشفة')
    expect(result.errors[0]).toContain('طالب مؤرشف')
    expect(result.errors[1]).toContain('طالب مؤرشف ٢')
  })

  it('صف إلى مجموعة نشطة يُسجَّل بنجاح', async () => {
    h.bulkResults = [okResult(1)]
    const result = await importStudentsFromFile('t1', [item('طالب نشط')], 'g-active')
    expect(result.created).toBe(1)
    expect(result.enrolled).toBe(1)
    expect(result.errors).toHaveLength(0)
    expect(h.bulkRows[0].enrollments[0]?.group_id).toBe('g-active')
  })

  it('بلا مجموعة: يُنشأ الطالب بلا تسجيل وبلا خطأ', async () => {
    h.bulkResults = [okResult(1)]
    const result = await importStudentsFromFile('t1', [item('طالب بلا مجموعة')], null)
    expect(result.created).toBe(1)
    expect(result.enrolled).toBe(0)
    expect(result.errors).toHaveLength(0)
    expect(h.bulkRows[0].enrollments).toHaveLength(0)
  })

  it('كود عام في الصف يُمرَّر في حمولة الدفعة صراحة (ذهاباً وإياباً)', async () => {
    h.bulkResults = [okResult(1)]
    const result = await importStudentsFromFile('t1', [item('طالب بكود', 'ABC12345')], 'g-active')
    expect(result.created).toBe(1)
    expect(h.bulkRows[0].publicCode).toBe('ABC12345')
  })

  it('صف فاشل وسط ناجحين: يُحسب وحده ويُترجم خطؤه (سعة) ولا يوقف الباقي', async () => {
    h.bulkResults = [okResult(1), failResult(2, 'group_full:30'), okResult(3)]
    const result = await importStudentsFromFile(
      't1',
      [item('طالب ١', null, 1), item('طالب ٢', null, 2), item('طالب ٣', null, 3)],
      'g-active',
    )
    expect(result.created).toBe(2)
    expect(result.enrolled).toBe(2)
    expect(result.failed).toBe(1)
    expect(result.errors).toHaveLength(1)
    expect(result.errors[0]).toContain('30')
    expect(result.errors[0]).toContain('طالب ٢')
  })

  it('كود مكرر: رسالة الكود الموجود بالكود نفسه', async () => {
    h.bulkResults = [failResult(1, 'duplicate_code')]
    const result = await importStudentsFromFile('t1', [item('طالب مكرر', 'ABC12345')], 'g-active')
    expect(result.failed).toBe(1)
    expect(result.errors[0]).toContain('ABC12345')
  })

  it('حد الطلاب: رسالة الترقية لا الخطأ الخام', async () => {
    h.bulkResults = [failResult(1, 'limit_reached:max_students')]
    const result = await importStudentsFromFile('t1', [item('طالب فوق الحد')], 'g-active')
    expect(result.failed).toBe(1)
    expect(result.errors[0]).toContain(t('settings.usageLimitStudentsReached'))
  })

  it('صف بلا نتيجة في المخرجات يُحسب فاشلاً لا مفقوداً', async () => {
    h.bulkResults = [okResult(1)]
    const result = await importStudentsFromFile(
      't1',
      [item('طالب ١', null, 1), item('طالب ٢', null, 2)],
      'g-active',
    )
    expect(result.created).toBe(1)
    expect(result.failed).toBe(1)
    expect(result.errors).toHaveLength(1)
    expect(result.errors[0]).toContain('طالب ٢')
  })

  it('الدفعة كلها نداء جماعي واحد بلا نداء لكل صف', async () => {
    const items = Array.from({ length: 5 }, (_, i) => item(`طالب ${i + 1}`, null, i + 1))
    h.bulkResults = items.map((_, i) => okResult(i + 1))
    const result = await importStudentsFromFile('t1', items, 'g-active')
    expect(result.created).toBe(5)
    expect(h.bulkRows).toHaveLength(5)
    expect(h.bulkRows.map((r) => r.rowNumber)).toEqual([1, 2, 3, 4, 5])
  })
})

describe('(QA-2) تسجيل كل طالب في مجموعته من الملف', () => {
  it('group_id على الصف بيسجّل فيه بدل مجموعة الشيت', async () => {
    h.bulkResults = [okResult(1)]
    const it1 = item('طالب بلا مجموعة', null, 1)
    it1.group_id = 'g-from-file'
    const result = await importStudentsFromFile('t1', [it1], null)
    expect(h.bulkRows[0].enrollments[0]?.group_id).toBe('g-from-file')
    expect(result.enrolled).toBe(1)
  })
})
