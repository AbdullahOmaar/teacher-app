import { describe, expect, it, vi } from 'vitest'
import {
  addDaysStr,
  cairoDateStr,
  channelsStepDone,
  channelsStepVisible,
  fetchSessionsInRange,
  isSessionBeforeGroupCreation,
  kpiDelta,
  monthEndStr,
  monthStartStr,
  prevMonthSameDaysWindow,
  relLabel,
  sessionEnd,
  sessionStart,
  toDateStr,
  type TeacherChannels,
} from './api'

const h = vi.hoisted(() => ({
  eqCalls: [] as [string, unknown][],
  isCalls: [] as [string, unknown][],
  rows: [] as unknown[],
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    from: (_table: string) => {
      const chain: Record<string, unknown> = {}
      chain.select = () => chain
      chain.eq = (col: string, val: unknown) => {
        h.eqCalls.push([col, val])
        return chain
      }
      chain.is = (col: string, val: unknown) => {
        h.isCalls.push([col, val])
        return chain
      }
      chain.gte = () => chain
      chain.lte = () => chain
      chain.order = () => chain
      chain.then = (resolve: (v: unknown) => void) =>
        resolve({ data: h.rows, error: null })
      return chain
    },
  }),
}))

// اختبارات مساعدات التاريخ النقية (بالتوقيت المحلي، صيغة 'YYYY-MM-DD')
describe('مساعدات التاريخ', () => {
  it('toDateStr يصفّر الشهر واليوم', () => {
    expect(toDateStr(new Date(2026, 0, 5))).toBe('2026-01-05')
    expect(toDateStr(new Date(2026, 10, 20))).toBe('2026-11-20')
  })
  it('addDaysStr يعبر حدود الشهور والسنوات ذهاباً وإياباً', () => {
    expect(addDaysStr('2026-11-30', 1)).toBe('2026-12-01')
    expect(addDaysStr('2026-01-01', -1)).toBe('2025-12-31')
    expect(addDaysStr('2026-11-20', 0)).toBe('2026-11-20')
    expect(addDaysStr('2026-11-20', -29)).toBe('2026-10-22')
  })
  it('monthStartStr / monthEndStr', () => {
    expect(monthStartStr('2026-11-20')).toBe('2026-11-01')
    expect(monthEndStr('2026-11-20')).toBe('2026-11-30')
    expect(monthEndStr('2026-02-10')).toBe('2026-02-28')
    expect(monthEndStr('2024-02-10')).toBe('2024-02-29') // سنة كبيسة
    expect(monthEndStr('2026-12-15')).toBe('2026-12-31')
  })
})

describe('cairoDateStr / isSessionBeforeGroupCreation — أرضية إنشاء المجموعة (MR-D25)', () => {
  it('cairoDateStr يحوّل لحظة UTC إلى تاريخ القاهرة', () => {
    expect(cairoDateStr('2026-11-28T15:14:57+00:00')).toBe('2026-11-28')
    // 23:30 UTC = 01:30 القاهرة في اليوم التالي
    expect(cairoDateStr('2026-11-28T23:30:00+00:00')).toBe('2026-11-29')
    // 00:30 UTC = 02:30 القاهرة في نفس اليوم
    expect(cairoDateStr('2026-11-28T00:30:00+00:00')).toBe('2026-11-28')
  })
  it('حصة قبل يوم الإنشاء تُخفى، وحصة يوم الإنشاء وبعده تظهر', () => {
    const created = '2026-11-28T15:14:57+00:00'
    expect(isSessionBeforeGroupCreation('2026-10-02', created)).toBe(true)
    expect(isSessionBeforeGroupCreation('2026-11-27', created)).toBe(true)
    expect(isSessionBeforeGroupCreation('2026-11-28', created)).toBe(false)
    expect(isSessionBeforeGroupCreation('2026-11-29', created)).toBe(false)
  })
  it('بلا تاريخ إنشاء لا يُخفى شيء', () => {
    expect(isSessionBeforeGroupCreation('2020-01-01', null)).toBe(false)
    expect(isSessionBeforeGroupCreation('2020-01-01', undefined)).toBe(false)
  })
})

describe('أوقات الحصص النسبية', () => {
  const sess = { session_date: '2026-11-20', start_time: '10:00:00', duration_minutes: 60 }
  it('sessionStart/sessionEnd', () => {
    expect(sessionStart(sess).getHours()).toBe(10)
    expect(sessionEnd(sess).getTime() - sessionStart(sess).getTime()).toBe(60 * 60_000)
  })
  it('relLabel: قبل/أثناء/بعد', () => {
    expect(relLabel(sess, new Date(2026, 10, 20, 9, 0))).toBe('بعد ساعة')
    expect(relLabel(sess, new Date(2026, 10, 20, 8, 30))).toBe('بعد ساعة و30 دقيقة')
    expect(relLabel(sess, new Date(2026, 10, 20, 10, 30))).toBe('بدأت من 30 دقيقة')
    expect(relLabel(sess, new Date(2026, 10, 20, 12, 0))).toBe('خلصت')
  })
})

