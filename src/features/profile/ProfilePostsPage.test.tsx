import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { PostsManager } from './ProfilePostsPage'

// ============================================================================
// إدارة المنشورات (PostsManager): أفعال البطاقة أيقونات صغيرة في ركنها
// العلوي (نمط فيسبوك — أمر مالك 2026-11-30) بنفس الوظائف والمعالجات
// والتأكيدات حرفياً — العرض فقط هو ما تغيّر.
// ============================================================================

const posts = [
  {
    id: 'p-1',
    teacher_id: 'c-1',
    title: 'إعلان مهم',
    body: 'نص الإعلان المنشور.',
    is_published: true,
    sort_order: 0,
    created_at: '2026-11-25T10:00:00Z',
    updated_at: '2026-11-25T10:00:00Z',
  },
  {
    id: 'p-2',
    teacher_id: 'c-1',
    title: 'مسودة قادمة',
    body: 'نص المسودة.',
    is_published: false,
    sort_order: 1,
    created_at: '2026-11-26T10:00:00Z',
    updated_at: '2026-11-26T10:00:00Z',
  },
]

const h = vi.hoisted(() => ({
  updateCalls: [] as unknown[],
  deleteCalls: [] as unknown[],
}))

vi.mock('./hooks', () => ({
  useMyPosts: () => ({
    data: posts,
    isPending: false,
    isError: false,
    error: null,
    refetch: () => {},
  }),
  useCreatePost: () => ({ mutate: () => {}, isPending: false }),
  useUpdatePost: () => ({
    mutate: (input: unknown) => {
      h.updateCalls.push(input)
    },
    isPending: false,
  }),
  useDeletePost: () => ({
    mutate: (id: unknown) => {
      h.deleteCalls.push(id)
    },
    isPending: false,
  }),
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => () => {},
}))

afterEach(() => {
  cleanup()
  h.updateCalls = []
  h.deleteCalls = []
})

describe('PostsManager — بطاقة المنشور بنمط فيسبوك', () => {
  it('الأفعال الثلاثة أيقونات في ركن البطاقة العلوي بأسماء ميسّرة — وبلا صف أزرار سفلي', () => {
    render(<PostsManager teacherId="c-1" />)

    // أيقونة لكل فعل ولكل منشور، باسمها العربي نفسه (aria-label)
    expect(screen.getAllByRole('button', { name: 'تعديل' })).toHaveLength(2)
    expect(screen.getAllByRole('button', { name: 'حذف' })).toHaveLength(2)
    // المنشور المنشور فعلُه «إلغاء النشر» والمسودة فعلُها «نشر»
    expect(screen.getAllByRole('button', { name: 'إلغاء النشر' })).toHaveLength(1)
    expect(screen.getAllByRole('button', { name: 'نشر' })).toHaveLength(1)
    // أيقونات فقط: لا نص ظاهراً داخل أي زر فعل
    for (const name of ['تعديل', 'إلغاء النشر', 'نشر', 'حذف']) {
      for (const btn of screen.getAllByRole('button', { name })) {
        expect(btn.textContent).toBe('')
      }
    }
    // الأفعال في رأس البطاقة (تسبق نص المنشور في ترتيب المستند)، ونص
    // المنشور هو آخر عنصر في بطاقته — لا صف أزرار أسفله
    const body = screen.getByText('نص الإعلان المنشور.')
    const firstEdit = screen.getAllByRole('button', { name: 'تعديل' })[0]
    expect(firstEdit.compareDocumentPosition(body) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
    expect(body.parentElement?.lastElementChild).toBe(body)
  })

  it('أيقونة التعديل تفتح شيت التحرير بقيم المنشور نفسه', () => {
    render(<PostsManager teacherId="c-1" />)

    fireEvent.click(screen.getAllByRole('button', { name: 'تعديل' })[0])
    expect(screen.getByText('تعديل المنشور')).toBeInTheDocument()
    expect(screen.getByDisplayValue('إعلان مهم')).toBeInTheDocument()
    expect(screen.getByDisplayValue('نص الإعلان المنشور.')).toBeInTheDocument()
  })

  it('أيقونتا النشر/إلغاء النشر تقلبان حالة النشر بنفس حمولة التحديث', () => {
    render(<PostsManager teacherId="c-1" />)

    fireEvent.click(screen.getByRole('button', { name: 'إلغاء النشر' }))
    expect(h.updateCalls).toHaveLength(1)
    expect(h.updateCalls[0]).toEqual({
      id: 'p-1',
      data: { title: 'إعلان مهم', body: 'نص الإعلان المنشور.', isPublished: false },
    })

    fireEvent.click(screen.getByRole('button', { name: 'نشر' }))
    expect(h.updateCalls).toHaveLength(2)
    expect(h.updateCalls[1]).toEqual({
      id: 'p-2',
      data: { title: 'مسودة قادمة', body: 'نص المسودة.', isPublished: true },
    })
  })

  it('أيقونة الحذف تفتح تأكيد الخطر بعنوان المنشور — لا حذف مباشر', () => {
    render(<PostsManager teacherId="c-1" />)

    fireEvent.click(screen.getAllByRole('button', { name: 'حذف' })[0])
    expect(screen.getByText('حذف المنشور؟')).toBeInTheDocument()
    expect(h.deleteCalls).toHaveLength(0)
  })
})
