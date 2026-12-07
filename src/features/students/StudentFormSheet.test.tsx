import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { StudentFormSheet } from './StudentFormSheet'

// MR-D116: ضغطتان في نفس اللحظة على «حفظ» لا تنشئان طالبين — الحارس
// المرجعي (inFlightRef) يمنع الثانية قبل أي كتابة، وتوكن التكرار في
// مسار الـ API يوحّدهما في نداء واحد لو وصلتا معاً.

const mocks = vi.hoisted(() => ({
  create: vi.fn(async (_arg?: { requestToken?: string }) => ({ id: 's1' })),
  update: vi.fn(async () => ({ id: 's1' })),
  upsertEnrollment: vi.fn(async () => ({})),
  deleteEnrollment: vi.fn(async () => ({})),
}))

vi.mock('./hooks', () => ({
  useCreateStudentWithEnrollments: () => ({ mutateAsync: mocks.create }),
  useUpdateStudent: () => ({ mutateAsync: mocks.update }),
  useUpsertEnrollment: () => ({ mutateAsync: mocks.upsertEnrollment }),
  useDeleteEnrollment: () => ({ mutateAsync: mocks.deleteEnrollment }),
}))

function renderForm() {
  return render(
    <StudentFormSheet
      onClose={() => {}}
      teacherId="t1"
      groups={[]}
      initial={null}
      initialEnrollments={[]}
    />,
  )
}

describe('StudentFormSheet — حارس الضغطة المزدوجة (MR-D116)', () => {
  afterEach(() => {
    cleanup()
    vi.clearAllMocks()
  })

  it('ضغطتان متزامنتان تنشئان طالباً واحداً فقط', async () => {
    renderForm()
    const nameInput = screen.getByLabelText(/الاسم/) as HTMLInputElement
    fireEvent.change(nameInput, { target: { value: 'TEST-D116' } })
    const save = screen.getByRole('button', { name: /حفظ/ })
    // ضغطتان في نفس الـtick — داخل act واحد، فلا يعيد React العرض
    // (ولا يعطّل الزر) بين الضغطتين. ده بالظبط سيناريو الدبل كليك.
    await act(async () => {
      save.dispatchEvent(new MouseEvent('click', { bubbles: true }))
      save.dispatchEvent(new MouseEvent('click', { bubbles: true }))
    })
    await act(async () => {
      await Promise.resolve()
    })
    expect(mocks.create).toHaveBeenCalledTimes(1)
  })

  it('الضغطة الأولى تمرّر توكن تكرار ثابتاً لنفس الفتح', async () => {
    renderForm()
    const nameInput = screen.getByLabelText(/الاسم/) as HTMLInputElement
    fireEvent.change(nameInput, { target: { value: 'TEST-D116' } })
    fireEvent.click(screen.getByRole('button', { name: /حفظ/ }))
    await Promise.resolve()
    await Promise.resolve()
    const arg = mocks.create.mock.calls[0]?.[0]
    expect(typeof arg?.requestToken).toBe('string')
    expect((arg?.requestToken ?? '').length).toBeGreaterThan(8)
  })
})
