import { describe, expect, it } from 'vitest'
import {
  payloadContactStudents,
  payloadGuardianContacts,
  payloadTodaySessions,
  type AlertsPayload,
} from './api'
import type { SessionWithGroup } from '../home/api'

// PR-04: محوّلات حمولة التنبيهات — أخطرها مرشّح «حصة قبل إنشاء مجموعتها»
// (MR-D25) الذي يجب أن يطابق fetchSessionsInRange تماماً، وتحويل
// «تاريخ الإنشاء» بتوقيت Africa/Cairo كما في العميل.
function session(overrides: Record<string, unknown>): SessionWithGroup & { group_created_at: string | null } {
  return {
    id: 's-1',
    teacher_id: 't-1',
    group_id: 'g-1',
    session_date: '2026-11-29',
    start_time: '16:00:00',
    duration_minutes: 60,
    kind: 'regular',
    status: 'scheduled',
    origin_session_id: null,
    note: null,
    created_at: '2026-11-01T00:00:00Z',
    updated_at: '2026-11-01T00:00:00Z',
    group_name: 'مجموعة أ',
    group_room: null,
    group_created_at: null,
    ...overrides,
  } as SessionWithGroup & { group_created_at: string | null }
}

function payloadWith(sessions: ReturnType<typeof session>[]): AlertsPayload {
  return { today_sessions: sessions } as unknown as AlertsPayload
}

describe('payloadTodaySessions — مرشّح ما قبل إنشاء المجموعة (MR-D25)', () => {
  it('يبقي حصة بعد تاريخ إنشاء مجموعتها', () => {
    const out = payloadTodaySessions(
      payloadWith([session({ group_created_at: '2026-11-20T10:00:00Z' })]),
    )
    expect(out).toHaveLength(1)
  })

  it('يستبعد حصة قبل يوم إنشاء مجموعتها بتوقيت القاهرة', () => {
    // 23:30Z = 01:30 اليوم التالي في القاهرة → يوم الإنشاء 30 نوفمبر،
    // وحصة 29 نوفمبر سابقة له فتُستبعد كما في المسار القديم
    const out = payloadTodaySessions(
      payloadWith([session({ group_created_at: '2026-11-29T23:30:00Z' })]),
    )
    expect(out).toHaveLength(0)
  })

  it('يبقي الحصة عند غياب تاريخ إنشاء (مجموعة قديمة)', () => {
    const out = payloadTodaySessions(payloadWith([session({ group_created_at: null })]))
    expect(out).toHaveLength(1)
  })
})

describe('payloadContactStudents / payloadGuardianContacts — ترشيح بالمعرّفات', () => {
  const payload = {
    contact_students: [
      { id: 'a', name: 'أ', public_code: 'A1', paused: false, phone: null, guardian_name: null, guardian_phone: null },
      { id: 'b', name: 'ب', public_code: 'B1', paused: true, phone: null, guardian_name: null, guardian_phone: null },
    ],
    guardian_contacts: [
      { student_id: 'a', name: 'ولي أ', phone: '0100' },
      { student_id: 'b', name: 'ولي ب', phone: '0101' },
    ],
  } as unknown as AlertsPayload

  it('يرجع المطلوبين فقط ويحفظ علامة الإيقاف', () => {
    const map = payloadContactStudents(payload, ['b'])
    expect([...map.keys()]).toEqual(['b'])
    expect(map.get('b')?.paused).toBe(true)
  })

  it('يبني خريطة جهات الاتصال للمطلوبين فقط', () => {
    const map = payloadGuardianContacts(payload, ['a'])
    expect(map.get('a')).toEqual({ name: 'ولي أ', phone: '0100' })
    expect(map.has('b')).toBe(false)
  })
})
