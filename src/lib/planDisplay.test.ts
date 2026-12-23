import { describe, expect, it } from 'vitest'
import { effectivePlanSlug, planDisplayLabel } from './planDisplay'

// مصدر الحقيقة الواحد لاسم الباقة (شكوى المالك 2026-12-13: نفس الحساب
// «مجاني» في الصفحة الشخصية و«احترافي» في لوحة الأدمن). الحساب اللي
// كشف العطل: Mister Admin — subscriptions.plan_slug = 'trial'.
describe('effectivePlanSlug — التجريبي هو الاحترافي (MR-D116)', () => {
  it('trial يرجع pro، وباقي المفاتيح ترجع كما هي', () => {
    expect(effectivePlanSlug('trial')).toBe('pro')
    expect(effectivePlanSlug('basic')).toBe('basic')
    expect(effectivePlanSlug('center')).toBe('center')
    expect(effectivePlanSlug('free')).toBe('free')
  })
  it('الفاضي/الغائب يرجع null — لا باقة مخترعة', () => {
    expect(effectivePlanSlug(null)).toBeNull()
    expect(effectivePlanSlug(undefined)).toBeNull()
    expect(effectivePlanSlug('')).toBeNull()
  })
})

describe('planDisplayLabel — نص واحد لكل الشاشات', () => {
  it('نفس النص اللي بتقوله لوحة الأدمن لكل مفتاح', () => {
    expect(planDisplayLabel('trial')).toBe('احترافي')
    expect(planDisplayLabel('pro')).toBe('احترافي')
    expect(planDisplayLabel('basic')).toBe('أساسي')
    expect(planDisplayLabel('pilot')).toBe('باقة الطيار')
    expect(planDisplayLabel('center')).toBe('سنتر')
    expect(planDisplayLabel('free')).toBe('مجاني')
  })
  it('مفتاح مجهول أو غائب لا يتحول لـ«مجاني» صامتاً', () => {
    expect(planDisplayLabel('enterprise-x')).toBe('بلا اشتراك')
    expect(planDisplayLabel(null)).toBe('بلا اشتراك')
  })
})
