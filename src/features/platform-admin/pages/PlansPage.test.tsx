import { cleanup, fireEvent, render, screen, within } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { PlansPage } from './PlansPage'
import type { PlanDefinition } from '../plans'

// ============================================================================
// صفحة «الخطط والفيتشرز» (0100 — مسار ب): محرّر الحالات الثلاثية لكل
// باقة (التحكّم يرسل الحمولة الصحيحة لـ RPC الكتالوج، والافتراضي لا
// يُرسل)، والسبب الإلزامي حارس الحفظ، والحالات العامة فروقها بس،
// وغياب 0100 = «قريباً» المصممة لا خطأ خام.
// ============================================================================

const setPlanFeaturesMutate = vi.hoisted(() => vi.fn())
const setPlanLimitsMutate = vi.hoisted(() => vi.fn())
const setFeatureStateMutateAsync = vi.hoisted(() =>
  vi.fn(async () => undefined),
)
const hooksState = vi.hoisted(() => ({
  plansData: null as PlanDefinition[] | null,
  statesData: [] as unknown[] | null,
}))

function mutationStub(mutate: ReturnType<typeof vi.fn>) {
  return { mutate, isPending: false, isError: false, reset: vi.fn() }
}
function queryStub(data: unknown) {
  return { data, isPending: false, isError: false, refetch: vi.fn() }
}

vi.mock('../hooks', () => ({
  usePlans: () => queryStub(hooksState.plansData),
  useFeatureStatesAdmin: () => queryStub(hooksState.statesData),
  useSetPlanFeatures: () => mutationStub(setPlanFeaturesMutate),
  useSetPlanLimits: () => mutationStub(setPlanLimitsMutate),
  useSetFeatureState: () => ({
    ...mutationStub(vi.fn()),
    mutateAsync: setFeatureStateMutateAsync,
  }),
}))

const EMPTY_LIMITS = {
  maxStudents: null,
  maxMessagesMonth: null,
  maxStorageMb: null,
  maxTeamMembers: null,
  maxAiMessagesMonth: null,
}

function plan(partial: Partial<PlanDefinition>): PlanDefinition {
  return {
    slug: 'free',
    name: 'مجاني',
    isPilot: false,
    isActive: true,
    sortOrder: 0,
    limits: { ...EMPTY_LIMITS, maxStudents: 50 },
    features: {},
    subscribers: 12,
    ...partial,
  }
}

function cardOf(heading: RegExp): HTMLElement {
  const el = screen.getByRole('heading', { name: heading }).parentElement
  if (!el) throw new Error('card not found')
  return el
}

function setState(
  scope: HTMLElement,
  featureLabel: string,
  stateLabel: string,
) {
  const group = within(scope).getByRole('group', { name: featureLabel })
  fireEvent.click(within(group).getByRole('button', { name: stateLabel }))
}

function typeReason(scope: HTMLElement, reason: string) {
  fireEvent.change(within(scope).getByLabelText('السبب (إلزامي)'), {
    target: { value: reason },
  })
}

beforeEach(() => {
  setPlanFeaturesMutate.mockClear()
  setPlanLimitsMutate.mockClear()
  setFeatureStateMutateAsync.mockClear()
  hooksState.plansData = [
    plan({}),
    plan({
      slug: 'pro',
      name: 'احترافي',
      features: { ai_assistant: 'plan_locked' },
      subscribers: 3,
    }),
  ]
  hooksState.statesData = []
})

afterEach(() => {
  cleanup()
})

