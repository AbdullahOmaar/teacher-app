import { describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import type { EnrollmentRow, GroupInput, GroupRow } from '../../types/database'
import {
  addWaitlistEntry,
  countActiveByGroup,
  countByGroup,
  createGroup,
  isMissingSlotsColumn,
  withSlotsFromLegacy,
} from './api'

const h = vi.hoisted(() => ({
  insertRows: [] as unknown[],
  singleResult: { data: null as unknown, error: null as unknown },
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    from: (_table: string) => {
      const chain: Record<string, unknown> = {}
      chain.select = () => chain
      chain.eq = () => chain
      chain.insert = (row: unknown) => {
        h.insertRows.push(row)
        return chain
      }
      chain.single = () => Promise.resolve(h.singleResult)
      return chain
    },
  }),
}))

function resetMocks() {
  h.insertRows = []
  h.singleResult = { data: null, error: null }
}

const groupInput: GroupInput = {
  name: 'مجموعة أ',
  billing_type: 'monthly_fixed',
  price: 100,
  days: [1],
  start_time: '16:00',
  duration_minutes: 60,
  slots: [{ day: 1, start_time: '16:00', duration_minutes: 60 }],
  room: null,
  capacity: null,
  assistant_name: null,
  links: [],
}

const groupRow = {
  id: 'g1',
  teacher_id: 't1',
  name: 'مجموعة أ',
  billing_type: 'monthly_fixed',
  price: 100,
  days: [1],
  start_time: '16:00',
  duration_minutes: 60,
  slots: [{ day: 1, start_time: '16:00', duration_minutes: 60 }],
  room: null,
  capacity: null,
  assistant_name: null,
  links: [],
  archived_at: null,
  created_at: '2026-11-28T10:00:00Z',
  updated_at: '2026-11-28T10:00:00Z',
} as unknown as GroupRow

describe('createGroup — تنظيف النصوص عند الحفظ (دفعة 11 — 143)', () => {
  it('اسم بمسافات زيادة يُخزَّن مقصوصاً ومدمجاً', async () => {
    resetMocks()
    h.singleResult = { data: groupRow, error: null }
    await createGroup('t1', { ...groupInput, name: '  مجموعة   أ  ', room: '  قاعة   1 ' })
    expect(h.insertRows).toHaveLength(1)
    expect(h.insertRows[0]).toMatchObject({ name: 'مجموعة أ', room: 'قاعة 1' })
  })
})

describe('addWaitlistEntry — تطبيع دفعة 11 (140/177/143)', () => {
  it('موبايل ولي أمر عربي بلا صفر يُخزَّن موحّداً والاسم منظف', async () => {
    resetMocks()
    h.singleResult = {
      data: {
        id: 'w1',
        teacher_id: 't1',
        group_id: 'g1',
        name: 'ولي أمر',
        phone: '01000000098',
        note: null,
        source: 'manual',
        wants_trial: false,
        created_at: '2026-11-28T10:00:00Z',
      },
      error: null,
    }
    await addWaitlistEntry('t1', 'g1', {
      name: '  ولي   أمر ',
      phone: '١٠٠٠٠٠٠٠٩٨',
      note: null,
    })
    expect(h.insertRows).toHaveLength(1)
    expect(h.insertRows[0]).toMatchObject({ name: 'ولي أمر', phone: '+201000000098' })
  })
})

describe('addWaitlistEntry — تحقق الموبايل (MR-D76)', () => {
  it('موبايل غير صالح (12345) يُرفض برسالة فورم الطالب نفسها ولا يُحفَظ', async () => {
    resetMocks()
    await expect(
      addWaitlistEntry('t1', 'g1', { name: 'منتظر', phone: '12345', note: null }),
    ).rejects.toThrow(t('groups.wlPhoneError'))
    expect(h.insertRows).toHaveLength(0)
  })

  it('موبايل مصري صالح يُقبل ويُحفَظ موحّداً', async () => {
    resetMocks()
    h.singleResult = {
      data: {
        id: 'w2',
        teacher_id: 't1',
        group_id: 'g1',
        name: 'منتظر',
        phone: '01012345678',
        note: null,
        source: 'manual',
        wants_trial: false,
        created_at: '2026-11-28T10:00:00Z',
      },
      error: null,
    }
    await addWaitlistEntry('t1', 'g1', { name: 'منتظر', phone: '+201012345678', note: null })
    expect(h.insertRows).toHaveLength(1)
    expect(h.insertRows[0]).toMatchObject({ phone: '+201012345678' })
  })

  it('غياب الموبايل مسموح (الحقل اختياري)', async () => {
    resetMocks()
    h.singleResult = {
      data: {
        id: 'w3',
        teacher_id: 't1',
        group_id: 'g1',
        name: 'منتظر',
        phone: null,
        note: null,
        source: 'manual',
        wants_trial: false,
        created_at: '2026-11-28T10:00:00Z',
      },
      error: null,
    }
    await addWaitlistEntry('t1', 'g1', { name: 'منتظر', phone: null, note: null })
    expect(h.insertRows).toHaveLength(1)
    expect(h.insertRows[0]).toMatchObject({ phone: null })
  })
})

