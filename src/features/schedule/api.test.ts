import { beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { addDaysStr, todayStr } from '../home/api'
import {
  addMonthsStr,
  datesBetween,
  formatDateLabel,
  formatDateTimeLabel,
  formatDayMonth,
  generationWindowMonths,
  monthsCovering,
  monthsToGenerate,
  moveSession,
  parseDate,
  periodLabel,
  weekDates,
  weekStartStr,
} from './api'
import type { SessionRow } from '../../types/database'

// اختبارات دوال التاريخ النقية في وحدة الجدول — كانت بلا أي تغطية رغم أن
// formatDateLabel وحده مستورَد في ~10 ملفات (فجوة أغلقتها المراجعة 3A-314).
// المرجع الزمني: 2026-11-22 يوافق الأحد فعلاً (مطابق للتقويم).
describe('parseDate', () => {
  it('يفكّ التاريخ لمكوّناته المحلية بلا إزاحة منطقة زمنية', () => {
    const d = parseDate('2026-11-22')
    expect([d.getFullYear(), d.getMonth(), d.getDate()]).toEqual([2026, 10, 22])
    expect([d.getHours(), d.getMinutes()]).toEqual([0, 0])
  })
})

describe('weekStartStr — بداية الأسبوع (الأحد)', () => {
  it('الأحد نفسه يرجع كما هو', () => {
    expect(weekStartStr('2026-11-22')).toBe('2026-11-22')
  })
  it('الأربعاء والسبت يرجعان لأحد نفس الأسبوع', () => {
    expect(weekStartStr('2026-11-25')).toBe('2026-11-22')
    expect(weekStartStr('2026-11-28')).toBe('2026-11-22')
  })
  it('عبور نهاية الشهر: الثلاثاء 1 ديسمبر يرجع لأحد 29 نوفمبر', () => {
    expect(weekStartStr('2026-12-01')).toBe('2026-11-29')
  })
})

describe('weekDates', () => {
  it('سبعة أيام متتالية من بداية الأسبوع', () => {
    expect(weekDates('2026-11-22')).toEqual([
      '2026-11-22', '2026-11-23', '2026-11-24', '2026-11-25',
      '2026-11-26', '2026-11-27', '2026-11-28',
    ])
  })
})

describe('addMonthsStr — أول الشهر مزاحاً', () => {
  it('إزاحة موجبة وسالبة وعبر السنة، والناتج دائماً أول الشهر', () => {
    expect(addMonthsStr('2026-11-15', 1)).toBe('2026-12-01')
    expect(addMonthsStr('2026-11-15', -1)).toBe('2026-10-01')
    expect(addMonthsStr('2026-12-15', 1)).toBe('2027-01-01')
    expect(addMonthsStr('2026-01-31', 1)).toBe('2026-02-01')
  })
})

describe('monthsCovering', () => {
  it('يغطي كل الشهور بين الطرفين شاملاً', () => {
    expect(monthsCovering('2026-10-15', '2026-12-02')).toEqual([
      '2026-10-01', '2026-11-01', '2026-12-01',
    ])
  })
  it('نفس الشهر = عنصر واحد', () => {
    expect(monthsCovering('2026-11-03', '2026-11-20')).toEqual(['2026-11-01'])
  })
})

describe('datesBetween', () => {
  it('مدى عابر لنهاية الشهر شامل الطرفين', () => {
    expect(datesBetween('2026-11-29', '2026-12-02')).toEqual([
      '2026-11-29', '2026-11-30', '2026-12-01', '2026-12-02',
    ])
  })
  it('يوم واحد = عنصر واحد، ومدى معكوس = فارغ', () => {
    expect(datesBetween('2026-11-22', '2026-11-22')).toEqual(['2026-11-22'])
    expect(datesBetween('2026-11-22', '2026-11-21')).toEqual([])
  })
})

describe('formatDateLabel / formatDayMonth', () => {
  it('تسمية كاملة باسم اليوم والشهر من القاموس', () => {
    expect(formatDateLabel('2026-11-22')).toBe('الأحد 22 نوفمبر 2026')
  })
  it('تسمية مختصرة بيوم وشهر', () => {
    expect(formatDayMonth('2026-11-05')).toBe('5 نوفمبر')
  })
  // سبب العطل: أعمدة timestamptz (created_at / last_message_at) ترجع طابعاً
  // زمنياً كاملاً، وكان parseDate يلصق به 'T00:00:00' فيطلع Invalid Date
  // و«undefined NaN undefined NaN» في تذاكر الدعم وإعلانات المنصة.
  it('طابع زمني كامل يعطي تاريخاً لا NaN (توقيت القاهرة)', () => {
    expect(formatDateLabel('2026-12-13T10:20:33+00:00')).toBe(
      'الأحد 13 ديسمبر 2026',
    )
    expect(formatDateLabel('2026-12-13T09:20:33.456Z')).toBe(
      'الأحد 13 ديسمبر 2026',
    )
  })
  it('طابع زمني بعد منتصف الليل بتوقيت القاهرة يعطي اليوم التالي', () => {
    // 22:30Z = 00:30 بتوقيت القاهرة يوم 14
    expect(formatDateLabel('2026-12-13T22:30:00+00:00')).toBe(
      'الاثنين 14 ديسمبر 2026',
    )
  })
  it('نص غير صالح يُعرض كما هو بلا NaN ولا undefined', () => {
    expect(formatDateLabel('مش تاريخ')).toBe('مش تاريخ')
    expect(formatDayMonth('')).toBe('')
  })
})

describe('formatDateTimeLabel — طابع زمني لحظي', () => {
  it('تاريخ ووقت بتوقيت القاهرة بصيغة 12 ساعة', () => {
    expect(formatDateTimeLabel('2026-12-13T10:20:33+00:00')).toBe(
      'الأحد 13 ديسمبر 2026 · 12:20 م',
    )
    expect(formatDateTimeLabel('2026-12-13T07:05:00Z')).toBe(
      'الأحد 13 ديسمبر 2026 · 9:05 ص',
    )
  })
  it('تاريخ يومي بلا وقت يرجع التاريخ وحده، والفاضي يرجع فاضي', () => {
    expect(formatDateTimeLabel('2026-12-13')).toBe('الأحد 13 ديسمبر 2026')
    expect(formatDateTimeLabel('')).toBe('')
  })
  it('لا يظهر NaN أو undefined لأي مدخل', () => {
    for (const v of ['', 'x', '2026-12-13T10:20:33+00:00']) {
      expect(formatDateTimeLabel(v)).not.toMatch(/NaN|undefined/)
    }
  })
})

describe('periodLabel — التسمية الموحّدة (3A-314)', () => {
  it('بداية شهر → اسم الشهر والسنة', () => {
    expect(periodLabel('2026-11-01')).toBe('نوفمبر 2026')
    expect(periodLabel('2027-01-01')).toBe('يناير 2027')
  })
})

describe('generationWindowMonths', () => {
  it('الماضي + الحالي + القادم حول المرساة', () => {
    expect(generationWindowMonths('2026-11-22')).toEqual([
      '2026-10-01', '2026-11-01', '2026-12-01',
    ])
  })
  it('عبور السنة في ديسمبر', () => {
    expect(generationWindowMonths('2026-12-10')).toEqual([
      '2026-11-01', '2026-12-01', '2027-01-01',
    ])
  })
})

describe('monthsToGenerate — لا توليد قبل إنشاء المجموعة (MR-D25)', () => {
  const windowMonths = ['2026-10-01', '2026-11-01', '2026-12-01']
  const group = (created_at: string, archived_at: string | null = null) => ({
    created_at,
    archived_at,
  })
  it('مجموعة أُنشئت 28 نوفمبر: أكتوبر يُستبعد من التوليد', () => {
    expect(
      monthsToGenerate([group('2026-11-28T15:14:57+00:00')], windowMonths),
    ).toEqual(['2026-11-01', '2026-12-01'])
  })
  it('مجموعة قديمة (5 أكتوبر): النافذة كلها تُولَّد', () => {
    expect(
      monthsToGenerate([group('2026-10-05T10:00:00+00:00')], windowMonths),
    ).toEqual(windowMonths)
  })
  it('الأقدم يحكم: جديدة بجانب قديمة لا تحجب شهر القديمة', () => {
    expect(
      monthsToGenerate(
        [group('2026-10-05T10:00:00+00:00'), group('2026-11-28T15:14:57+00:00')],
        windowMonths,
      ),
    ).toEqual(windowMonths)
  })
  it('مجموعة مؤرشفة لا تُحسب، ومجموعة بلا تاريخ إنشاء تمنع التقييد', () => {
    expect(
      monthsToGenerate(
        [group('2026-11-28T15:14:57+00:00', '2026-11-28T16:00:00+00:00')],
        windowMonths,
      ),
    ).toEqual(windowMonths)
    expect(
      monthsToGenerate([{ created_at: '', archived_at: null }], windowMonths),
    ).toEqual(windowMonths)
  })
  it('بلا مجموعات: النافذة كما هي', () => {
    expect(monthsToGenerate([], windowMonths)).toEqual(windowMonths)
  })
})

// ---------------------------------------------------------------------------
// moveSession — حدّ النقل الزمني (MR-D20): النقل لماضٍ مرفوض قبل أي
// كتابة، وخطأ التريجر 0083 يُترجم للرسالة العربية نفسها.
// ---------------------------------------------------------------------------
const hMove = vi.hoisted(() => ({
  fromCalls: [] as string[],
  inserts: [] as Record<string, unknown>[],
  updates: [] as Record<string, unknown>[],
  holidayRow: null as unknown,
  insertError: null as { code?: string; message?: string } | null,
  updateError: null as { code?: string; message?: string } | null,
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    from: (table: string) => {
      const chain: Record<string, unknown> = {}
      chain.select = () => chain
      chain.eq = () => chain
      chain.insert = (payload: Record<string, unknown>) => {
        hMove.fromCalls.push(`insert:${table}`)
        hMove.inserts.push(payload)
        return chain
      }
      chain.update = (payload: Record<string, unknown>) => {
        hMove.fromCalls.push(`update:${table}`)
        hMove.updates.push(payload)
        return chain
      }
      chain.maybeSingle = () => Promise.resolve({ data: hMove.holidayRow, error: null })
      chain.single = () =>
        Promise.resolve({ data: { id: 'moved-1' }, error: hMove.insertError })
      chain.then = (resolve: (v: unknown) => void) =>
        resolve({ data: null, error: hMove.updateError })
      return chain
    },
  }),
}))

