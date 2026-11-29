import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../../i18n'
import type { SessionWithGroup } from '../api'
import { SessionPickerCard } from './SessionPickerCard'

/**
 * زر إعادة المحاولة في حالة خطأ المنتقي (MR-D57): فشل عابر في سلسلة
 * (مجموعات ← توليد ← حصص اليوم) كان يترك بطاقة اختيار الحصة عند رسالة
 * خطأ بلا أي مخرج غير إعادة تحميل الصفحة. العقد الجديد: مع onRetry
 * يظهر زر «إعادة المحاولة» ويستدعيه؛ وبدونه يبقى السلوك القديم حرفياً
 * (رسالة فقط)؛ وحالة الفراغ المصممة لا تحمل زراً.
 */

function renderPicker(overrides: {
  error?: Error | null
  onRetry?: () => void
  daySessions?: SessionWithGroup[]
}) {
  // حالة الفراغ تعرض الماسكوت — وضوؤه يقرأ المدرس الحالي عبر react-query
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter>
        <SessionPickerCard
        date="2026-11-29"
        dateInputRef={{ current: null }}
        onOpenDatePicker={() => undefined}
        onDateChange={() => undefined}
        paramMissing={false}
        pending={false}
        error={overrides.error ?? null}
        onRetry={overrides.onRetry}
        groupsEmpty={false}
        daySessions={overrides.daySessions ?? []}
        selected={null}
        onPickSession={() => undefined}
        done={0}
        total={0}
        pct={0}
        rowsReady={false}
        cancelled={false}
        onToggleSessionStatus={() => undefined}
        statusPending={false}
        />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('SessionPickerCard — زر إعادة المحاولة عند خطأ السلسلة (MR-D57)', () => {
  afterEach(() => {
    cleanup()
  })

  it('مع onRetry: الزر ظاهر والضغط عليه يستدعيه مرة واحدة', () => {
    const onRetry = vi.fn()
    renderPicker({ error: new Error('انقطع الرد في المنتصف'), onRetry })

    expect(screen.getByText('انقطع الرد في المنتصف')).toBeTruthy()
    fireEvent.click(screen.getByRole('button', { name: t('common.retry') }))
    expect(onRetry.mock.calls.length).toBe(1)
  })

  it('بلا onRetry: رسالة الخطأ فقط وبلا زر (التوافق الخلفي)', () => {
    renderPicker({ error: new Error('انقطع الرد في المنتصف') })

    expect(screen.getByText('انقطع الرد في المنتصف')).toBeTruthy()
    expect(screen.queryByRole('button', { name: t('common.retry') })).toBeNull()
  })

  it('بلا خطأ: حالة الفراغ المصممة تظهر وبلا زر إعادة', () => {
    renderPicker({ error: null, onRetry: vi.fn() })

    expect(screen.getByText(t('attendance.noSessionsTitle'))).toBeTruthy()
    expect(screen.queryByRole('button', { name: t('common.retry') })).toBeNull()
  })
})
