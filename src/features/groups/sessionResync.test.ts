import { describe, expect, it } from 'vitest'
import { sessionMatchesSlots } from './sessionResync'

const saturday18 = [{ day: 6, start_time: '18:00', duration_minutes: 60 }]

describe('sessionMatchesSlots (MR-D126)', () => {
  it('يطابق حصة على نفس اليوم ونفس الوقت', () => {
    expect(sessionMatchesSlots({ session_date: '2026-12-12', start_time: '18:00:00' }, saturday18)).toBe(true)
  })

  it('يرفض حصة على يوم تاني (اليوم القديم بعد تعديل المواعيد)', () => {
    expect(sessionMatchesSlots({ session_date: '2026-12-13', start_time: '18:00:00' }, saturday18)).toBe(false)
  })

  it('يرفض حصة على نفس اليوم بوقت قديم', () => {
    expect(sessionMatchesSlots({ session_date: '2026-12-12', start_time: '20:00:00' }, saturday18)).toBe(false)
  })

  it('يقبل أي موعد من مواعيد المجموعة', () => {
    const slots = [
      { day: 6, start_time: '18:00', duration_minutes: 60 },
      { day: 2, start_time: '16:30', duration_minutes: 120 },
    ]
    expect(sessionMatchesSlots({ session_date: '2026-12-15', start_time: '16:30:00' }, slots)).toBe(true)
  })
})
