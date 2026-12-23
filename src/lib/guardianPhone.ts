import { normalizeEgyptianPhone, toLatinDigits } from './phone'

export type CountryCode = string
// ISO choices live in the form. Other write paths take a complete +E.164 number.
export function normalizeGuardianPhone(raw: string, selected: CountryCode = '20'): string | null {
  let digits = toLatinDigits(raw).replace(/[\s\-().]/g, '')
  if (!/^\+?[0-9]+$/.test(digits)) return null
  if (digits.startsWith('+') || digits.startsWith('00')) {
    digits = digits.slice(digits[0] === '+' ? 1 : 2)
  } else {
    const [code, prefixLengths] = selected.split(':')
    if (code === '20') return normalizeEgyptianPhone(digits)
    const lengths = Number(prefixLengths)
    if (digits[0] === '0' && (code === '966' || code === '44' || !(lengths & (1 << digits.length)))) {
      digits = digits.slice(1)
    }
    if (digits.length > 15 || !(lengths & (1 << digits.length))) return null
    digits = code + digits
  }
  if (!/^[1-9][0-9]{6,14}$/.test(digits)) return null
  return digits.startsWith('20') ? normalizeEgyptianPhone(`+${digits}`) : `+${digits}`
}

export function normalizeStoredGuardianPhone(raw: string | null): string | null {
  return raw == null || raw.trim() === '' ? raw : normalizeGuardianPhone(raw) ?? raw
}