const enrol = (group_id: string, student_id: string): EnrollmentRow =>
  ({
    id: `enr-${group_id}-${student_id}`,
    teacher_id: 't1',
    student_id,
    group_id,
    price_override: null,
    prepaid_sessions: null,
    created_at: '2026-11-01T00:00:00.000Z',
  }) as EnrollmentRow

describe('countByGroup — عدّاد طلاب كل مجموعة', () => {
  it('يعدّ كل مجموعة على حدة', () => {
    const counts = countByGroup([
      enrol('g1', 's1'),
      enrol('g1', 's2'),
      enrol('g2', 's3'),
    ])
    expect(counts.get('g1')).toBe(2)
    expect(counts.get('g2')).toBe(1)
    expect(counts.size).toBe(2)
  })

  it('مجموعة واحدة بطلاب كثيرين', () => {
    const counts = countByGroup([enrol('g1', 's1'), enrol('g1', 's2'), enrol('g1', 's3')])
    expect(counts.get('g1')).toBe(3)
    expect(counts.size).toBe(1)
  })

  it('قائمة فارغة = خريطة فارغة', () => {
    expect(countByGroup([]).size).toBe(0)
  })

  it('مجموعة بلا تسجيلات لا تظهر في الخريطة', () => {
    const counts = countByGroup([enrol('g1', 's1')])
    expect(counts.has('g2')).toBe(false)
  })
})

describe('isMissingSlotsColumn — كشف غياب عمود slots (0070)', () => {
  it('PGRST204 = عمود مفقود', () => {
    expect(isMissingSlotsColumn({ code: 'PGRST204', message: 'Could not find the slots column' })).toBe(true)
  })
  it('رسالة تذكر slots = عمود مفقود', () => {
    expect(isMissingSlotsColumn({ code: '23505', message: 'column "slots" does not exist' })).toBe(true)
  })
  it('خطأ آخر = ليس غياب عمود', () => {
    expect(isMissingSlotsColumn({ code: '23505', message: 'duplicate key' })).toBe(false)
    expect(isMissingSlotsColumn(null)).toBe(false)
  })
})

describe('withSlotsFromLegacy — إكمال صف قديم بمواعيده المشتقة', () => {
  const legacyRow = {
    id: 'g1',
    teacher_id: 't1',
    name: 'مجموعة أ',
    days: [1, 3],
    start_time: '16:00',
    duration_minutes: 60,
  } as unknown as GroupRow

  it('يشتق المواعيد من المرايا عند غياب slots', () => {
    const out = withSlotsFromLegacy(legacyRow)
    expect(out.slots).toEqual([
      { day: 1, start_time: '16:00', duration_minutes: 60 },
      { day: 3, start_time: '16:00', duration_minutes: 60 },
    ])
  })

  it('يُبقي slots الصالحة كما هي', () => {
    const row = { ...legacyRow, slots: [{ day: 2, start_time: '10:30', duration_minutes: 45 }] } as unknown as GroupRow
    expect(withSlotsFromLegacy(row).slots).toEqual([
      { day: 2, start_time: '10:30', duration_minutes: 45 },
    ])
  })
})

describe('countActiveByGroup — عدّاد النشطين فقط (MR-D32)', () => {
  const row = (group_id: string, student_paused: boolean) => ({ group_id, student_paused })
  it('يستثني الموقوفين من العدّ', () => {
    const counts = countActiveByGroup([
      row('g1', false),
      row('g1', false),
      row('g1', true),
      row('g2', true),
    ])
    expect(counts.get('g1')).toBe(2)
    expect(counts.has('g2')).toBe(false)
  })
  it('كل التسجيلات موقوفة = خريطة فارغة', () => {
    expect(countActiveByGroup([row('g1', true)]).size).toBe(0)
  })
  it('قائمة فارغة = خريطة فارغة', () => {
    expect(countActiveByGroup([]).size).toBe(0)
  })
})
