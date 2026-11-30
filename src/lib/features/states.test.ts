import { describe, expect, it } from 'vitest'
import {
  featureStateOf,
  isFeatureState,
  parseFeatureStates,
  resolveFeatureStates,
} from './states'

// حالات الفيتشرز الثلاثية (0100): تحليل حمولة الخادم + ترتيب الحسم
// (عالمي > استثناء > خطة > افتراضي working) — مرآة §8 من الهجرة.
describe('isFeatureState', () => {
  it('يقبل الحالات الثلاث فقط', () => {
    expect(isFeatureState('working')).toBe(true)
    expect(isFeatureState('plan_locked')).toBe(true)
    expect(isFeatureState('hidden')).toBe(true)
    expect(isFeatureState('off')).toBe(false)
    expect(isFeatureState(true)).toBe(false)
    expect(isFeatureState(null)).toBe(false)
  })
})

describe('parseFeatureStates', () => {
  it('يقرأ الحالات وخطط الفتح من حمولة كاملة', () => {
    const parsed = parseFeatureStates({
      states: { ai_assistant: 'hidden', analytics: 'plan_locked' },
      unlock_plans: { analytics: 'pro' },
    })
    expect(parsed.states.ai_assistant).toBe('hidden')
    expect(parsed.states.analytics).toBe('plan_locked')
    expect(parsed.states.students).toBe('working')
    expect(parsed.unlockPlans).toEqual({ analytics: 'pro' })
    expect(parsed.statesAvailable).toBe(true)
    expect(parsed.resolved).toBe(true)
  })

  it('يسقط القيم المشوّهة ويبقي السليم', () => {
    const parsed = parseFeatureStates({
      states: { ai_assistant: 'off', analytics: 7, students: 'hidden' },
      unlock_plans: { analytics: '', students: 42, money: 'center' },
    })
    expect(parsed.states.students).toBe('hidden')
    expect(parsed.states.ai_assistant).toBe('working')
    expect(parsed.states.analytics).toBe('working')
    expect(parsed.unlockPlans).toEqual({ money: 'center' })
  })

  it('حمولة غائبة أو ليست كائناً ترجع خريطة مكتملة شغالة بلا حقل حالات', () => {
    for (const input of [null, 'x']) {
      const parsed = parseFeatureStates(input)
      expect(parsed.states.students).toBe('working')
      expect(parsed.unlockPlans).toEqual({})
      expect(parsed.statesAvailable).toBe(false)
      expect(parsed.resolved).toBe(false)
    }
    const empty = parseFeatureStates({})
    expect(empty.states.students).toBe('working')
    expect(empty.unlockPlans).toEqual({})
    expect(empty.statesAvailable).toBe(false)
    expect(empty.resolved).toBe(true)
  })
})

describe('featureStateOf', () => {
  it('الافتراضي working لأي مفتاح غائب', () => {
    expect(featureStateOf({}, 'assistant')).toBe('working')
    expect(featureStateOf({ assistant: 'hidden' }, 'assistant')).toBe(
      'hidden',
    )
  })
})

describe('resolveFeatureStates — ترتيب الحسم', () => {
  const keys = ['assistant', 'students', 'analytics'] as const
  const base = {
    globalStates: {},
    planFeatures: {},
    featureOverrides: {},
    keys,
  }

  it('غياب كل الطبقات = working للجميع (صفر تغيير سلوك)', () => {
    expect(resolveFeatureStates(base)).toEqual({
      assistant: 'working',
      students: 'working',
      analytics: 'working',
    })
  })

  it('حالة الخطة تسري وحدها: إخفاء وقفل', () => {
    expect(
      resolveFeatureStates({
        ...base,
        planFeatures: { assistant: 'hidden', analytics: 'plan_locked' },
      }),
    ).toEqual({
      assistant: 'hidden',
      students: 'working',
      analytics: 'plan_locked',
    })
  })

  it('استثناء true يفتح ما أخفته الخطة، واستثناء false يقفل ما فتحته', () => {
    expect(
      resolveFeatureStates({
        ...base,
        planFeatures: { assistant: 'hidden', students: 'working' },
        featureOverrides: { assistant: true, students: false },
      }),
    ).toEqual({
      assistant: 'working',
      students: 'plan_locked',
      analytics: 'working',
    })
  })

  it('الحالة العالمية المخفية تهزم استثناء true', () => {
    expect(
      resolveFeatureStates({
        ...base,
        globalStates: { students: 'hidden' },
        planFeatures: { students: 'working' },
        featureOverrides: { students: true },
      }).students,
    ).toBe('hidden')
  })

  it('القفل العالمي يهزم استثناء true أيضاً', () => {
    expect(
      resolveFeatureStates({
        ...base,
        globalStates: { students: 'plan_locked' },
        featureOverrides: { students: true },
      }).students,
    ).toBe('plan_locked')
  })

  it('قيمة خطة مشوّهة تُتجاهل وترجع للافتراضي', () => {
    const resolved = resolveFeatureStates({
      ...base,
      planFeatures: {
        assistant: 'bogus' as never,
      },
    })
    expect(resolved.assistant).toBe('working')
  })
})
