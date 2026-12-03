import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query'
import { useState } from 'react'
import { Settings2 } from 'lucide-react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { SettingsSubPage } from './SettingsSubPage'

// ============================================================================
// قشرة صفحات الإعدادات الفرعية — السحب للتحديث (إصلاح عيب مالك
// 2026-12-03): القشرة لم تكن تلفّ محتواها بآلية السحب أصلاً فبقيت
// كل صفحات الإعدادات بلا تحديث بالإيماءة. الاختبار يقود الإيماءة
// الحقيقية (لمس على الغلاف) ويثبت: (١) الإفلات فوق العتبة يعيد جلب
// استعلامات الصفحة، (٢) السحب دون العتبة لا يطلق شيئاً، (٣) حالة
// نموذج محلية غير محفوظة تبقى بعد التحديث (إبطال بلا إعادة تركيب).
// ============================================================================

// مؤشر دُفّي محايد في الاختبار: لا مرآة تفضيل ولا استعلام إعدادات
vi.mock('../../components/mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
}))

const fetchState = vi.hoisted(() => ({ count: 0 }))

/** مسبار: استعلام تحت بادئة الإعدادات + حقل نموذج محلي غير محفوظ */
function Probe() {
  const q = useQuery({
    queryKey: ['settings', 'teacher-settings', 't-1'],
    queryFn: async () => {
      fetchState.count += 1
      return `v${fetchState.count}`
    },
  })
  const [draft, setDraft] = useState('')
  return (
    <div>
      <span data-testid="probe-value">{q.data ?? '…'}</span>
      <input
        aria-label="مسودة محلية"
        value={draft}
        onChange={(e) => setDraft(e.target.value)}
      />
    </div>
  )
}

function renderShell() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <SettingsSubPage title="قسم تجريبي" icon={Settings2}>
        <Probe />
      </SettingsSubPage>
    </QueryClientProvider>,
  )
}

function touchEvent(type: 'touchstart' | 'touchmove' | 'touchend', x: number, y: number) {
  const event = new Event(type, { bubbles: true, cancelable: true })
  Object.defineProperty(event, 'touches', {
    value: type === 'touchend' ? [] : [{ clientX: x, clientY: y }],
  })
  return event
}

/** سحب من القمة: قفل اتجاه عمودي ثم تجاوز العتبة (إزاحة 220 ← سحب بصري 92 ≥ 64) */
function pullPastThreshold(node: Element) {
  fireEvent(node, touchEvent('touchstart', 100, 100))
  fireEvent(node, touchEvent('touchmove', 100, 140))
  fireEvent(node, touchEvent('touchmove', 100, 320))
  fireEvent(node, touchEvent('touchend', 100, 320))
}

/** سحب قصير دون العتبة (إزاحة 30 ← سحب بصري 15 < 64) */
function pullBelowThreshold(node: Element) {
  fireEvent(node, touchEvent('touchstart', 100, 100))
  fireEvent(node, touchEvent('touchmove', 100, 130))
  fireEvent(node, touchEvent('touchend', 100, 130))
}

afterEach(() => {
  cleanup()
  fetchState.count = 0
})

describe('SettingsSubPage — السحب للتحديث', () => {
  it('الإفلات فوق العتبة يعيد جلب استعلامات الصفحة', async () => {
    renderShell()
    expect(await screen.findByText('v1')).toBeInTheDocument()

    pullPastThreshold(screen.getByTestId('probe-value'))

    await waitFor(() => expect(screen.getByTestId('probe-value')).toHaveTextContent('v2'))
    expect(fetchState.count).toBe(2)
  })

  it('السحب دون العتبة لا يطلق أي تحديث', async () => {
    renderShell()
    expect(await screen.findByText('v1')).toBeInTheDocument()

    pullBelowThreshold(screen.getByTestId('probe-value'))

    // مهلة قصيرة لأي إطلاق خاطئ محتمل أن يظهر
    await new Promise((r) => setTimeout(r, 50))
    expect(fetchState.count).toBe(1)
    expect(screen.getByTestId('probe-value')).toHaveTextContent('v1')
  })

  it('حالة نموذج محلية غير محفوظة تبقى بعد التحديث', async () => {
    renderShell()
    expect(await screen.findByText('v1')).toBeInTheDocument()

    const input = screen.getByLabelText('مسودة محلية')
    fireEvent.change(input, { target: { value: 'مسودة غير محفوظة' } })
    expect(input).toHaveValue('مسودة غير محفوظة')

    pullPastThreshold(screen.getByTestId('probe-value'))

    await waitFor(() => expect(screen.getByTestId('probe-value')).toHaveTextContent('v2'))
    expect(screen.getByLabelText('مسودة محلية')).toHaveValue('مسودة غير محفوظة')
  })
})
