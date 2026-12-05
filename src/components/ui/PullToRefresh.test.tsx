import { cleanup, fireEvent, render, waitFor } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { PullToRefresh } from './PullToRefresh'

// ============================================================================
// عقد سكرول السحب للتحديث (MR-D83 — بلاغ مالك حي 2026-12-03 21:40:
// صفحة تفاصيل المجموعة لا تُمرَّر على موبايله وقائمة طلابها لا تتحرك):
// مستمع touchmove على غلاف الصفحة كان مسجّلاً { passive: false } — وهو
// التسجيل غير السلبي الوحيد في التطبيق — فعلى أجهزة أندرويد الضعيفة
// يعلّق المتصفح تمرير الإيماءة حتى يردّ الخيط الرئيسي على كل حركة،
// وتموت إيماءة السكرول على الأسطح الثقيلة. العقد المُقفَل هنا:
// (١) مستمع touchmove ‏passive دائماً، (٢) لا حركة لمس تُمنع
// (defaultPrevented) أبداً — لا في سحب منخرط ولا في تمرير عادي،
// (٣) سلوك التحديث نفسه بلا تغيير: الإفلات فوق العتبة يُطلق onRefresh
// مرة واحدة ودونها لا شيء. منع تحديث المتصفح الأصلي مسؤولية
// overscroll-behavior-y:none على html (index.css) لا إلغاء الحركة.
// ============================================================================

// مؤشر دُفّي محايد في الاختبار: لا مرآة تفضيل ولا استعلام إعدادات
vi.mock('../mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
}))

function touchEvent(type: 'touchstart' | 'touchmove' | 'touchend', x: number, y: number) {
  const event = new Event(type, { bubbles: true, cancelable: true })
  Object.defineProperty(event, 'touches', {
    value: type === 'touchend' ? [] : [{ clientX: x, clientY: y }],
  })
  return event
}

function renderPtr(onRefresh: () => Promise<unknown>) {
  const utils = render(
    <PullToRefresh onRefresh={onRefresh}>
      <div>محتوى الصفحة</div>
    </PullToRefresh>,
  )
  // الغلاف: أول عنصر في الحاوية (عليه تُربَط مستمعات اللمس)
  const wrap = utils.container.firstElementChild as Element
  return { ...utils, wrap }
}

/** سحب منخرط من القمة فوق العتبة (إزاحة 220 ← سحب بصري 92 ≥ 64) */
function pullPastThreshold(node: Element) {
  const moves = [
    touchEvent('touchmove', 100, 140),
    touchEvent('touchmove', 100, 320),
  ]
  fireEvent(node, touchEvent('touchstart', 100, 100))
  for (const m of moves) fireEvent(node, m)
  fireEvent(node, touchEvent('touchend', 100, 320))
  return moves
}

/** تمرير عادي لأعلى (إصبع يصعد ليرى ما تحت) — ليس سحب تحديث أصلاً */
function scrollUpGesture(node: Element) {
  const moves = [
    touchEvent('touchmove', 100, 560),
    touchEvent('touchmove', 100, 300),
  ]
  fireEvent(node, touchEvent('touchstart', 100, 620))
  for (const m of moves) fireEvent(node, m)
  fireEvent(node, touchEvent('touchend', 100, 300))
  return moves
}

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

describe('PullToRefresh — عقد السكرول (MR-D83)', () => {
  it('مستمع touchmove مسجّل passive — المؤلّف يملك التمرير دائماً', () => {
    const spy = vi.spyOn(EventTarget.prototype, 'addEventListener')
    renderPtr(() => Promise.resolve())
    const touchmoveCalls = spy.mock.calls.filter((c) => c[0] === 'touchmove')
    expect(touchmoveCalls.length).toBeGreaterThan(0)
    for (const call of touchmoveCalls) {
      const options = call[2] as AddEventListenerOptions | boolean | undefined
      const passive = typeof options === 'object' && options !== null ? options.passive : undefined
      expect(passive).toBe(true)
    }
  })

  it('لا حركة لمس تُمنع أبداً — لا في سحب منخرط ولا في تمرير عادي', () => {
    const { wrap } = renderPtr(() => Promise.resolve())
    for (const m of pullPastThreshold(wrap)) expect(m.defaultPrevented).toBe(false)
    for (const m of scrollUpGesture(wrap)) expect(m.defaultPrevented).toBe(false)
  })

  it('السلوك محفوظ: الإفلات فوق العتبة يُطلق onRefresh مرة واحدة', async () => {
    const onRefresh = vi.fn(() => Promise.resolve())
    const { wrap } = renderPtr(onRefresh)
    pullPastThreshold(wrap)
    await waitFor(() => expect(onRefresh).toHaveBeenCalledTimes(1))
  })

  it('السلوك محفوظ: سحب دون العتبة لا يُطلق شيئاً', async () => {
    const onRefresh = vi.fn(() => Promise.resolve())
    const { wrap } = renderPtr(onRefresh)
    fireEvent(wrap, touchEvent('touchstart', 100, 100))
    fireEvent(wrap, touchEvent('touchmove', 100, 130))
    fireEvent(wrap, touchEvent('touchend', 100, 130))
    await new Promise((r) => setTimeout(r, 50))
    expect(onRefresh).not.toHaveBeenCalled()
  })
})
