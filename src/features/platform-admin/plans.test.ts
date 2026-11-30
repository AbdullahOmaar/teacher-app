import { describe, expect, it } from 'vitest'
import {
  PAGE_FEATURE_KEYS,
  buildPlanFeaturesPayload,
  buildPlanLimitsPayload,
  diffFeatureStates,
  featureStateDraft,
  globalFeatureStateDraft,
  parseGlobalFeatureState,
  parsePlanDefinition,
  parsePlanFeatures,
  resolvePlanFeatureState,
  type FeatureStateDraft,
} from './plans'

/**
 * اختبارات كتالوج الخطط وحالات الفيتشرز (0100 — مسار ب): عقد طبقة
 * بيانات صفحة «الخطط والفيتشرز» — المحلّلات الآمنة لخريطة الحالات
 * الثلاثية، وبنّاءات الحمولة (الافتراضي لا يُرسل؛ الحدود بمفاتيح
 * القاعدة)، وفروق الحالات العالمية التي تُرسل عند الحفظ.
 */

describe('parsePlanFeatures — حالات ثلاثية آمنة', () => {
  it('يبقي القيم الصحيحة للمفاتيح المعروفة بس', () => {
    expect(
      parsePlanFeatures({
        ai_assistant: 'hidden',
        grades: 'plan_locked',
        home: 'working',
      }),
    ).toEqual({ ai_assistant: 'hidden', grades: 'plan_locked', home: 'working' })
  })

  it('يتجاهل المفاتيح المجهولة والقيم غير الثلاثية والمنطقية القديمة', () => {
    expect(
      parsePlanFeatures({
        not_a_feature: 'hidden',
        ai_assistant: true,
        grades: 'off',
        money: 1,
      }),
    ).toEqual({})
  })

  it('حمولة غائبة/مشوّهة تسقط لخريطة فارغة بلا كسر', () => {
    expect(parsePlanFeatures(null)).toEqual({})
    expect(parsePlanFeatures('x')).toEqual({})
    expect(parsePlanFeatures(undefined)).toEqual({})
  })
})

describe('المسودة والحسم المحلي', () => {
  it('غياب المفتاح = working في الحسم وفي المسودة الكاملة', () => {
    expect(resolvePlanFeatureState({}, 'ai_assistant')).toBe('working')
    expect(resolvePlanFeatureState({ ai_assistant: 'hidden' }, 'ai_assistant')).toBe(
      'hidden',
    )
    const draft = featureStateDraft({ money: 'plan_locked' })
    expect(Object.keys(draft)).toHaveLength(PAGE_FEATURE_KEYS.length)
    expect(draft.money).toBe('plan_locked')
    expect(draft.home).toBe('working')
  })

  it('مسودة الحالات العالمية من الصفوف الصريحة — الغياب working', () => {
    const draft = globalFeatureStateDraft([
      { featureKey: 'ai_assistant', state: 'hidden', reason: 'إطلاق', updatedAt: '' },
      { featureKey: 'export', state: 'plan_locked', reason: '', updatedAt: '' },
    ])
    expect(draft.ai_assistant).toBe('hidden')
    expect(draft.export).toBe('plan_locked')
    expect(draft.grades).toBe('working')
  })
})

describe('buildPlanFeaturesPayload — الافتراضي لا يُرسل', () => {
  it('يرسل المفاتيح غير الشغالة بس', () => {
    const draft = featureStateDraft({
      ai_assistant: 'hidden',
      grades: 'plan_locked',
    })
    expect(buildPlanFeaturesPayload(draft)).toEqual({
      ai_assistant: 'hidden',
      grades: 'plan_locked',
    })
  })

  it('مسودة كلها شغالة ترسل خريطة فارغة (لا افتراضيات للخطة)', () => {
    expect(buildPlanFeaturesPayload(featureStateDraft({}))).toEqual({})
  })
})

describe('buildPlanLimitsPayload — مفاتيح القاعدة كما هي', () => {
  it('يحوّل حدود العميل لمفاتيح snake_case بقيمها و null = بلا حد', () => {
    expect(
      buildPlanLimitsPayload({
        maxStudents: 50,
        maxMessagesMonth: null,
        maxStorageMb: 500,
        maxTeamMembers: 3,
        maxAiMessagesMonth: null,
      }),
    ).toEqual({
      max_students: 50,
      max_messages_month: null,
      max_storage_mb: 500,
      max_team_members: 3,
      max_ai_messages_month: null,
    })
  })
})

describe('diffFeatureStates — ما تغيّر فعلاً بس', () => {
  it('يرجع المفاتيح المختلفة بحالتها الجديدة بترتيب السجل', () => {
    const saved = featureStateDraft({})
    const draft: FeatureStateDraft = {
      ...saved,
      money: 'hidden',
      ai_assistant: 'plan_locked',
    }
    expect(diffFeatureStates(saved, draft)).toEqual([
      { featureKey: 'money', state: 'hidden' },
      { featureKey: 'ai_assistant', state: 'plan_locked' },
    ])
  })

  it('بلا فروق = قائمة فارغة (حفظ معطّل في الواجهة)', () => {
    const draft = featureStateDraft({ grades: 'hidden' })
    expect(diffFeatureStates(draft, draft)).toEqual([])
  })
})

describe('parsePlanDefinition — صف خطة خام', () => {
  it('يحوّل الصف الكامل بحالاته وحدوده وعدد مشتركيه', () => {
    const out = parsePlanDefinition(
      {
        slug: 'pro',
        name: 'احترافي',
        limits: { max_students: 200, max_storage_mb: 1024 },
        features: { ai_assistant: 'plan_locked', bogus: 'hidden' },
        is_pilot: false,
        is_active: true,
        sort_order: 3,
      },
      17,
    )
    expect(out).toEqual({
      slug: 'pro',
      name: 'احترافي',
      isPilot: false,
      isActive: true,
      sortOrder: 3,
      limits: {
        maxStudents: 200,
        maxMessagesMonth: null,
        maxStorageMb: 1024,
        maxTeamMembers: null,
        maxAiMessagesMonth: null,
      },
      features: { ai_assistant: 'plan_locked' },
      subscribers: 17,
    })
  })

  it('صف بلا سلاج = null؛ واسم غائب يسقط للسلاج', () => {
    expect(parsePlanDefinition({ name: 'x' }, null)).toBeNull()
    expect(parsePlanDefinition(null, null)).toBeNull()
    expect(parsePlanDefinition({ slug: 'free' }, null)?.name).toBe('free')
  })
})

describe('parseGlobalFeatureState — صف حالة عالمية خام', () => {
  it('يحوّل الصف الصحيح', () => {
    expect(
      parseGlobalFeatureState({
        feature_key: 'ai_assistant',
        state: 'hidden',
        reason: 'إطلاق تدريجي',
        updated_at: '2026-11-30T00:00:00Z',
      }),
    ).toEqual({
      featureKey: 'ai_assistant',
      state: 'hidden',
      reason: 'إطلاق تدريجي',
      updatedAt: '2026-11-30T00:00:00Z',
    })
  })

  it('مفتاح مجهول أو حالة مشوّهة = null', () => {
    expect(
      parseGlobalFeatureState({ feature_key: 'nope', state: 'hidden' }),
    ).toBeNull()
    expect(
      parseGlobalFeatureState({ feature_key: 'ai_assistant', state: 'off' }),
    ).toBeNull()
    expect(parseGlobalFeatureState(null)).toBeNull()
  })
})
