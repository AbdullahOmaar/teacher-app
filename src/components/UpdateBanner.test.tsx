import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { UpdateBanner } from './UpdateBanner'
import {
  markUpdateAvailable,
  resetUpdateAvailableForTests,
} from '../lib/updateAvailable'
import { markStaleClient, resetStaleClientForTests } from '../lib/staleClient'
import {
  registerDirtyForm,
  resetDirtyFormsForTests,
} from '../lib/dirtyForms'

// شريط «نسخة جديدة جاهزة» (التحديث الذاتي — أمر المالك 2026-12-01):
// يختبئ قبل كشف نسخة أحدث، وبعدها يعرض «حدّث الآن» و«لاحقًا»؛
// التأجيل يخفيه لجلسة الصفحة (والتحديث يتطبق عند أول فتح بارد)،
// وضغطة التحديث فوق نموذج معدّل تتحول لتأكيد صريح أولًا، وإن
// ظهر ألرت «عميل قديم» الأقوى يختفي الشريط تمامًا.
const { forceClientUpdate } = vi.hoisted(() => ({
  forceClientUpdate: vi.fn(async (): Promise<void> => {}),
}))
vi.mock('../lib/versionGuard', () => ({ forceClientUpdate }))

describe('UpdateBanner — شريط النسخة الجديدة الجاهزة', () => {
  beforeEach(() => {
    resetUpdateAvailableForTests()
    resetStaleClientForTests()
    resetDirtyFormsForTests()
    forceClientUpdate.mockClear()
  })
  afterEach(() => {
    cleanup()
    resetUpdateAvailableForTests()
    resetStaleClientForTests()
    resetDirtyFormsForTests()
  })

  it('لا يعرض شيئاً قبل كشف نسخة أحدث', () => {
    const { container } = render(<UpdateBanner />)
    expect(container).toBeEmptyDOMElement()
  })

  it('بعد رفع الإشارة: العنوان والنص وزرا «حدّث الآن» و«لاحقًا»', () => {
    render(<UpdateBanner />)
    act(() => markUpdateAvailable())
    expect(screen.getByText('في نسخة جديدة جاهزة')).toBeInTheDocument()
    expect(
      screen.getByText('حدّث عشان تكمل بأحدث نسخة — جلستك وبياناتك محفوظة'),
    ).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /حدّث الآن/ })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /لاحقًا/ })).toBeInTheDocument()
  })

  it('ضغط «لاحقًا» يخفي الشريط لبقية الجلسة حتى مع إعادة الرفع', () => {
    render(<UpdateBanner />)
    act(() => markUpdateAvailable())
    fireEvent.click(screen.getByRole('button', { name: /لاحقًا/ }))
    expect(screen.queryByText('في نسخة جديدة جاهزة')).not.toBeInTheDocument()
    act(() => markUpdateAvailable())
    expect(screen.queryByText('في نسخة جديدة جاهزة')).not.toBeInTheDocument()
  })

  it('ضغط «حدّث الآن» (بلا نماذج معدّلة) يشغّل التحديث القسري ويعطّل الزر أثناءه', async () => {
    let release: () => void = () => {}
    forceClientUpdate.mockImplementationOnce(
      () =>
        new Promise<void>((resolve) => {
          release = resolve
        }),
    )
    render(<UpdateBanner />)
    act(() => markUpdateAvailable())
    const button = screen.getByRole('button', { name: /حدّث الآن/ })
    fireEvent.click(button)
    expect(forceClientUpdate).toHaveBeenCalledTimes(1)
    expect(button).toBeDisabled()
    expect(button).toHaveTextContent('جارٍ التحديث…')
    await act(async () => {
      release()
    })
  })

  it('فوق نموذج معدّل: الضغطة الأولى تأكيد صريح بلا تحديث، والثانية «حدّث على أي حال» تنفّذ', () => {
    registerDirtyForm('sheet-1')
    render(<UpdateBanner />)
    act(() => markUpdateAvailable())
    fireEvent.click(screen.getByRole('button', { name: /حدّث الآن/ }))
    expect(forceClientUpdate).not.toHaveBeenCalled()
    expect(screen.getByText('عندك تعديلات لم تُحفظ')).toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: /حدّث على أي حال/ }))
    expect(forceClientUpdate).toHaveBeenCalledTimes(1)
  })

  it('إن ظهر ألرت «عميل قديم» الأقوى يختفي الشريط', () => {
    render(<UpdateBanner />)
    act(() => markUpdateAvailable())
    expect(screen.getByText('في نسخة جديدة جاهزة')).toBeInTheDocument()
    act(() => markStaleClient())
    expect(screen.queryByText('في نسخة جديدة جاهزة')).not.toBeInTheDocument()
  })
})
