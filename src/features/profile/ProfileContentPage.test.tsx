import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { TeacherProfileContentRow } from '../../types/database'
import { ContentManager } from './ProfileContentPage'

// بطاقة المحتوى في الإدارة (عيب مالك 2026-12-03 — إصلاح مرحلي لحد
// موك أب إعادة التصميم): الرابط الخارجي يظهر كنص قابل للفتح/النسخ
// جوه جسم الكارت نفسه — كان محبوساً في حقل ورقة التعديل بس.

const PLAYLIST_URL =
  'https://www.youtube.com/playlist?list=PLZHQObOWTQDNU6R1_67000Dx_ZCJB-3pi'
const COURSE_URL = 'https://www.youtube.com/watch?v=CGdC5eZprW4'

function row(
  partial: Partial<TeacherProfileContentRow> & { id: string; title: string },
): TeacherProfileContentRow {
  return {
    teacher_id: 't-1',
    kind: 'course',
    description: null,
    body: null,
    external_url: null,
    is_published: true,
    sort_order: 0,
    created_at: '2026-12-01T00:00:00Z',
    updated_at: '2026-12-01T00:00:00Z',
    ...partial,
  } as TeacherProfileContentRow
}

const rows: TeacherProfileContentRow[] = [
  row({ id: 'c-1', kind: 'course', title: 'كورس الفيزياء', external_url: COURSE_URL }),
  row({ id: 'p-1', kind: 'playlist', title: 'قائمة الشبكات العصبية', external_url: PLAYLIST_URL }),
  row({ id: 'a-1', kind: 'article', title: 'مقال النحو', external_url: null }),
]

vi.mock('./hooks', () => ({
  useMyContent: () => ({
    data: rows,
    isPending: false,
    isError: false,
    error: null,
    refetch: async () => {},
  }),
  useCreateContent: () => ({ mutate: () => {}, isPending: false }),
  useUpdateContent: () => ({ mutate: () => {}, isPending: false }),
  useDeleteContent: () => ({ mutate: () => {}, isPending: false }),
}))

vi.mock('./api', () => ({
  isProfileSchemaMissing: () => false,
  uploadBookPdf: async () => 'https://example.com/uploaded.pdf',
  validateBookPdfFile: () => null,
  validateContentInput: () => null,
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => () => {},
}))

afterEach(() => cleanup())

describe('ContentManager — الرابط ظاهر في جسم الكارت', () => {
  it('كورس وقائمة تشغيل: الرابط نص مرئي قابل للفتح بنفس قيمته', () => {
    render(<ContentManager teacherId="t-1" />)

    const courseLink = screen.getByRole('link', { name: COURSE_URL })
    expect(courseLink).toHaveAttribute('href', COURSE_URL)
    expect(courseLink).toHaveAttribute('target', '_blank')

    const playlistLink = screen.getByRole('link', { name: PLAYLIST_URL })
    expect(playlistLink).toHaveAttribute('href', PLAYLIST_URL)
    expect(playlistLink).toHaveAttribute('target', '_blank')
  })

  it('مقال (بلا رابط خارجي): لا سطر رابط في كارتها', () => {
    render(<ContentManager teacherId="t-1" />)
    expect(screen.getByText('مقال النحو')).toBeInTheDocument()
    // رابطان فقط في الصفحة كلها: الكورس والقائمة
    expect(screen.getAllByRole('link')).toHaveLength(2)
  })
})
