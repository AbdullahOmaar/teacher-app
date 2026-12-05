import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import type {
  TeacherProfileContentRow,
  TeacherProfileLessonRow,
} from '../../types/database'
import { LessonsManager } from './LessonsManager'

// كارت الدرس (ملاحظة مالك حية 2026-12-03 18:15): الإجراءات الخمسة
// بقت ورا أيقونة واحدة أعلى الكارت (قائمة بنفس الشروط)، والضغط على
// جسم الكارت بيفتح معاينة المحتوى الفعلي بنفس مكوّنات عرض الزائر.

const updateMutate = vi.hoisted(() => vi.fn())
const deleteMutate = vi.hoisted(() => vi.fn())

const parent = {
  id: 'c-1',
  teacher_id: 't-1',
  kind: 'course',
  title: 'الفيزياء: قوانين نيوتن والحركة',
  description: null,
  body: null,
  external_url: null,
  is_published: true,
  sort_order: 0,
  created_at: '2026-12-01T00:00:00Z',
  updated_at: '2026-12-01T00:00:00Z',
} as TeacherProfileContentRow

function lesson(
  partial: Partial<TeacherProfileLessonRow> & { id: string; title: string },
): TeacherProfileLessonRow {
  return {
    teacher_id: 't-1',
    course_id: 'c-1',
    lesson_kind: 'video',
    external_url: null,
    body: null,
    duration_label: null,
    is_published: true,
    sort_order: 0,
    created_at: '2026-12-01T00:00:00Z',
    updated_at: '2026-12-01T00:00:00Z',
    ...partial,
  } as TeacherProfileLessonRow
}

const lessons: TeacherProfileLessonRow[] = [
  lesson({
    id: 'v-1',
    title: 'درس الفيديو',
    lesson_kind: 'video',
    external_url: 'https://www.youtube.com/watch?v=CGdC5eZprW4',
    sort_order: 0,
  }),
  lesson({
    id: 'a-1',
    title: 'درس المقال',
    lesson_kind: 'article',
    body: 'فقرة أولى من المقال\n\nفقرة تانية من المقال',
    is_published: false,
    sort_order: 1,
  }),
  lesson({
    id: 'p-1',
    title: 'درس الملف',
    lesson_kind: 'pdf',
    external_url: 'https://example.com/lesson.pdf',
    sort_order: 2,
  }),
]

vi.mock('./hooks', () => ({
  useMyLessons: () => ({
    data: lessons,
    isPending: false,
    isError: false,
    error: null,
    refetch: async () => {},
  }),
  useCreateLesson: () => ({ mutate: () => {}, isPending: false }),
  useUpdateLesson: () => ({ mutate: updateMutate, isPending: false }),
  useDeleteLesson: () => ({ mutate: deleteMutate, isPending: false }),
}))

vi.mock('./api', () => ({
  isProfileSchemaMissing: () => false,
  uploadLessonPdf: async () => 'https://example.com/uploaded.pdf',
  validateBookPdfFile: () => null,
  validateLessonInput: () => null,
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => () => {},
}))

function renderManager() {
  return render(
    <LessonsManager teacherId="t-1" parent={parent} onClose={() => {}} />,
  )
}

function openMenu(index: number) {
  const buttons = screen.getAllByRole('button', { name: 'إجراءات الدرس' })
  fireEvent.click(buttons[index]!)
}

describe('LessonsManager — كارت الدرس', () => {
  beforeEach(() => {
    updateMutate.mockClear()
    deleteMutate.mockClear()
  })
  afterEach(cleanup)

  it('الكروت بلا أزرار نصية — أيقونة إجراءات واحدة لكل كارت', () => {
    renderManager()
    expect(screen.getAllByRole('button', { name: 'إجراءات الدرس' })).toHaveLength(3)
    expect(screen.queryByRole('button', { name: 'تعديل' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'حذف' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'إلغاء النشر' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'نقل لأعلى' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'نقل لأسفل' })).toBeNull()
  })

  it('القائمة فيها الإجراءات الخمسة ونقل لأعلى معطّل للأول', () => {
    renderManager()
    openMenu(0)
    expect(screen.getByRole('button', { name: /تعديل/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /إلغاء النشر/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /حذف/ })).toBeTruthy()
    const up = screen.getByRole('button', { name: /نقل لأعلى/ })
    const down = screen.getByRole('button', { name: /نقل لأسفل/ })
    expect((up as HTMLButtonElement).disabled).toBe(true)
    expect((down as HTMLButtonElement).disabled).toBe(false)
  })

  it('نقل لأسفل معطّل لآخر درس من قائمته', () => {
    renderManager()
    openMenu(2)
    const up = screen.getByRole('button', { name: /نقل لأعلى/ })
    const down = screen.getByRole('button', { name: /نقل لأسفل/ })
    expect((up as HTMLButtonElement).disabled).toBe(false)
    expect((down as HTMLButtonElement).disabled).toBe(true)
  })

  it('إلغاء النشر من القائمة بينفّذ نفس التبديل', () => {
    renderManager()
    openMenu(0)
    fireEvent.click(screen.getByRole('button', { name: /إلغاء النشر/ }))
    expect(updateMutate).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 'v-1',
        data: expect.objectContaining({ isPublished: false }),
      }),
      expect.anything(),
    )
  })

  it('نقل لأسفل من القائمة بيبدّل sort_order للجيران', () => {
    renderManager()
    openMenu(0)
    fireEvent.click(screen.getByRole('button', { name: /نقل لأسفل/ }))
    const calls = updateMutate.mock.calls.map(
      (c) => c[0] as { id: string; data: { sortOrder: number } },
    )
    expect(calls).toContainEqual(
      expect.objectContaining({ id: 'v-1', data: expect.objectContaining({ sortOrder: 1 }) }),
    )
    expect(calls).toContainEqual(
      expect.objectContaining({ id: 'a-1', data: expect.objectContaining({ sortOrder: 0 }) }),
    )
  })

  it('تعديل من القائمة بيفتح ورقة تعديل الدرس', () => {
    renderManager()
    openMenu(1)
    fireEvent.click(screen.getByRole('button', { name: /تعديل/ }))
    expect(screen.getByText('تعديل الدرس')).toBeTruthy()
  })

  it('حذف من القائمة بيفتح تأكيد الخطر نفسه', () => {
    renderManager()
    openMenu(0)
    fireEvent.click(screen.getByRole('button', { name: /حذف/ }))
    expect(screen.getByText('حذف الدرس؟')).toBeTruthy()
  })

  it('الضغط على كارت الفيديو بيفتح معاينة بمشغّل يوتيوب', () => {
    renderManager()
    fireEvent.click(screen.getByRole('button', { name: 'معاينة الدرس: درس الفيديو' }))
    expect(screen.getByRole('button', { name: 'تشغيل: درس الفيديو' })).toBeTruthy()
  })

  it('الضغط على كارت المقال بيفتح معاينة بنصه', () => {
    renderManager()
    fireEvent.click(screen.getByRole('button', { name: 'معاينة الدرس: درس المقال' }))
    expect(screen.getByText('فقرة أولى من المقال')).toBeTruthy()
    expect(screen.getByText('فقرة تانية من المقال')).toBeTruthy()
  })

  it('الضغط على كارت الـPDF بيفتح معاينة ببطاقة الملف', () => {
    renderManager()
    fireEvent.click(screen.getByRole('button', { name: 'معاينة الدرس: درس الملف' }))
    expect(screen.getByText('كتاب PDF')).toBeTruthy()
  })
})
