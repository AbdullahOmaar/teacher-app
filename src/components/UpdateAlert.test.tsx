import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { UpdateAlert } from './UpdateAlert'
import {
  markStaleClient,
  markUpdateFailed,
  resetStaleClientForTests,
} from '../lib/staleClient'

// ألرت التحديث (3A-903): يختبئ تماماً قبل رفع الإشارة، وبعدها ثابت
// بلا أي زر إغلاق، وضغط زره يشغّل إجراء التحديث القسري مرة واحدة.
// استثناء MR-D34 الوحيد: بعد فشل تحديث قسري موثّق يظهر مخرج المتابعة.
const { forceClientUpdate } = vi.hoisted(() => ({
  forceClientUpdate: vi.fn(async (): Promise<void> => {}),
}))
vi.mock('../lib/versionGuard', () => ({ forceClientUpdate }))

describe('UpdateAlert — ألرت التحديث الثابت', () => {
  beforeEach(() => {
    resetStaleClientForTests()
    forceClientUpdate.mockClear()
  })
  afterEach(() => {
    cleanup()
    resetStaleClientForTests()
  })

  it('لا يعرض شيئاً قبل كشف نسخة قديمة', () => {
    const { container } = render(<UpdateAlert />)
    expect(container).toBeEmptyDOMElement()
  })

  it('بعد رفع الإشارة: العنوان والنص والزر — وزر واحد فقط (لا إغلاق)', () => {
    render(<UpdateAlert />)
    act(() => markStaleClient())
    expect(screen.getByRole('alert')).toBeInTheDocument()
    expect(screen.getByText('فيه تحديث جديد للتطبيق')).toBeInTheDocument()
    expect(screen.getByText('حدّث دلوقتي عشان تكمل بأحدث نسخة')).toBeInTheDocument()
    const buttons = screen.getAllByRole('button')
    expect(buttons).toHaveLength(1)
    expect(buttons[0]).toHaveTextContent('تحديث التطبيق')
  })

  it('ضغط الزر يشغّل التحديث القسري ويعطّل الزر أثناءه', async () => {
    let release: () => void = () => {}
    forceClientUpdate.mockImplementationOnce(
      () =>
        new Promise<void>((resolve) => {
          release = resolve
        }),
    )
    render(<UpdateAlert />)
    act(() => markStaleClient())
    const button = screen.getByRole('button', { name: /تحديث التطبيق/ })
    fireEvent.click(button)
    expect(forceClientUpdate).toHaveBeenCalledTimes(1)
    expect(button).toBeDisabled()
    expect(button).toHaveTextContent('جارٍ التحديث…')
    await act(async () => {
      release()
    })
  })

  it('لا مخرج متابعة قبل أي فشل تحديث موثّق — حتى مع رفع الإشارة وحدها', () => {
    render(<UpdateAlert />)
    act(() => markStaleClient())
    expect(screen.queryByRole('button', { name: /المتابعة بهذه النسخة/ })).not.toBeInTheDocument()
  })

  it('بعد رفع «فشل التحديث»: يظهر زر «المتابعة بهذه النسخة» بجانب زر التحديث', () => {
    render(<UpdateAlert />)
    act(() => markStaleClient())
    act(() => markUpdateFailed())
    const buttons = screen.getAllByRole('button')
    expect(buttons).toHaveLength(2)
    expect(screen.getByRole('button', { name: /المتابعة بهذه النسخة/ })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /تحديث التطبيق/ })).toBeInTheDocument()
  })

  it('ضغط «المتابعة بهذه النسخة» يخفي الألرت لبقية الجلسة', () => {
    render(<UpdateAlert />)
    act(() => markStaleClient())
    act(() => markUpdateFailed())
    fireEvent.click(screen.getByRole('button', { name: /المتابعة بهذه النسخة/ }))
    expect(screen.queryByRole('alert')).not.toBeInTheDocument()
    // وحتى إعادة رفع الإشارتين لا تعيده داخل نفس الجلسة
    act(() => markStaleClient())
    expect(screen.queryByRole('alert')).not.toBeInTheDocument()
  })
})
