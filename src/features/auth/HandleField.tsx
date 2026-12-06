import { useEffect, useRef, useState } from 'react'
import { AtSign, Check, Loader2, X } from 'lucide-react'
import { Field, TextInput } from '../../components/ui/form'
import { t } from '../../i18n'
import {
  isReservedHandle,
  isValidHandle,
  type HandleAvailabilityReason,
} from '../../lib/handle'
import { checkHandleAvailability } from './api'

// ===========================================================================
// منتقي اسم المستخدم (0085) — حقل مشترك بين التسجيل وشاشة الإكمال:
// إدخال كما يُكتب بلا نزع صامت (MR-D42) + اقتراحات جاهزة + فحص إتاحة
// خادمي مُبطّأ. الخادم هو الحاكم الأخير عند الادعاء؛ الفحص هنا للإرشاد
// الفوري. غياب دالة الفحص (0085 غير مطبّقة) = حالة «نائمة»: الحقل يختفي
// كلياً من الأسطح (المنتقي لا يعرض حالة كاذبة أبداً).
// ===========================================================================

/** حالة فحص الإتاحة كما تراها الأسطح */
export type HandleCheckState =
  | { kind: 'idle' }
  | { kind: 'invalid' }
  | { kind: 'reserved' }
  | { kind: 'checking' }
  | { kind: 'taken' }
  | { kind: 'ready'; reason: HandleAvailabilityReason }
  /** دالة الفحص غائبة (قبل 0085) — الميزة نائمة */
  | { kind: 'dormant' }
  /** فشل شبكة عابر — الادعاء الخادمي عند الإرسال هو الحكم */
  | { kind: 'unknown' }

const CHECK_DEBOUNCE_MS = 400

/** فحص إتاحة مُبطّأ: تحقق محلي فوري (صيغة/محجوز) ثم سؤال الخادم */
export function useHandleAvailability(raw: string): HandleCheckState {
  const [state, setState] = useState<HandleCheckState>({ kind: 'idle' })
  const seqRef = useRef(0)

  useEffect(() => {
    // القيمة كما يراها المستخدم حرفياً — بلا قصّ ولا نزع (MR-D42):
    // أي حرف خارج الصيغة يجعل الحالة «invalid» هنا مع الرسالة العربية،
    // بدل أن يختفي صامتاً ويُفحص نصّ مختلف عمّا في الحقل.
    const handle = raw
    if (!handle) {
      setState({ kind: 'idle' })
      return
    }
    if (!isValidHandle(handle)) {
      setState({ kind: 'invalid' })
      return
    }
    if (isReservedHandle(handle)) {
      setState({ kind: 'reserved' })
      return
    }
    setState({ kind: 'checking' })
    const seq = ++seqRef.current
    const timer = setTimeout(() => {
      checkHandleAvailability(handle)
        .then((res) => {
          if (seqRef.current !== seq) return
          if (res === null) {
            setState({ kind: 'dormant' })
          } else if (res.available) {
            setState({ kind: 'ready', reason: res.reason })
          } else if (res.reason === 'reserved') {
            setState({ kind: 'reserved' })
          } else if (res.reason === 'invalid') {
            setState({ kind: 'invalid' })
          } else {
            setState({ kind: 'taken' })
          }
        })
        .catch(() => {
          // مصير واضح: فشل الفحص لا يحكم بشيء — الادعاء عند الإرسال
          // يرجع بسبب الخادم الحقيقي إن وُجد.
          if (seqRef.current === seq) setState({ kind: 'unknown' })
        })
    }, CHECK_DEBOUNCE_MS)
    return () => clearTimeout(timer)
  }, [raw])

  return state
}

