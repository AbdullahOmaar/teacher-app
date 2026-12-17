import { useId, useMemo } from 'react'
import { getLocale, t } from '../../i18n'
import { normalizeGuardianPhone, type CountryCode } from '../../lib/guardianPhone'
import { countries } from '../../lib/guardianDialingData'
import { FieldError, Select, TextInput } from './form'

interface Props {
  label: string
  value: string
  country: CountryCode
  onChange: (value: string) => void
  onCountryChange: (country: CountryCode) => void
  error?: string
}

export function GuardianPhoneField({ label, value, country, onChange, onCountryChange, error }: Props) {
  const id = useId()
  const locale = getLocale()
  const countriesList = useMemo(() => {
    const names = new Intl.DisplayNames([locale], { type: 'region' })
    return countries.split(',').map(row => {
      const [region, dial, lengths] = row.split(':')
      return { region, dial, value: `${dial}:${lengths}:${region}`, name: names.of(region) ?? region }
    }).sort((a, b) => a.name.localeCompare(b.name, locale))
  }, [locale])
  const explicit = /^[+]|^00/.test(value.trimStart()) && normalizeGuardianPhone(value)
  const suppliedDial = country.split(':')[0]
  const inferred = explicit && !explicit.startsWith(`+${suppliedDial}`)
    ? countriesList.find(({ dial, region }) => explicit.startsWith(`+${dial}`) && (dial !== '44' || region === 'GB'))
    : null
  const active = inferred ?? countriesList.find(x => x.value === country) ?? countriesList.find(x => x.dial === suppliedDial)
  return (
    <div className="mb-3">
      <label htmlFor={id} className="block text-[13.5px] leading-[1.7] text-muted font-semibold mb-1">{label}</label>
      <div className="grid grid-cols-[minmax(0,9rem)_minmax(0,1fr)] gap-2">
        <Select value={active?.value ?? country} onChange={e => onCountryChange(e.target.value)} aria-label={t('students.guardianCountryCode')}>
          {countriesList.map(({ region, name, dial, value }) => <option key={region} value={value}>{name} (+{dial})</option>)}
        </Select>
        <TextInput id={id} type="tel" dir="ltr" value={value} onChange={e => {
          const typed = e.target.value
          if (inferred) onCountryChange(inferred.value)
          onChange(typed)
        }}
          placeholder={!active || active.dial === '20' ? '01xxxxxxxxx' : `+${active.dial} …`}
          autoComplete="tel" aria-invalid={error ? true : undefined} aria-describedby={error ? `${id}-error` : undefined} />
      </div>
      {error ? <div id={`${id}-error`}><FieldError message={error} /></div> : null}
    </div>
  )
}
