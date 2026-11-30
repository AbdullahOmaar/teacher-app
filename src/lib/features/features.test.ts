import { describe, expect, it } from 'vitest'
import type { EffectiveEntitlements } from '../../features/platform-admin/entitlements'
import {
  FEATURE_LIST,
  FEATURE_REGISTRY,
  PAGE_FEATURE_KEYS,
  featureKeyForNavKey,
  featureKeyForPath,
  isPageFeatureKey,
} from './registry'
import { parseFeatureStates } from './states'

/** حمولة استحقاقات صالحة بالحد الأدنى — الحقول غير ذات الصلة ثابتة */
function ent(extra: Record<string, unknown> = {}): EffectiveEntitlements {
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
    ...extra,
  } as EffectiveEntitlements
}

describe('سجل الفيتشرز (0100)', () => {
  it('يعلن 25 مفتاحاً فريداً بالضبط — قائمة الخطة بلا زيادة ولا نقص', () => {
    expect(PAGE_FEATURE_KEYS).toHaveLength(25)
    expect(new Set(PAGE_FEATURE_KEYS).size).toBe(25)
    expect(FEATURE_LIST).toHaveLength(25)
  })

  it('يعيد استخدام مفاتيح القدرات القائمة ولا يسكّ بدائل لها', () => {
    // قاعدة «مفتاح واحد لكل سطح»: الصفحة الشخصية والفريق والمساعد
    // مفاتيحها هي مفاتيح القدرة نفسها في FEATURE_KEYS
    expect(PAGE_FEATURE_KEYS).toContain('personal_page')
    expect(PAGE_FEATURE_KEYS).toContain('team_accounts')
    expect(PAGE_FEATURE_KEYS).toContain('ai_assistant')
    expect(PAGE_FEATURE_KEYS).not.toContain('assistant')
    expect(PAGE_FEATURE_KEYS).not.toContain('team')
    expect(isPageFeatureKey('personal_page')).toBe(true)
    expect(isPageFeatureKey('assistant')).toBe(false)
  })

  it('كل تعريف له مسارات وتسمية، والرئيسية وحدها غير قابلة للقفل', () => {
    for (const def of FEATURE_LIST) {
      expect(def.paths.length).toBeGreaterThan(0)
      expect(def.labelKey.length).toBeGreaterThan(0)
      expect(FEATURE_REGISTRY[def.key]).toBe(def)
    }
    expect(FEATURE_REGISTRY.home.lockable).toBe(false)
    expect(FEATURE_REGISTRY.money.lockable).toBe(true)
  })

  it('يربط مفاتيح التنقّل بمفاتيح الفيتشرز ويترك الإعدادات بلا حارس', () => {
    expect(featureKeyForNavKey('assistant')).toBe('ai_assistant')
    expect(featureKeyForNavKey('students')).toBe('students')
    expect(featureKeyForNavKey('portal-links')).toBe('portal_links')
    expect(featureKeyForNavKey('settings')).toBeNull()
    expect(featureKeyForNavKey('more')).toBeNull()
    expect(featureKeyForNavKey('nope')).toBeNull()
  })

  it('يحسم مفتاح الفيتشر من المسار بأطول بادئة، والعام خارج الحارس', () => {
    expect(featureKeyForPath('/')).toBe('home')
    expect(featureKeyForPath('/students/123')).toBe('students')
    expect(featureKeyForPath('/assessments/9')).toBe('grades')
    expect(featureKeyForPath('/settings/team')).toBe('team_accounts')
    expect(featureKeyForPath('/settings/whatsapp')).toBe('whatsapp_settings')
    expect(featureKeyForPath('/settings/booking-link')).toBe('booking_page')
    expect(featureKeyForPath('/settings')).toBeNull()
    expect(featureKeyForPath('/more')).toBeNull()
    // المسارات العامة ليست محروسة من العميل إطلاقاً
    expect(featureKeyForPath('/t/slug')).toBeNull()
    expect(featureKeyForPath('/book')).toBeNull()
    expect(featureKeyForPath('/unknown-path')).toBeNull()
  })
})

