import { useEffect, useId, useMemo, useRef, useState, type KeyboardEvent } from 'react'
import { ChevronDown } from 'lucide-react'
import { getLocale, t } from '../../i18n'
import { normalizeGuardianPhone, type CountryCode } from '../../lib/guardianPhone'
import { countries } from '../../lib/guardianDialingData'
import { toLatinDigits } from '../../lib/phone'
import { FieldError, TextInput } from './form'

interface Props {
  label: string
  value: string
  country: CountryCode
  onChange: (value: string) => void
  onCountryChange: (country: CountryCode) => void
  error?: string
}

function foldCountryName(name: string) {
  return name.toLowerCase().normalize('NFKD').replace(/\p{Mark}/gu, '').replace(/\u0649/g, '\u064A')
}

export function GuardianPhoneField({ label, value, country, onChange, onCountryChange, error }: Props) {
  const id = useId()
  const locale = getLocale()
  const trigger = useRef<HTMLButtonElement>(null)
  const list = useRef<HTMLDivElement>(null)
  const panel = useRef<HTMLDivElement>(null)
  const [open, setOpen] = useState(false)
  const [search, setSearch] = useState('')
  const [cursor, setCursor] = useState(0)
  useEffect(() => {
    if (!open) return
    // scrollIntoView غير موجودة في jsdom (وبعض البيئات القديمة) — استدعاء
    // محروس بدل رمي خطأ غير ملتقط من داخل rAF
    const frame = requestAnimationFrame(() => panel.current?.scrollIntoView?.({ block: 'center' }))
    return () => cancelAnimationFrame(frame)
  }, [open])
  const countriesList = useMemo(() => {
    const names = new Intl.DisplayNames([locale], { type: 'region' })
    const english = locale === 'en' ? names : new Intl.DisplayNames(['en'], { type: 'region' })
    return countries.split(',').map(row => {
      const [region, dial, lengths] = row.split(':')
      const name = names.of(region) ?? region
      return { region, dial, value: `${dial}:${lengths}:${region}`, name, terms: foldCountryName(`${name} ${english.of(region)}`) }
    }).sort((a, b) => a.name.localeCompare(b.name, locale))
  }, [locale])
  const explicit = /^[+]|^00/.test(value.trimStart()) && normalizeGuardianPhone(value)
  const suppliedDial = country.split(':')[0]
  const inferred = explicit && !explicit.startsWith(`+${suppliedDial}`)
    ? countriesList.find(({ dial, region }) => explicit.startsWith(`+${dial}`) && (dial !== '44' || region === 'GB'))
    : null
  const active = inferred ?? countriesList.find(x => x.value === country) ?? countriesList.find(x => x.dial === suppliedDial)
  const query = toLatinDigits(search.trim())
  const dialQuery = query.replace(/^(\+|00)/, '')
  const matches = /^\+?\d+$/.test(query)
    ? countriesList.filter(x => x.dial.startsWith(dialQuery))
    : query ? countriesList.filter(x => x.terms.includes(foldCountryName(query))) : countriesList
  const choose = (next: CountryCode) => {
    onCountryChange(next)
    setOpen(false)
    trigger.current?.focus()
  }
  const onSearchKey = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'Escape') {
      event.stopPropagation()
      setOpen(false)
      trigger.current?.focus()
    } else if (event.key === 'Enter') {
      event.preventDefault()
      if (matches[cursor]) choose(matches[cursor].value)
    } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault()
      const next = Math.max(0, Math.min(matches.length - 1, cursor + (event.key === 'ArrowDown' ? 1 : -1)))
      setCursor(next)
      list.current?.children.item(next)?.scrollIntoView?.({ block: 'nearest' })
    }
  }
  return (
    <div className="mb-3" onBlur={event => {
      if (event.relatedTarget && !event.currentTarget.contains(event.relatedTarget as Node)) setOpen(false)
    }}>
      <label htmlFor={id} className="block text-[13.5px] leading-[1.7] text-muted font-semibold mb-1">{label}</label>
      <div className="grid grid-cols-[minmax(0,9rem)_minmax(0,1fr)] gap-2">
        <button ref={trigger} type="button" aria-expanded={open} aria-controls={`${id}-picker`}
          aria-label={`${t('students.guardianCountryCode')}: ${active?.name ?? ''} +${active?.dial ?? suppliedDial}`}
          className="flex min-h-[52px] min-w-0 items-center gap-1.5 rounded-xl border border-border-interactive bg-card px-2 text-start text-[13.5px] focus:ring-2 focus:ring-primary-d/35"
          onClick={() => { setSearch(''); setCursor(0); setOpen(!open) }}>
          <span className="min-w-0 flex-1 truncate" title={active?.name}>{active?.name}</span>
          <bdi className="shrink-0 font-semibold">+{active?.dial ?? suppliedDial}</bdi>
          <ChevronDown size={14} className="shrink-0 text-muted" aria-hidden="true" />
        </button>
        <TextInput id={id} type="tel" dir="ltr" value={value} onFocus={() => setOpen(false)} onChange={e => {
          const typed = e.target.value
          if (inferred) onCountryChange(inferred.value)
          onChange(typed)
        }}
          placeholder={!active || active.dial === '20' ? '01xxxxxxxxx' : `+${active.dial} …`}
          autoComplete="tel" aria-invalid={error ? true : undefined} aria-describedby={error ? `${id}-error` : undefined} />
        {open && <div ref={panel} id={`${id}-picker`} className="col-span-2 min-w-0 rounded-xl border border-border-interactive bg-card p-2">
          <TextInput autoFocus type="search" role="combobox" value={search}
            aria-label={t('students.guardianCountrySearch')} placeholder={t('students.guardianCountrySearch')}
            aria-expanded="true" aria-controls={`${id}-countries`} aria-autocomplete="list"
            aria-activedescendant={matches[cursor] ? `${id}-${matches[cursor].region}` : undefined}
            onKeyDown={onSearchKey} onChange={event => { setSearch(event.target.value); setCursor(0); if (list.current) list.current.scrollTop = 0 }} />
          <div ref={list} id={`${id}-countries`} role="listbox" aria-label={t('students.guardianCountryCode')}
            className="mt-1 max-h-44 overflow-y-auto overscroll-contain">
            {matches.map(({ region, name, dial, value }, index) =>
              <button key={region} id={`${id}-${region}`} type="button" role="option" tabIndex={-1}
                aria-selected={value === active?.value} onMouseDown={event => event.preventDefault()} onClick={() => choose(value)}
                className={`flex min-h-11 w-full items-center justify-between gap-3 rounded-lg px-3 text-start text-[14px] hover:bg-soft ${index === cursor ? 'bg-soft' : ''}`}>
                <span>{name}</span><bdi className="shrink-0 font-semibold text-primary">+{dial}</bdi>
              </button>)}
          </div>
          {!matches.length && <p role="status" className="my-1 px-3 text-[13.5px] text-muted">{t('students.guardianCountryNoMatch')}</p>}
        </div>}
      </div>
      {error ? <div id={`${id}-error`}><FieldError message={error} /></div> : null}
    </div>
  )
}
