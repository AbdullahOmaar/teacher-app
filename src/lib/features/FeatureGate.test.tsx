import { cleanup, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { EffectiveEntitlements } from '../../features/platform-admin/entitlements'
import { FeatureGate } from './FeatureGate'
import { PlanBadge } from './PlanBadge'

const flags = vi.hoisted(() => ({
  ent: null as EffectiveEntitlements | null,
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't1',
    role: 'owner',
  }),
}))

vi.mock('../../features/platform-admin/hooks', () => ({
  useEffectiveEntitlements: () => ({ data: flags.ent, isPending: false }),
}))

afterEach(() => {
  cleanup()
  flags.ent = null
})

/** حمولة استحقاقات بالحالات المطلوبة فقط — الباقي افتراضي */
function ent(states: Record<string, unknown>): EffectiveEntitlements {
  return {
    teacherId: 't1',
    planSlug: 'free',
    status: 'active',
    trialEndsAt: null,
    limits: {
      maxStudents: 50,
      maxMessagesMonth: 500,
      maxStorageMb: 500,
      maxTeamMembers: 1,
      maxAiMessagesMonth: 100,
    },
    features: {},
    settings: {},
    verification: { required: false, channels: [] },
    confirmation: { required: false, channel: null },
    overridesApplied: [],
    states,
  } as EffectiveEntitlements
}

function renderGate() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter>
        <FeatureGate feature="invoices">
          <div>محتوى الفواتير الفعلي</div>
        </FeatureGate>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('حارس الفيتشر FeatureGate (0100)', () => {
  it('شغالة: المحتوى يُرسم كما هو بلا صفحة قفل', () => {
    flags.ent = ent({ invoices: 'working' })
    renderGate()
    expect(screen.getByText('محتوى الفواتير الفعلي')).toBeTruthy()
    expect(screen.queryByText(/للترقية تواصل/)).toBeNull()
  })

  it('مقفولة بباقة معلومة: صفحة قفل مصممة باسم الفيتشر وباقته وسطر الترقية', () => {
    flags.ent = ent({ invoices: { state: 'plan_locked', plan: 'pro' } })
    renderGate()
    expect(screen.queryByText('محتوى الفواتير الفعلي')).toBeNull()
    expect(screen.getByText('الفواتير')).toBeTruthy()
    expect(
      screen.getByText(/الميزة دي من مزايا باقة احترافي/),
    ).toBeTruthy()
    expect(screen.getByText(/للترقية تواصل مع إدارة المنصة/)).toBeTruthy()
    const badge = document.querySelector('[data-plan-badge]')
    expect(badge?.textContent).toContain('احترافي')
    expect(
      document
        .querySelector('[data-feature-lock]')
        ?.getAttribute('data-feature-lock'),
    ).toBe('invoices')
  })

  it('مقفولة بلا باقة مسمّاة: شرح عام وشارة «باقة أعلى» — لا طريق مسدود', () => {
    flags.ent = ent({ invoices: 'plan_locked' })
    renderGate()
    expect(screen.queryByText('محتوى الفواتير الفعلي')).toBeNull()
    expect(screen.getByText(/مش ضمن مزايا باقتك الحالية/)).toBeTruthy()
    const badge = document.querySelector('[data-plan-badge]')
    expect(badge?.textContent).toContain('باقة أعلى')
    expect(screen.getByText('الرجوع للرئيسية')).toBeTruthy()
  })

  it('مخفية: المحتوى غائب والمسار يهبط على 404 المصممة داخل القشرة', async () => {
    flags.ent = ent({ invoices: 'hidden' })
    renderGate()
    expect(screen.queryByText('محتوى الفواتير الفعلي')).toBeNull()
    expect(await screen.findByText('الصفحة دي مش في الدفتر')).toBeTruthy()
  })

  it('قبل حلّ الحمولة: المحتوى يُرسم كما هو (صفر تغيير سلوك)', () => {
    flags.ent = null
    renderGate()
    expect(screen.getByText('محتوى الفواتير الفعلي')).toBeTruthy()
  })
})

describe('شارة الباقة PlanBadge (0100)', () => {
  it('باسم الباقة عند معرفتها، و«باقة أعلى» عند غيابها', () => {
    const { unmount } = render(<PlanBadge plan="pro" />)
    expect(screen.getByText('احترافي')).toBeTruthy()
    unmount()
    render(<PlanBadge />)
    expect(screen.getByText('باقة أعلى')).toBeTruthy()
  })
})
