import { describe, expect, it } from 'vitest'
import { parseMonthInput } from './monthInput'

describe('parseMonthInput (D142)', () => {
  it('يقبل الشهور الصحيحة', () => {
    expect(parseMonthInput('2026-01')).toEqual({ ym: '2026-01' })
    expect(parseMonthInput('2026-12')).toEqual({ ym: '2026-12' })
    expect(parseMonthInput(' 2027-09 ')).toEqual({ ym: '2027-09' })
  })

  it('يرفض شهر 13 أو 00', () => {
    expect(parseMonthInput('2026-13')).toEqual({ error: 'invalid' })
    expect(parseMonthInput('2026-00')).toEqual({ error: 'invalid' })
  })

  it('يرفض الصيغ الناقصة أو الغريبة', () => {
    expect(parseMonthInput('')).toEqual({ error: 'invalid' })
    expect(parseMonthInput('2026-1')).toEqual({ error: 'invalid' })
    expect(parseMonthInput('2026-13-01')).toEqual({ error: 'invalid' })
    expect(parseMonthInput('مايو')).toEqual({ error: 'invalid' })
    expect(parseMonthInput('1999-05')).toEqual({ error: 'invalid' })
  })
})
