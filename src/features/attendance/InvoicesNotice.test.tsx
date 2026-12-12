import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'

import { InvoicesNotice, invoicesHrefForSession } from './InvoicesNotice'
import { t } from '../../i18n'

// ===========================================================================
// OS-2017: مسار تنفيذ التسوية من تنبيه «فواتير الشهر صادرة»
// ===========================================================================
describe('invoicesHrefForSession — فواتير شهر الحصة', () => {
  it('ياخد الشهر من تاريخ الحصة بأول يوم الشهر (نفس period_month)', () => {
    expect(invoicesHrefForSession('2026-11-05')).toBe('/invoices?month=2026-11-01')
    expect(invoicesHrefForSession('2026-12-31')).toBe('/invoices?month=2026-12-01')
    expect(invoicesHrefForSession('2027-01-01')).toBe('/invoices?month=2027-01-01')
  })
})

describe('InvoicesNotice — التنبيه وزر التنفيذ', () => {
  afterEach(() => {
    cleanup()
  })

  it('بيعرض نص التنبيه وزر «افتح فواتير الشهر»', () => {
    render(
      <InvoicesNotice
        sessionDate="2026-11-05"
        onDismiss={() => undefined}
        onOpenInvoices={() => undefined}
      />,
    )
    expect(screen.getByText(t('attendance.invoicesNotice'))).toBeTruthy()
    expect(
      screen.getByRole('button', { name: new RegExp(t('attendance.invoicesNoticeAction')) }),
    ).toBeTruthy()
  })

  it('ضغط الزر بينفّذ فتح الفواتير (مش الإغلاق)', () => {
    const onOpenInvoices = vi.fn()
    const onDismiss = vi.fn()
    render(
      <InvoicesNotice
        sessionDate="2026-11-05"
        onDismiss={onDismiss}
        onOpenInvoices={onOpenInvoices}
      />,
    )
    fireEvent.click(
      screen.getByRole('button', { name: new RegExp(t('attendance.invoicesNoticeAction')) }),
    )
    expect(onOpenInvoices.mock.calls.length).toBe(1)
    expect(onDismiss.mock.calls.length).toBe(0)
  })

  it('زر الإغلاق بيفضل شغال ومالوش علاقة بفتح الفواتير', () => {
    const onOpenInvoices = vi.fn()
    const onDismiss = vi.fn()
    render(
      <InvoicesNotice
        sessionDate="2026-11-05"
        onDismiss={onDismiss}
        onOpenInvoices={onOpenInvoices}
      />,
    )
    fireEvent.click(
      screen.getByRole('button', { name: t('attendance.invoicesNoticeCloseAria') }),
    )
    expect(onDismiss.mock.calls.length).toBe(1)
    expect(onOpenInvoices.mock.calls.length).toBe(0)
  })
})
