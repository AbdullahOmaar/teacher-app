import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { useState } from 'react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { HandleField, type HandleCheckState } from './HandleField'

// ===========================================================================
// حقل اسم المستخدم (MR-D42): الإدخال كما يُكتب — لا نزع صامت لأي حرف.
// القيمة المرئية في الحقل هي القيمة المفحوصة والمُدّعاة نفسها؛ أي حرف
// خارج [a-z0-9._] يبقى ظاهراً ويُرفَض محلياً برسالة عربية قبل أي نداء
// خادم، والتحويل الوحيد أثناء الكتابة هو تصغير الحروف (التخزين صغير
// بالتصميم).
// ===========================================================================

const api = vi.hoisted(() => ({
  checkHandleAvailability: vi.fn(),
}))

vi.mock('./api', () => ({
  checkHandleAvailability: api.checkHandleAvailability,
}))

function Harness({ onCheck }: { onCheck?: (s: HandleCheckState) => void }) {
  const [value, setValue] = useState('')
  return <HandleField value={value} onChange={setValue} onCheckChange={onCheck} />
}

function renderField() {
  const states: HandleCheckState[] = []
  render(<Harness onCheck={(s) => states.push(s)} />)
  const input = screen.getByPlaceholderText(
    t('auth.handlePlaceholder'),
  ) as HTMLInputElement
  return { input, states }
}

function type(input: HTMLInputElement, value: string) {
  fireEvent.change(input, { target: { value } })
}

/** تجاوز مهلة الإبطاء (400ms) + حسم وعد الفحص الخادمي */
async function settleCheck() {
  await act(async () => {
    vi.advanceTimersByTime(500)
  })
}

beforeEach(() => {
  vi.useFakeTimers()
  api.checkHandleAvailability.mockReset()
  api.checkHandleAvailability.mockImplementation(async (h: string) => ({
    available: true,
    reason: 'ok' as const,
    handle: h,
  }))
})

afterEach(() => {
  cleanup()
  vi.useRealTimers()
})

describe('HandleField — إدخال بلا نزع صامت (MR-D42)', () => {
  it('يبقي a_b.c كما كُتب حرفاً بحرف ويصير جاهزاً ويفحص القيمة نفسها خادمياً', async () => {
    const { input, states } = renderField()
    for (const v of ['a', 'a_', 'a_b', 'a_b.', 'a_b.c']) {
      type(input, v)
      expect(input.value).toBe(v)
    }
    await settleCheck()
    expect(api.checkHandleAvailability).toHaveBeenCalledTimes(1)
    expect(api.checkHandleAvailability).toHaveBeenCalledWith('a_b.c')
    expect(states.at(-1)).toEqual({ kind: 'ready', reason: 'ok' })
    expect(screen.getByText(t('auth.handleAvailable'))).toBeTruthy()
  })

  it('المسافة تبقى ظاهرة والحالة invalid برسالة عربية وبلا نداء خادم', async () => {
    const { input, states } = renderField()
    type(input, 'ah med')
    expect(input.value).toBe('ah med')
    expect(states.at(-1)).toEqual({ kind: 'invalid' })
    expect(screen.getByText(t('auth.handleInvalid'))).toBeTruthy()
    await settleCheck()
    expect(api.checkHandleAvailability).not.toHaveBeenCalled()
  })

  it('الشرطة تبقى ظاهرة والحالة invalid وبلا نداء خادم', async () => {
    const { input, states } = renderField()
    type(input, 'ah-med')
    expect(input.value).toBe('ah-med')
    expect(states.at(-1)).toEqual({ kind: 'invalid' })
    expect(screen.getByText(t('auth.handleInvalid'))).toBeTruthy()
    await settleCheck()
    expect(api.checkHandleAvailability).not.toHaveBeenCalled()
  })

  it('الحرف العربي يبقى ظاهراً والحالة invalid وبلا نداء خادم', async () => {
    const { input, states } = renderField()
    type(input, 'أحمد')
    expect(input.value).toBe('أحمد')
    expect(states.at(-1)).toEqual({ kind: 'invalid' })
    expect(screen.getByText(t('auth.handleInvalid'))).toBeTruthy()
    await settleCheck()
    expect(api.checkHandleAvailability).not.toHaveBeenCalled()
  })

  it('النقطتان المتتاليتان invalid وتبقيان ظاهرتين', async () => {
    const { input, states } = renderField()
    type(input, 'ah..med')
    expect(input.value).toBe('ah..med')
    expect(states.at(-1)).toEqual({ kind: 'invalid' })
    await settleCheck()
    expect(api.checkHandleAvailability).not.toHaveBeenCalled()
  })

  it('البداية/النهاية بنقطة أو شرطة سفلية invalid وتبقى ظاهرة', async () => {
    const { input, states } = renderField()
    for (const v of ['_ahmed', 'ahmed.', 'ahmed_']) {
      type(input, v)
      expect(input.value).toBe(v)
      expect(states.at(-1)).toEqual({ kind: 'invalid' })
    }
    await settleCheck()
    expect(api.checkHandleAvailability).not.toHaveBeenCalled()
  })

  it('الكلمة المحجوزة reserved برسالتها وبلا نداء خادم', async () => {
    const { input, states } = renderField()
    type(input, 'admin')
    expect(input.value).toBe('admin')
    expect(states.at(-1)).toEqual({ kind: 'reserved' })
    expect(screen.getByText(t('auth.handleReserved'))).toBeTruthy()
    await settleCheck()
    expect(api.checkHandleAvailability).not.toHaveBeenCalled()
  })

  it('المستخدم خادمياً taken برسالتها', async () => {
    api.checkHandleAvailability.mockImplementation(async (h: string) => ({
      available: false,
      reason: 'taken' as const,
      handle: h,
    }))
    const { input, states } = renderField()
    type(input, 'ahmed')
    await settleCheck()
    expect(api.checkHandleAvailability).toHaveBeenCalledWith('ahmed')
    expect(states.at(-1)).toEqual({ kind: 'taken' })
    expect(screen.getByText(t('auth.handleTaken'))).toBeTruthy()
  })

  it('الحروف الكبيرة تُصغَّر مرئياً ولا يُنزع منها أي حرف', async () => {
    const { input, states } = renderField()
    type(input, 'AhMed.Math')
    expect(input.value).toBe('ahmed.math')
    await settleCheck()
    expect(api.checkHandleAvailability).toHaveBeenCalledWith('ahmed.math')
    expect(states.at(-1)).toEqual({ kind: 'ready', reason: 'ok' })
  })
})