/** نص/لون حالة الفحص — null = لا سطر حالة (idle/checking handled inline) */
function statusLine(state: HandleCheckState): {
  text: string
  tone: 'ok' | 'bad' | 'muted'
} | null {
  switch (state.kind) {
    case 'checking':
      return { text: t('auth.handleChecking'), tone: 'muted' }
    case 'ready':
      return state.reason === 'own_released'
        ? { text: t('auth.handleOwnReleased'), tone: 'ok' }
        : { text: t('auth.handleAvailable'), tone: 'ok' }
    case 'taken':
      return { text: t('auth.handleTaken'), tone: 'bad' }
    case 'reserved':
      return { text: t('auth.handleReserved'), tone: 'bad' }
    case 'invalid':
      return { text: t('auth.handleInvalid'), tone: 'bad' }
    default:
      return null
  }
}

export function HandleField({
  value,
  onChange,
  suggestions,
  onCheckChange,
  disabled,
}: {
  value: string
  onChange: (next: string) => void
  /** اقتراحات جاهزة (من الاسم/البريد) — تُعرض كشرائح قابلة للضغط */
  suggestions?: string[]
  onCheckChange?: (state: HandleCheckState) => void
  /** مقفول (MR-D121): الحساب غير مفعّل وبوابة 0091 ترفض الحفظ —
      لا نعرض اقتراحات ولا سطر فحص ولا نُشغّل طلب إتاحة أصلاً */
  disabled?: boolean
}) {
  const check = useHandleAvailability(disabled ? '' : value)

  useEffect(() => {
    onCheckChange?.(check)
  }, [check, onCheckChange])

  // الميزة نائمة قبل تطبيق 0085: لا حقل إطلاقاً (لا حالة كاذبة)
  if (check.kind === 'dormant') return null

  const line = statusLine(check)

  return (
    <div>
      <Field label={t('auth.handleLabel')}>
        <div className="relative">
          {!disabled && (
            <AtSign
              size={16}
              className="absolute top-1/2 -translate-y-1/2 start-3 text-muted pointer-events-none"
            />
          )}
          <TextInput
            dir="ltr"
            autoComplete="username"
            placeholder={disabled ? undefined : t('auth.handlePlaceholder')}
            value={value}
            onChange={(e) => onChange(e.target.value.toLowerCase())}
            disabled={disabled}
            className="ps-9"
          />
          <span className="absolute top-1/2 -translate-y-1/2 end-3 pointer-events-none">
            {check.kind === 'checking' ? (
              <Loader2 size={16} className="animate-spin text-muted" />
            ) : check.kind === 'ready' ? (
              <Check size={16} className="text-ok-text" />
            ) : check.kind === 'taken' ||
              check.kind === 'reserved' ||
              check.kind === 'invalid' ? (
              <X size={16} className="text-bad-text" />
            ) : null}
          </span>
        </div>
      </Field>
      {disabled ? null : line ? (
        <p
          className={`text-[12.5px] mt-1 mb-2 ${
            line.tone === 'ok'
              ? 'text-ok-text'
              : line.tone === 'bad'
                ? 'text-bad-text'
                : 'text-muted'
          }`}
          role={line.tone === 'bad' ? 'alert' : undefined}
        >
          {line.text}
        </p>
      ) : (
        <p className="text-muted text-[12.5px] mt-1 mb-2">{t('auth.handleHint')}</p>
      )}
      {!disabled && suggestions && suggestions.length > 0 && (
        <div className="flex flex-wrap items-center gap-1.5 mb-3">
          <span className="text-muted text-[12.5px]">
            {t('auth.handleSuggestionsLabel')}
          </span>
          {suggestions.map((s) => (
            <button
              key={s}
              type="button"
              dir="ltr"
              onClick={() => onChange(s)}
              className={`min-h-[36px] px-2.5 rounded-full border text-[12.5px] cursor-pointer ${
                value === s
                  ? 'border-primary text-primary bg-soft font-bold'
                  : 'border-border text-muted bg-transparent'
              }`}
            >
              @{s}
            </button>
          ))}
        </div>
      )}
    </div>
  )
}
