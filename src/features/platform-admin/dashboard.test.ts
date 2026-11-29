import { describe, expect, it } from 'vitest'
import {
  activationPlan,
  filterWorkspaces,
  growthPolyline,
  latestRegistrants,
  momChange,
  parsePlatformDashboard,
  pendingActivations,
  trialExtensionBase,
  type GrowthDay,
} from './dashboard'
import type { PlatformWorkspace } from './panel'

/**
 * اختبارات لوحة قيادة أدمن المنصة (3A-949 — الدفعة 1، 0090):
 * تحويل تجميعات platform_dashboard الآمن (الإيراد null قسراً —
 * لا رقم مخترع)، واتجاه الشهر النقي، ونقاط منحنى النمو، واشتقاقات
 * قوائم المعلّقة/الأحدث، ومرشّح بحث المدرسين، وترجمة خيار التفعيل
 * لباقة (3A-956)، وأساس تمديد التجربة.
 */

function workspace(partial: Partial<PlatformWorkspace>): PlatformWorkspace {
  return {
    teacherId: 't-1',
    displayName: 'مدرس',
    handle: null,
    ownerEmail: 'a@b.co',
    createdAt: '2026-11-01T00:00:00Z',
    accountActivated: true,
    planSlug: 'pro',
    subscriptionStatus: 'active',
    trialEndsAt: null,
    studentsCount: 0,
    lastActivityAt: null,
    ...partial,
  }
}

describe('parsePlatformDashboard — تحويل آمن + إيراد null قسراً', () => {
  it('يحوّل الحمولة الكاملة ويوزّع النمو', () => {
    const out = parsePlatformDashboard({
      teachers_total: 40,
      teachers_new_this_month: 6,
      teachers_new_last_month: 4,
      students_total: 900,
      students_new_this_month: 30,
      students_new_last_month: 25,
      subscriptions_active: 38,
      subscriptions_new_this_month: 6,
      subscriptions_new_last_month: 4,
      monthly_revenue: 12345,
      growth: [
        { day: '2026-11-27', new_count: 1, cumulative: 39 },
        { day: '2026-11-28', new_count: 1, cumulative: 40 },
      ],
    })
    expect(out.teachersTotal).toBe(40)
    expect(out.studentsTotal).toBe(900)
    expect(out.subscriptionsActive).toBe(38)
    // حتى لو أرسل الخادم رقماً: لا أسعار معتمدة فلا إيراد معروض
    expect(out.monthlyRevenue).toBeNull()
    expect(out.growth).toEqual([
      { day: '2026-11-27', newCount: 1, cumulative: 39 },
      { day: '2026-11-28', newCount: 1, cumulative: 40 },
    ])
  })

  it('الحمولة المشوّهة تسقط إلى أصفار وسلسلة نظيفة', () => {
    const out = parsePlatformDashboard({
      teachers_total: 'x',
      students_total: -5,
      growth: [
        { day: '28/11/2026', new_count: 1, cumulative: 2 },
        { day: '2026-11-28', new_count: 2, cumulative: 3 },
        'junk',
      ],
    })
    expect(out.teachersTotal).toBe(0)
    expect(out.studentsTotal).toBe(0)
    expect(out.growth).toEqual([
      { day: '2026-11-28', newCount: 2, cumulative: 3 },
    ])
    expect(parsePlatformDashboard(null).growth).toEqual([])
  })
})

describe('momChange — اتجاه الشهر النقي', () => {
  it('صعود بنسبة محسوبة على أساس الشهر الماضي', () => {
    expect(momChange(150, 100)).toEqual({ direction: 'up', pct: 50 })
  })
  it('صعود من صفر: اتجاه بلا نسبة (لا قسمة على صفر)', () => {
    expect(momChange(3, 0)).toEqual({ direction: 'up', pct: null })
  })
  it('هبوط بنسبة', () => {
    expect(momChange(50, 100)).toEqual({ direction: 'down', pct: 50 })
  })
  it('ثبات عند التساوي — وصفر/صفر ثبات أيضاً', () => {
    expect(momChange(7, 7)).toEqual({ direction: 'flat', pct: 0 })
    expect(momChange(0, 0)).toEqual({ direction: 'flat', pct: 0 })
  })
})