describe('PlansPage — كتالوج الخطط', () => {
  it('غياب 0100 (بيانات null) = «قريباً» مصممة بلا أي محرّر', () => {
    hooksState.plansData = null
    hooksState.statesData = null
    render(<PlansPage />)
    expect(screen.getAllByText('قريباً').length).toBeGreaterThan(0)
    expect(screen.queryByRole('button', { name: 'حفظ حالات الفيتشرز' })).toBeNull()
  })

  it('حفظ حالات الباقة يرسل غير الافتراضي بس مع السبب', () => {
    render(<PlansPage />)
    const card = cardOf(/حالات الفيتشرز في الباقة/)
    setState(card, 'المساعد الذكي', 'مخفية')
    typeReason(card, 'إطلاق تدريجي')
    fireEvent.click(
      within(card).getByRole('button', { name: 'حفظ حالات الفيتشرز' }),
    )
    expect(setPlanFeaturesMutate).toHaveBeenCalledWith(
      {
        planSlug: 'free',
        features: { ai_assistant: 'hidden' },
        reason: 'إطلاق تدريجي',
      },
      expect.anything(),
    )
  })

  it('السبب الفاضي يمنع الحفظ ويظهر خطأ السبب المصمم', () => {
    render(<PlansPage />)
    const card = cardOf(/حالات الفيتشرز في الباقة/)
    setState(card, 'الدرجات والتقييمات', 'مقفولة بالباقة')
    fireEvent.click(
      within(card).getByRole('button', { name: 'حفظ حالات الفيتشرز' }),
    )
    expect(setPlanFeaturesMutate).not.toHaveBeenCalled()
    expect(
      within(card).getByText('السبب إلزامي — التعديل بلا سبب لا يُحفظ.'),
    ).toBeTruthy()
  })

  it('تبديل الباقة يعرض حالاتها المحفوظة (المساعد مقفول في برو)', () => {
    render(<PlansPage />)
    fireEvent.click(screen.getByRole('button', { name: 'احترافي' }))
    const card = cardOf(/حالات الفيتشرز في الباقة/)
    const group = within(card).getByRole('group', { name: 'المساعد الذكي' })
    expect(
      within(group)
        .getByRole('button', { name: 'مقفولة بالباقة' })
        .getAttribute('aria-pressed'),
    ).toBe('true')
  })

  it('حفظ الحدود يرسل القيم بمفاتيح العميل والفاضي = بلا حد', () => {
    render(<PlansPage />)
    const card = cardOf(/حدود الباقة/)
    fireEvent.change(within(card).getByLabelText('حد الطلاب'), {
      target: { value: '80' },
    })
    typeReason(card, 'رفع سقف المجاني')
    fireEvent.click(within(card).getByRole('button', { name: 'حفظ الحدود' }))
    expect(setPlanLimitsMutate).toHaveBeenCalledWith(
      {
        planSlug: 'free',
        limits: { ...EMPTY_LIMITS, maxStudents: 80 },
        reason: 'رفع سقف المجاني',
      },
      expect.anything(),
    )
  })
})

describe('PlansPage — الحالات العامة', () => {
  it('الحفظ يرسل الفروق بس — نداء موثّق لكل مفتاح متغيّر', async () => {
    render(<PlansPage />)
    const heading = screen.getByRole('heading', {
      name: 'حالات الفيتشرز العامة',
    })
    const section = heading.closest('section')
    if (!section) throw new Error('section not found')
    setState(section, 'الدرجات والتقييمات', 'مقفولة بالباقة')
    setState(section, 'التصدير', 'مخفية')
    typeReason(section, 'ضبط إطلاق')
    fireEvent.click(
      within(section).getByRole('button', { name: 'حفظ الحالات العامة' }),
    )
    // النداءات متسلسلة (mutateAsync) — ننتظر اكتمال الحلقة
    await vi.waitFor(() => {
      expect(setFeatureStateMutateAsync).toHaveBeenCalledTimes(2)
    })
    expect(setFeatureStateMutateAsync).toHaveBeenCalledWith({
      featureKey: 'grades',
      state: 'plan_locked',
      reason: 'ضبط إطلاق',
    })
    expect(setFeatureStateMutateAsync).toHaveBeenCalledWith({
      featureKey: 'export',
      state: 'hidden',
      reason: 'ضبط إطلاق',
    })
  })
})