function sessionFixtureMove(kind: SessionRow['kind']): SessionRow {
  return {
    id: 's-1',
    teacher_id: 't-1',
    group_id: 'g-1',
    session_date: '2026-11-28',
    start_time: '16:00:00',
    duration_minutes: 90,
    kind,
    status: 'scheduled',
    origin_session_id: null,
    note: null,
    created_at: '2026-11-01T00:00:00Z',
    updated_at: '2026-11-01T00:00:00Z',
  }
}

describe('moveSession — النقل لماضٍ مرفوض (MR-D20)', () => {
  beforeEach(() => {
    hMove.fromCalls = []
    hMove.inserts = []
    hMove.updates = []
    hMove.holidayRow = null
    hMove.insertError = null
    hMove.updateError = null
  })

  it('تاريخ الأمس على حصة regular يُرفض برسالة محددة وبلا أي نداء للقاعدة', async () => {
    const yesterday = addDaysStr(todayStr(), -1)
    await expect(
      moveSession('t-1', sessionFixtureMove('regular'), yesterday, '16:00'),
    ).rejects.toThrow(t('schedule.movePastDateError'))
    expect(hMove.fromCalls).toEqual([])
  })

  it('تاريخ الأمس على حصة extra يُرفض أيضاً وبلا أي نداء للقاعدة', async () => {
    const yesterday = addDaysStr(todayStr(), -1)
    await expect(
      moveSession('t-1', sessionFixtureMove('extra'), yesterday, '16:00'),
    ).rejects.toThrow(t('schedule.movePastDateError'))
    expect(hMove.fromCalls).toEqual([])
  })

  it('تاريخ الغد على regular ينشئ نسخة moved ويلغي الأصلية', async () => {
    const tomorrow = addDaysStr(todayStr(), 1)
    await moveSession('t-1', sessionFixtureMove('regular'), tomorrow, '17:00')
    expect(hMove.inserts).toHaveLength(1)
    expect(hMove.inserts[0]).toMatchObject({
      kind: 'moved',
      session_date: tomorrow,
      start_time: '17:00',
    })
    expect(hMove.updates).toHaveLength(1)
    expect(hMove.updates[0]).toMatchObject({ status: 'cancelled' })
  })

  it('خطأ التريجر 0083 (إدراج مباشر لماضٍ) يُترجم للرسالة العربية نفسها', async () => {
    const tomorrow = addDaysStr(todayStr(), 1)
    hMove.insertError = { code: '23514', message: 'session_move_to_past' }
    await expect(
      moveSession('t-1', sessionFixtureMove('regular'), tomorrow, '17:00'),
    ).rejects.toThrow(t('schedule.movePastDateError'))
  })

  it('النقل ليوم إجازة ينشئ النسخة المنقولة ملغاة', async () => {
    const tomorrow = addDaysStr(todayStr(), 1)
    hMove.holidayRow = { id: 'hol-1' }
    await moveSession('t-1', sessionFixtureMove('regular'), tomorrow, '17:00')
    expect(hMove.inserts[0]).toMatchObject({ status: 'cancelled' })
  })
})
