import { describe, expect, it } from 'vitest'
import { normalizeGuardianPhone } from './guardianPhone'
import { waLink } from './format'

describe('guardian contact normalization', () => {
  it.each(['01012345678', '+201012345678', '00201012345678', '٠١٠ ١٢٣٤ ٥٦٧٨'])(
    'recognizes legacy Egyptian format %s without changing where WhatsApp goes', legacy => {
      expect(normalizeGuardianPhone(legacy)).toBe('+201012345678')
      expect(waLink(normalizeGuardianPhone(legacy))).toBe('https://wa.me/201012345678')
    },
  )
  it('accepts Saudi national input with country code selected', () => {
    expect(normalizeGuardianPhone('٠٥٠ ١٢٣ ٤٥٦٧', '966:1536')).toBe('+966501234567')
  })
  it('accepts a pasted international number regardless of the default', () => {
    expect(normalizeGuardianPhone('+44 7700 900000')).toBe('+447700900000')
    expect(normalizeGuardianPhone('0044 7700 900000')).toBe('+447700900000')
  })
  it.each(['+12', '050abc1234567', '=12345678999', '0223456789'])(
    'rejects invalid input %s', input => expect(normalizeGuardianPhone(input)).toBeNull(),
  )
})
