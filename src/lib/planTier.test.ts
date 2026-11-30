import { describe, expect, it } from 'vitest'
import { planTierAvatarSrc, planTierBadgeSrc, planTierFor } from './planTier'

// ===========================================================================
// ربط الباقات بمستويات دوفي (تجربة مالك 2026-11-30): الربط الافتراضي
// المعلن — سنتر ← جولد، برو ← برو، والباقي مجاني — وبلا مصدر باقة
// لا مستوى إطلاقاً (لا شارة ولا صورة افتراضية تُخترع).
// ===========================================================================

describe('planTier — ربط الباقة بالمستوى', () => {
  it('center (أعلى باقة مدفوعة) ← جولد', () => {
    expect(planTierFor('center')).toBe('gold')
  })

  it('pro ← برو', () => {
    expect(planTierFor('pro')).toBe('pro')
  })

  it('أي باقة أخرى (free/basic/trial/pilot/مجهولة) ← مجاني', () => {
    for (const slug of ['free', 'basic', 'trial', 'pilot', 'whatever']) {
      expect(planTierFor(slug), slug).toBe('free')
    }
  })

  it('بلا مفتاح باقة (null/undefined/فارغ) ← لا مستوى', () => {
    expect(planTierFor(null)).toBeNull()
    expect(planTierFor(undefined)).toBeNull()
    expect(planTierFor('')).toBeNull()
  })
})

describe('planTier — أصول المستوى', () => {
  it('شارة الجولد = شارة دوفي الذهبية', () => {
    expect(planTierBadgeSrc('gold')).toContain('doffy-gold-badge')
  })

  it('شارة البرو = شارة دوفي البرو', () => {
    expect(planTierBadgeSrc('pro')).toContain('doffy-pro-badge')
  })

  it('المجاني بلا شارة مصغّرة', () => {
    expect(planTierBadgeSrc('free')).toBeNull()
  })

  it('الصورة الافتراضية: جولد وبرو بصورتيهما', () => {
    expect(planTierAvatarSrc('gold')).toContain('doffy-gold-avatar')
    expect(planTierAvatarSrc('pro')).toContain('doffy-pro-avatar')
  })

  it('الصورة الافتراضية للمجاني = أيقونة دوفي الأصلية', () => {
    expect(planTierAvatarSrc('free')).toContain('icon')
    expect(planTierAvatarSrc('free')).not.toContain('doffy-gold')
    expect(planTierAvatarSrc('free')).not.toContain('doffy-pro')
  })
})