describe('prevMonthSameDaysWindow — نافذة مقارنة الدلتا (W5 — R-13)', () => {
  it('نفس عدد الأيام من أول الشهر السابق', () => {
    expect(prevMonthSameDaysWindow('2026-11-20')).toEqual({
      start: '2026-10-01',
      end: '2026-10-20',
    })
    expect(prevMonthSameDaysWindow('2026-11-01')).toEqual({
      start: '2026-10-01',
      end: '2026-10-01',
    })
  })
  it('تُقصّ عند نهاية الشهر الأقصر', () => {
    expect(prevMonthSameDaysWindow('2026-03-31')).toEqual({
      start: '2026-02-01',
      end: '2026-02-28',
    })
    expect(prevMonthSameDaysWindow('2024-03-31')).toEqual({
      start: '2024-02-01',
      end: '2024-02-29', // كبيسة
    })
  })
  it('تعبر حدود السنة', () => {
    expect(prevMonthSameDaysWindow('2026-01-15')).toEqual({
      start: '2025-12-01',
      end: '2025-12-15',
    })
  })
})

describe('kpiDelta — دلتا المؤشر (W5 — R-13)', () => {
  it('صعود مع نسبة', () => {
    expect(kpiDelta(150, 100)).toEqual({ abs: 50, pct: 50, direction: 'up' })
  })
  it('هبوط مع نسبة سالبة الاتجاه', () => {
    expect(kpiDelta(80, 100)).toEqual({ abs: -20, pct: -20, direction: 'down' })
  })
  it('ثبات بلا نسبة معروضة الاتجاه', () => {
    expect(kpiDelta(100, 100)).toEqual({ abs: 0, pct: 0, direction: 'flat' })
  })
  it('قاعدة صفرية: مطلق فقط بلا نسبة', () => {
    expect(kpiDelta(30, 0)).toEqual({ abs: 30, pct: null, direction: 'up' })
    expect(kpiDelta(0, 0)).toEqual({ abs: 0, pct: null, direction: 'flat' })
  })
  it('نسب عشرية: الفرق يُقرَّب لمنزلة واحدة بلا بقايا فاصلة عائمة (3A-314)', () => {
    // 87.5 − 84.2 في الفاصلة العائمة = 3.299999999999997 — ظهرت خاماً في
    // دلتا حضور الرئيسية قبل الإصلاح؛ المتوقع الآن 3.3 نظيفة.
    expect(kpiDelta(87.5, 84.2)).toEqual({ abs: 3.3, pct: 4, direction: 'up' })
    expect(kpiDelta(84.2, 87.5)).toEqual({ abs: -3.3, pct: -4, direction: 'down' })
    expect(kpiDelta(84.2, 84.2)).toEqual({ abs: 0, pct: 0, direction: 'flat' })
  })
})

describe('خطوة «فعّل قنواتك» — مهمة 11 (ج9-2)', () => {
  const base: TeacherChannels = {
    whatsappAvailable: true,
    assistantKeyAvailable: true,
    whatsappConfigured: false,
    assistantKeySet: false,
  }
  it('تظهر عند وجود قناة متاحة واحدة على الأقل', () => {
    expect(channelsStepVisible(base)).toBe(true)
    expect(channelsStepVisible({ ...base, whatsappAvailable: false })).toBe(true)
    expect(channelsStepVisible({ ...base, assistantKeyAvailable: false })).toBe(true)
  })
  it('تختفي تماماً بلا أي قناة متاحة — لا تُحسب خطوة ناقصة', () => {
    expect(
      channelsStepVisible({ ...base, whatsappAvailable: false, assistantKeyAvailable: false }),
    ).toBe(false)
  })
  it('لا تكتمل قبل تهيئة أي قناة', () => {
    expect(channelsStepDone(base)).toBe(false)
  })
  it('تكتمل بتهيئة واتساب أو بحفظ مفتاح المساعد', () => {
    expect(channelsStepDone({ ...base, whatsappConfigured: true })).toBe(true)
    expect(channelsStepDone({ ...base, assistantKeySet: true })).toBe(true)
  })
  it('تهيئة قناة غير متاحة لا تُكمل الخطوة', () => {
    expect(
      channelsStepDone({ ...base, whatsappAvailable: false, whatsappConfigured: true }),
    ).toBe(false)
  })
})

describe('fetchSessionsInRange — استبعاد المجموعات المؤرشفة (MR-D17)', () => {
  it('keeps past extra sessions without exposing pre-creation generated sessions', async () => {
    const group = { name: 'QA', room: null, created_at: '2026-12-17T14:00:00Z' }
    const baseline = { session_date: '2026-12-10', groups: group }
    h.rows = [
      { ...baseline, id: 'auto', kind: 'regular' },
      { ...baseline, id: 'manual', kind: 'extra' },
      { ...baseline, id: 'current', kind: 'regular', session_date: '2026-12-17' },
    ]
    const sessions = await fetchSessionsInRange('t1', '2026-12-10', '2026-12-17')
    expect(sessions.map(session => session.id)).toEqual(['manual', 'current'])
  })
  it('يستبعد حصص المجموعات المؤرشفة عند المصدر ويقيّد بالمعلم والمدى', async () => {
    h.eqCalls = []
    h.isCalls = []
    h.rows = [
      {
        id: 's1',
        teacher_id: 't1',
        group_id: 'g1',
        session_date: '2026-11-28',
        start_time: '16:30:00',
        duration_minutes: 90,
        status: 'scheduled',
        created_at: '2026-11-01T00:00:00Z',
        groups: { name: 'مجموعة نشطة', room: null },
      },
    ]
    const rows = await fetchSessionsInRange('t1', '2026-11-28', '2026-11-28')
    expect(rows).toHaveLength(1)
    expect(rows[0].group_name).toBe('مجموعة نشطة')
    expect(h.eqCalls).toContainEqual(['teacher_id', 't1'])
    expect(h.isCalls).toContainEqual(['groups.archived_at', null])
  })
})
