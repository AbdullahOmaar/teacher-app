import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { ProfileManageShell } from './ManageShell'

// ============================================================================
// قشرة إدارة الصفحة الشخصية — السحب للتحديث (إصلاح عيب مالك
// 2026-12-03): القشرة لم تكن تلفّ محتواها بآلية السحب أصلاً فبقيت
// شاشات «صفحتي» الأربع بلا تحديث بالإيماءة. الاختبار يقود الإيماءة
// الحقيقية ويثبت أن الإفلات فوق العتبة يعيد جلب قراءات الشاشات
// (بادئة profile) واستحقاق القشرة نفسه (بادئة platform-admin).
// ============================================================================

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: { id: 't-1', display_name: 'مدرس تجريبي' },
    role: 'owner',
    permissions: {},
  }),
}))

vi.mock('../platform-admin/hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../platform-admin/hooks')>()
  return {
    ...actual,
    useEffectiveEntitlements: () => ({ data: undefined, isPending: true }),
  }
})

// مؤشر دُفّي محايد في الاختبار: لا مرآة تفضيل ولا استعلام إعدادات
vi.mock('../../../components/mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
}))

const fetchState = vi.hoisted(() => ({ profile: 0, admin: 0 }))

/** مسبار بقراءتين: بيانات الصفحة (profile) + استحقاق القشرة (platform-admin) */
function Probe() {
  const profileQ = useQuery({
    queryKey: ['profile', 'mine', 't-1'],
    queryFn: async () => {
      fetchState.profile += 1
      return `p${fetchState.profile}`
    },
  })
  const adminQ = useQuery({
    queryKey: ['platform-admin', 'entitlements', 't-1'],
    queryFn: async () => {
      fetchState.admin += 1
      return `a${fetchState.admin}`
    },
  })
  return (
    <div>
      <span data-testid="probe-profile">{profileQ.data ?? '…'}</span>
      <span data-testid="probe-admin">{adminQ.data ?? '…'}</span>
    </div>
  )
}

function renderShell() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/profile-page']}>
        <ProfileManageShell>{() => <Probe />}</ProfileManageShell>
      </MemoryRouter>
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

/** سحب من القمة فوق عتبة الإطلاق (إزاحة 220 ← سحب بصري 92 ≥ 64) */
function pullPastThreshold(node: Element) {
  fireEvent(node, touchEvent('touchstart', 100, 100))
  fireEvent(node, touchEvent('touchmove', 100, 140))
  fireEvent(node, touchEvent('touchmove', 100, 320))
  fireEvent(node, touchEvent('touchend', 100, 320))
}

afterEach(() => {
  cleanup()
  fetchState.profile = 0
  fetchState.admin = 0
})

describe('ProfileManageShell — السحب للتحديث', () => {
  it('الإفلات فوق العتبة يعيد جلب قراءات الصفحة واستحقاق القشرة', async () => {
    renderShell()
    expect(await screen.findByText('p1')).toBeInTheDocument()
    expect(await screen.findByText('a1')).toBeInTheDocument()

    pullPastThreshold(screen.getByTestId('probe-profile'))

    await waitFor(() => expect(screen.getByTestId('probe-profile')).toHaveTextContent('p2'))
    await waitFor(() => expect(screen.getByTestId('probe-admin')).toHaveTextContent('a2'))
    expect(fetchState.profile).toBe(2)
    expect(fetchState.admin).toBe(2)
  })
})
