import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { SummaryBar } from './SummaryBar'
import { t } from '../../../i18n'

// ===========================================================================
// OS-2016: زر «تسجيل انصراف الكل» — تأكيد بخطوتين قبل تنبيهات «غادر»
// ===========================================================================
function renderBar(props: Partial<Parameters<typeof SummaryBar>[0]> = {}) {
  const onMarkAllLeft = vi.fn()
  render(
    <SummaryBar
      barRef={{ current: null }}
      barH={0}
      statusCounts={{ p: 3, a: 0, l: 0, m: 0, none: 0 }}
      cancelled={false}
      anyNotPresent={false}
      syncing={false}
      onScanOpen={() => undefined}
      onMarkAllPresent={() => undefined}
      anyNotLeft
      markingAllLeft={false}
      onMarkAllLeft={onMarkAllLeft}
      {...props}
    />,
  )
  return { onMarkAllLeft }
}

describe('SummaryBar — الانصراف الجماعي (OS-2016)', () => {
  afterEach(() => {
    cleanup()
  })

  it('أول ضغطة تُسلّح فقط ولا تنفّذ', () => {
    const { onMarkAllLeft } = renderBar()
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('attendance.markAllLeft')) }))
    expect(onMarkAllLeft.mock.calls.length).toBe(0)
    expect(screen.getByText(t('attendance.markAllLeftConfirm'))).toBeTruthy()
  })

  it('الضغطة التانية تنفّذ الانصراف الجماعي', () => {
    const { onMarkAllLeft } = renderBar()
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('attendance.markAllLeft')) }))
    fireEvent.click(screen.getByText(t('attendance.markAllLeftConfirm')))
    expect(onMarkAllLeft.mock.calls.length).toBe(1)
  })

  it('مفيش حاضر لسه منصرفش ⇒ الزر مش موجود', () => {
    renderBar({ anyNotLeft: false })
    expect(screen.queryByText(t('attendance.markAllLeft'))).toBeNull()
  })
})
