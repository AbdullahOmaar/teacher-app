import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { FeedbackSection } from './FeedbackSection'

// ============================================================================
// قسم الملاحظات المشترك (3A-955): نفس المكوّن في صفحة /feedback
// المستقلة وفي صفحة «الدعم والملاحظات» المدمجة — الإرسال من أي
// مستخدم، والقائمة وحالاتها للمالك فقط.
// ============================================================================

const submitCalls = vi.hoisted(() => ({ calls: [] as unknown[] }))
const statusCalls = vi.hoisted(() => ({ calls: [] as unknown[] }))
const toastFn = vi.hoisted(() => vi.fn())
const listState = vi.hoisted(() => ({
  data: [] as {
    id: string
    kind: string
    status: string
    body: string
    created_at: string
    author_user_id: string
  }[],
  isPending: false,
  error: null as unknown,
}))

vi.mock('./hooks', () => ({
  FEEDBACK: 'feedback',
  useFeedbackList: () => listState,
  useSubmitFeedback: () => ({
    isPending: false,
    mutate: (input: unknown, opts?: { onSuccess?: () => void; onError?: () => void }) => {
      submitCalls.calls.push(input)
      opts?.onSuccess?.()
    },
  }),
  useSetFeedbackStatus: () => ({
    isPending: false,
    variables: undefined,
    mutate: (input: unknown, opts?: { onError?: () => void }) => {
      statusCalls.calls.push(input)
      void opts
    },
  }),
}))

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({ user: { id: 'u-1', email: 'teacher@example.com' } }),
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => toastFn,
}))

vi.mock('../../lib/invalidate', () => ({
  invalidatePrefixes: vi.fn(async () => undefined),
}))

function renderSection(isOwner: boolean) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter>
        <FeedbackSection teacherId="c-1" isOwner={isOwner} />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

/**
 * القسم بيبدأ مقفولاً ككارت إجراء (ملاحظة المالك 2026-12-13: «القسمين
 * يكونوا شكل حلو مش فيلد») — الضغط على الكارت يفتح الفورم.
 */
function openComposer() {
  fireEvent.click(screen.getByRole('button', { name: 'اكتب ملاحظة جديدة' }))
}

afterEach(() => {
  cleanup()
  // حالة فتح المربّع محفوظة للجلسة — تُمسح بين الاختبارات
  sessionStorage.clear()
  submitCalls.calls = []
  statusCalls.calls = []
  toastFn.mockClear()
  listState.data = []
  listState.isPending = false
  listState.error = null
})

const ROW = {
  id: 'f-1',
  kind: 'suggestion',
  status: 'new',
  body: 'اقتراح: زر تصدير في صفحة الطلاب',
  created_at: '2026-11-28T10:00:00Z',
  author_user_id: 'u-1',
}

describe('FeedbackSection — قناة الملاحظات المشتركة (3A-955)', () => {
  it('owner sees the compose card + their feedback list with statuses', () => {
    listState.data = [ROW]
    renderSection(true)
    openComposer()

    expect(screen.getByText('اكتب ملاحظة جديدة')).toBeInTheDocument()
    expect(screen.getByText('ملاحظات الحساب')).toBeInTheDocument()
    expect(screen.getByText(ROW.body)).toBeInTheDocument()
    // «اقتراح» مرتين بوعي: شريحة النوع في بطاقة الإرسال + وسام النوع في صف القائمة
    expect(screen.getAllByText('اقتراح')).toHaveLength(2)
    expect(screen.getByText('جديدة')).toBeInTheDocument()
  })

  it('sending calls submit with kind + body and clears the field', () => {
    renderSection(true)
    openComposer()
    fireEvent.change(screen.getByPlaceholderText('اكتب ملاحظتك هنا…'), {
      target: { value: 'ملاحظة تجريبية' },
    })
    fireEvent.click(screen.getByText('إرسال الملاحظة'))
    expect(submitCalls.calls).toEqual([{ kind: 'suggestion', body: 'ملاحظة تجريبية' }])
    // بعد الإرسال الفورم بيتقفل ويرجع كارت الإجراء (ملاحظة المالك 2026-12-13)
    expect(screen.queryByPlaceholderText('اكتب ملاحظتك هنا…')).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'اكتب ملاحظة جديدة' })).toBeInTheDocument()
    openComposer()
    expect(screen.getByPlaceholderText('اكتب ملاحظتك هنا…')).toHaveValue('')
  })

  it('sending an empty body shows the required error and does not submit', () => {
    renderSection(true)
    openComposer()
    fireEvent.click(screen.getByText('إرسال الملاحظة'))
    expect(submitCalls.calls).toHaveLength(0)
    expect(screen.getByText('اكتب نص الملاحظة الأول.')).toBeInTheDocument()
  })

  it('assistant sees the compose card only — no list, with the owner-only note', () => {
    listState.data = [ROW]
    renderSection(false)
    openComposer()

    expect(screen.getByText('اكتب ملاحظة جديدة')).toBeInTheDocument()
    expect(screen.queryByText('ملاحظات الحساب')).not.toBeInTheDocument()
    expect(screen.queryByText(ROW.body)).not.toBeInTheDocument()
    expect(screen.getByText('قائمة ملاحظات الحساب يراها مالك السنتر فقط — ملاحظتك أنت اتبعتت ووصلت.')).toBeInTheDocument()
  })
})
