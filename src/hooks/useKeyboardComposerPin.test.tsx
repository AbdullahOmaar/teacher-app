import { cleanup, render } from '@testing-library/react'
import { useRef } from 'react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { useKeyboardComposerPin } from './useKeyboardComposerPin'

// بيئة visualViewport وهمية قابلة للتحريك: حدثا resize/scroll على
// EventTarget حقيقي، والقيم (height/offsetTop) حقول قابلة للضبط.
class FakeViewport extends EventTarget {
  height = 844
  offsetTop = 0
}

let vv: FakeViewport

function Probe() {
  const ref = useRef<HTMLDivElement | null>(null)
  useKeyboardComposerPin(ref)
  return <div ref={ref} data-testid="composer" />
}

const tick = () => new Promise((r) => setTimeout(r, 0))

function setInnerHeight(h: number) {
  Object.defineProperty(window, 'innerHeight', { value: h, configurable: true })
}

beforeEach(() => {
  vv = new FakeViewport()
  Object.defineProperty(window, 'visualViewport', { value: vv, configurable: true })
  setInnerHeight(844)
  // rAF عبر microtask: الاستدعاء الفوري المتزامن يكسر علم الجدولة
  // في الخطاف (الإسناد يتم قبل تشغيل apply في المتصفح الحقيقي)
  vi.stubGlobal('requestAnimationFrame', (cb: FrameRequestCallback) => {
    queueMicrotask(() => cb(0))
    return 1
  })
  vi.stubGlobal('cancelAnimationFrame', () => {})
  vi.stubGlobal('matchMedia', (q: string) => ({
    matches: q.includes('max-width'),
    media: q,
    addEventListener: () => {},
    removeEventListener: () => {},
  }))
})

afterEach(() => {
  cleanup()
  vi.unstubAllGlobals()
})

describe('useKeyboardComposerPin (MR-D74)', () => {
  it('keyboard closed: no inline bottom is written', () => {
    const { getByTestId } = render(<Probe />)
    expect(getByTestId('composer').style.bottom).toBe('')
  })

  it('browser-chrome noise below the engage threshold does not move the composer', async () => {
    const { getByTestId } = render(<Probe />)
    vv.height = 844 - 100 // 100px مخفي — تحت عتبة الاشتباك 120
    vv.dispatchEvent(new Event('resize'))
    await tick()
    expect(getByTestId('composer').style.bottom).toBe('')
  })

  it('keyboard open: bottom follows the hidden strip exactly, including browser pan', async () => {
    const { getByTestId } = render(<Probe />)
    vv.height = 500 // 344px مخفي = ارتفاع اللوحة
    vv.dispatchEvent(new Event('resize'))
    await tick()
    expect(getByTestId('composer').style.bottom).toBe('344px')
    // المتصفح أزاح العرض 30px لإظهار الحقل: الشريط المخفي ينقص بنفس القدر
    vv.offsetTop = 30
    vv.dispatchEvent(new Event('scroll'))
    await tick()
    expect(getByTestId('composer').style.bottom).toBe('314px')
  })

  it('hysteresis: an engaged composer stays engaged until the strip nearly vanishes', async () => {
    const { getByTestId } = render(<Probe />)
    vv.height = 500
    vv.dispatchEvent(new Event('resize'))
    await tick()
    expect(getByTestId('composer').style.bottom).toBe('344px')
    vv.height = 844 - 80 // 80px — فوق عتبة الفكّ 40، يبقى مشتبكًا بلا رفرفة
    vv.dispatchEvent(new Event('resize'))
    await tick()
    expect(getByTestId('composer').style.bottom).toBe('80px')
    vv.height = 844 - 20 // 20px — تحت عتبة الفكّ: تُمسح الإزاحة
    vv.dispatchEvent(new Event('resize'))
    await tick()
    expect(getByTestId('composer').style.bottom).toBe('')
  })
})