describe('growthPolyline — نقاط منحنى SVG', () => {
  const growth: GrowthDay[] = [
    { day: '2026-11-26', newCount: 0, cumulative: 10 },
    { day: '2026-11-27', newCount: 5, cumulative: 15 },
    { day: '2026-11-28', newCount: 5, cumulative: 20 },
  ]
  it('نقطة لكل يوم، والأعلى تراكمياً في أعلى الرسم', () => {
    const { line, area, max } = growthPolyline(growth, 320, 120, 8)
    const points = line.split(' ')
    expect(points).toHaveLength(3)
    expect(max).toBe(20)
    const ys = points.map((p) => Number(p.split(',')[1]))
    expect(ys[2]).toBeLessThan(ys[0])
    expect(area.startsWith('8,112')).toBe(true)
    expect(area.endsWith('312,112')).toBe(true)
  })
  it('سلسلة فارغة بلا نقاط، ويوم واحد نقطة ممتدة لا منحدر', () => {
    expect(growthPolyline([], 320, 120, 8).line).toBe('')
    const single = growthPolyline([growth[0]], 320, 120, 8)
    expect(single.line.split(' ')).toHaveLength(1)
  })
  it('سلسلة أصفار لا تنهار (السقف 1 على الأقل)', () => {
    const flat = growthPolyline(
      [{ day: '2026-11-28', newCount: 0, cumulative: 0 }],
      320,
      120,
      8,
    )
    expect(flat.max).toBe(1)
  })
})

describe('قوائم لوحة القيادة — المعلّقة والأحدث', () => {
  const rows = [
    workspace({ teacherId: 'a', accountActivated: false, createdAt: '2026-11-03T00:00:00Z' }),
    workspace({ teacherId: 'b', accountActivated: true, createdAt: '2026-11-05T00:00:00Z' }),
    workspace({ teacherId: 'c', accountActivated: false, createdAt: '2026-11-02T00:00:00Z' }),
  ]
  it('المعلّقة: غير المفعّلين فقط، الأقدم انتظاراً أولاً', () => {
    expect(pendingActivations(rows).map((w) => w.teacherId)).toEqual(['c', 'a'])
  })
  it('الأحدث: الأحدث إنشاءً أولاً وبحدّ العدد', () => {
    expect(latestRegistrants(rows, 2).map((w) => w.teacherId)).toEqual(['b', 'a'])
    expect(latestRegistrants(rows, 0)).toEqual([])
  })
})

describe('filterWorkspaces — بحث صفحة المدرسين', () => {
  const rows = [
    workspace({ teacherId: 'a', displayName: 'أحمد سامي', handle: 'mr_ahmad', ownerEmail: 'ahmad@x.co' }),
    workspace({ teacherId: 'b', displayName: 'سارة علي', handle: null, ownerEmail: 'sara@y.co' }),
  ]
  it('يطابق الاسم والهاندل والإيميل بلا حساسية لحالة الأحرف', () => {
    expect(filterWorkspaces(rows, 'أحمد').map((w) => w.teacherId)).toEqual(['a'])
    expect(filterWorkspaces(rows, 'MR_AHMAD').map((w) => w.teacherId)).toEqual(['a'])
    expect(filterWorkspaces(rows, 'sara@y').map((w) => w.teacherId)).toEqual(['b'])
  })
  it('استعلام فارغ يرجع الكل، وبلا مطابقة يرجع فراغاً', () => {
    expect(filterWorkspaces(rows, '  ')).toHaveLength(2)
    expect(filterWorkspaces(rows, 'zzz')).toEqual([])
  })
})

describe('activationPlan — ترجمة خيار التفعيل (3A-956)', () => {
  const now = new Date('2026-11-29T00:00:00Z')
  it('الخيارات المباشرة: باقة بنفس الاسم وبلا نهاية تجربة', () => {
    expect(activationPlan('free', now)).toEqual({ planSlug: 'free', trialEndsAt: null })
    expect(activationPlan('pro', now)).toEqual({ planSlug: 'pro', trialEndsAt: null })
    expect(activationPlan('center', now)).toEqual({ planSlug: 'center', trialEndsAt: null })
  })
  it('تجربة البرو: باقة pro ونهاية بعد 30 يوماً بالضبط', () => {
    expect(activationPlan('pro_trial', now)).toEqual({
      planSlug: 'pro',
      trialEndsAt: '2026-12-29T00:00:00.000Z',
    })
  })
})

describe('trialExtensionBase — أساس التمديد من الأبعد', () => {
  const now = new Date('2026-11-29T00:00:00Z')
  it('نهاية مستقبلية تُحفظ كما هي', () => {
    expect(trialExtensionBase('2026-12-10T00:00:00Z', now).toISOString()).toBe(
      '2026-12-10T00:00:00.000Z',
    )
  })
  it('نهاية منقضية أو غائبة أو مشوّهة تسقط إلى الآن', () => {
    expect(trialExtensionBase('2026-11-01T00:00:00Z', now)).toBe(now)
    expect(trialExtensionBase(null, now)).toBe(now)
    expect(trialExtensionBase('junk', now)).toBe(now)
  })
})