describe('محوّل حالات الفيتشرز parseFeatureStates (0100)', () => {
  it('غياب الحمولة: كل شيء شغالة ولا حقل حالات', () => {
    const r = parseFeatureStates(null)
    expect(r.statesAvailable).toBe(false)
    expect(r.unlockPlans).toEqual({})
    for (const def of FEATURE_LIST) {
      expect(r.states[def.key]).toBe('working')
    }
    expect(parseFeatureStates(undefined).states.home).toBe('working')
  })

  it('قبل 0100: يشتق الصفحة الشخصية فقط من قيمتها الفعّالة القائمة', () => {
    const on = parseFeatureStates(ent({ features: { personal_page: true } }))
    expect(on.states.personal_page).toBe('working')
    expect(on.statesAvailable).toBe(false)
    const off = parseFeatureStates(ent({ features: {} }))
    expect(off.states.personal_page).toBe('plan_locked')
    // وباقي الفيتشرز شغالة — صفر تغيير سلوك قبل المصفوفة
    expect(off.states.money).toBe('working')
    expect(off.states.ai_assistant).toBe('working')
  })

  it('حقل states بصيغة السلسلة: يطبَّق حرفياً والباقي شغالة', () => {
    const r = parseFeatureStates(
      ent({ states: { ai_assistant: 'hidden', money: 'plan_locked' } }),
    )
    expect(r.statesAvailable).toBe(true)
    expect(r.states.ai_assistant).toBe('hidden')
    expect(r.states.money).toBe('plan_locked')
    expect(r.states.students).toBe('working')
    expect(r.unlockPlans).toEqual({})
  })

  it('حقل states بصيغة الكائن: يحمل باقة الفتح مع الحالة', () => {
    const r = parseFeatureStates(
      ent({ states: { money: { state: 'plan_locked', plan: 'pro' } } }),
    )
    expect(r.states.money).toBe('plan_locked')
    expect(r.unlockPlans).toEqual({ money: 'pro' })
  })

  it('قيم فاسدة أو مفاتيح مجهولة تُهمل بأمان إلى «شغالة»', () => {
    const r = parseFeatureStates(
      ent({ states: { money: 'bogus', groups: 42, nope: 'hidden' } }),
    )
    expect(r.statesAvailable).toBe(true)
    expect(r.states.money).toBe('working')
    expect(r.states.groups).toBe('working')
    expect(Object.keys(r.states)).toHaveLength(25)
  })

  it('حقل states مشوّه الشكل يسقط إلى اشتقاق ما قبل 0100', () => {
    const r = parseFeatureStates(ent({ states: 'x', features: {} }))
    expect(r.statesAvailable).toBe(false)
    expect(r.states.personal_page).toBe('plan_locked')
    const r2 = parseFeatureStates(ent({ states: [], features: {} }))
    expect(r2.statesAvailable).toBe(false)
  })

  it('الحالة المحسومة تصل المستهلك كما هي من الحقل مباشرة', () => {
    expect(
      parseFeatureStates(ent({ states: { export: 'hidden' } })).states.export,
    ).toBe('hidden')
    expect(parseFeatureStates(null).resolved).toBe(false)
    expect(parseFeatureStates(ent({})).resolved).toBe(true)
  })

  it('حقل unlock_plans الشقيق: يقرأ باقة الفتح للشارة وصفحة القفل', () => {
    const r = parseFeatureStates(
      ent({
        states: { money: 'plan_locked' },
        unlock_plans: { money: 'pro' },
      }),
    )
    expect(r.states.money).toBe('plan_locked')
    expect(r.unlockPlans).toEqual({ money: 'pro' })
    expect(r.statesAvailable).toBe(true)
  })

  it('الشقيق unlock_plans يغلب صيغة الكائن {state, plan} عند التعارض', () => {
    const r = parseFeatureStates(
      ent({
        states: { money: { state: 'plan_locked', plan: 'basic' } },
        unlock_plans: { money: 'pro' },
      }),
    )
    expect(r.states.money).toBe('plan_locked')
    expect(r.unlockPlans).toEqual({ money: 'pro' })
  })
})
