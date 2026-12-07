import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter, useLocation } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { ActivationNotice } from './ActivationNotice'
import { t } from '../../i18n'

// MR-D122: شريط التفعيل يظهر فقط بحالة معروفة غير مفعّلة، ويحمل السبب
// وخطوة الدعم — فلا يقف حساب جديد على زر لا يعمل بلا إيضاح.

const activationState = vi.hoisted(() => ({
  current: { known: false, activated: false, guard: () => true } as {
    known: boolean
    activated: boolean
    guard: () => boolean
  },
}))

vi.mock('../../hooks/useActivationGate', () => ({
  useActivationGate: () => activationState.current,
}))

function LocationProbe() {
  const loc = useLocation()
  return <div data-testid="loc">{loc.pathname}</div>
}

function renderNotice() {
  return render(
    <MemoryRouter initialEntries={['/students']}>
      <ActivationNotice containerCls="max-w-[640px]" />
      <LocationProbe />
    </MemoryRouter>,
  )
}

describe('ActivationNotice — شريط الحساب غير المفعّل', () => {
  afterEach(() => {
    cleanup()
    activationState.current = { known: false, activated: false, guard: () => true }
  })

  it('لا يظهر قبل معرفة حالة التفعيل', () => {
    activationState.current = { known: false, activated: false, guard: () => true }
    renderNotice()
    expect(screen.queryByTestId('activation-notice')).toBeNull()
  })

  it('لا يظهر لحساب مفعّل', () => {
    activationState.current = { known: true, activated: true, guard: () => true }
    renderNotice()
    expect(screen.queryByTestId('activation-notice')).toBeNull()
  })

  it('يعرض السبب والخطوة التالية لحساب غير مفعّل', () => {
    activationState.current = { known: true, activated: false, guard: () => false }
    renderNotice()
    expect(screen.getByTestId('activation-notice')).toBeTruthy()
    expect(screen.getByText(t('shell.activation.title'))).toBeTruthy()
    expect(screen.getByText(t('shell.activation.body'))).toBeTruthy()
    expect(screen.getByRole('button', { name: t('shell.activation.cta') })).toBeTruthy()
  })

  it('زر الدعم ينقل لشاشة الدعم والملاحظات', () => {
    activationState.current = { known: true, activated: false, guard: () => false }
    renderNotice()
    fireEvent.click(screen.getByRole('button', { name: t('shell.activation.cta') }))
    expect(screen.getByTestId('loc').textContent).toBe('/feedback')
  })
})
