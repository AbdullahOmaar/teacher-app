import { useEffect, useState, type FormEvent } from 'react'
import { Button } from '../../components/ui/Button'
import { Field, TextInput } from '../../components/ui/form'
import { normalizeEgyptianPhone } from '../../lib/phone'
import { t } from '../../i18n'
import { PhoneRateLimitError, signInWithPhonePassword } from './api'

/**
 * الدخول برقم الهاتف + كلمة مرور — بلا SMS وبلا مزوّد (قرار المالك
 * 2026-12-11). الرقم يُطبَّع إلى E.164 في العميل قبل أي طلب، ويُشتق
 * منه بريد داخلي في طبقة الـAPI وحدها؛ البريد المشتق لا يظهر في أي
 * حقل ولا في أي رسالة هنا.
 *
 * 2026-12-12 (طلب المالك 06:00): **إنشاء الحساب بالرقم وحده أُزيل**.
 * التسجيل بقى من تاب البريد حصراً (إيميل مطلوب + رقم اختياري)، وهذا
 * المكوّن صار **دخولاً فقط** — والحسابات التي سُجّلت بالرقم قبل
 * التغيير تظل تدخل برقمها وكلمة مرورها كما هي.
 *
 * الاستعادة بلا SMS مستحيلة عملياً، فالمعروض «كلّم الأدمن» صراحةً.
 */
/** مفتاح جلسة التبريد — عشان العدّاد يفضل صح لو المستخدم ساب الشاشة ورجع */
const COOLDOWN_KEY = 'mister.phoneLoginCooldownUntil'

/** ٦٠٠ ثانية → «10:00» */
function formatClock(totalSeconds: number): string {
  const safe = Math.max(0, Math.floor(totalSeconds))
  const m = Math.floor(safe / 60)
  const s = safe % 60
  return `${m}:${String(s).padStart(2, '0')}`
}

function remainingCooldown(): number {
  try {
    const until = Number(sessionStorage.getItem(COOLDOWN_KEY) ?? 0)
    if (!Number.isFinite(until) || until <= 0) return 0
    return Math.max(0, Math.ceil((until - Date.now()) / 1000))
  } catch {
    return 0
  }
}

export function PhonePasswordAuth() {
  const [phoneRaw, setPhoneRaw] = useState('')
  const [password, setPassword] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [cooldown, setCooldown] = useState<number>(remainingCooldown)

  // عدّاد تنازلي حي — الزرار بيرجع لوحده أول ما يوصل صفر
  useEffect(() => {
    if (cooldown <= 0) {
      try {
        sessionStorage.removeItem(COOLDOWN_KEY)
      } catch {
        // الجلسة مش متاحة (تصفح خاص) — العدّاد في الذاكرة كفاية
      }
      return
    }
    const id = window.setTimeout(() => setCooldown(cooldown - 1), 1000)
    return () => window.clearTimeout(id)
  }, [cooldown])

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    setNotice(null)
    const phoneE164 = normalizeEgyptianPhone(phoneRaw)
    if (!phoneE164) {
      setError(t('auth.errInvalidPhone'))
      return
    }
    if (password.length < 8) {
      setError(t('auth.errPhonePasswordShort'))
      return
    }
    if (busy) return
    setBusy(true)
    try {
      await signInWithPhonePassword(phoneE164, password)
      setNotice(t('auth.phonePasswordSigningIn'))
    } catch (err) {
      if (err instanceof PhoneRateLimitError) {
        const until = Date.now() + err.retryAfterSeconds * 1000
        try {
          sessionStorage.setItem(COOLDOWN_KEY, String(until))
        } catch {
          // مش مشكلة — العدّاد شغال في الذاكرة
        }
        setCooldown(err.retryAfterSeconds)
      } else {
        const raw = err instanceof Error ? err.message : ''
        // «بيانات الدخول غير صحيحة» صيغة بريد؛ في مسار الرقم تظهر بصيغة الرقم
        const isCreds = /كلمة المرور غير صحيحة|Invalid login credentials/i.test(raw)
        setError(isCreds ? t('auth.errPhonePasswordWrong') : raw || t('auth.errPhonePasswordFailed'))
      }
    } finally {
      setBusy(false)
    }
  }

  return (
    <form noValidate onSubmit={handleSubmit}>
      {notice && (
        <p className="bg-soft text-primary text-[13.5px] rounded-xl px-3 py-2 mb-3 mt-0">{notice}</p>
      )}
      {cooldown > 0 && (
        <p className="bg-bad-soft text-bad-text text-[13.5px] font-semibold rounded-xl px-3 py-2 mb-3 mt-0" role="alert">
          {t('auth.errPhonePasswordTooMany', { time: formatClock(cooldown) })}
        </p>
      )}
      {error && cooldown <= 0 && (
        <p className="bg-bad-soft text-bad-text text-[13.5px] font-semibold rounded-xl px-3 py-2 mb-3 mt-0" role="alert">
          {error}
        </p>
      )}

      <Field label={t('auth.phoneNumberLabel')}>
        <TextInput
          type="tel"
          dir="ltr"
          inputMode="tel"
          autoComplete="tel"
          placeholder={t('auth.phoneNumberPlaceholder')}
          value={phoneRaw}
          onChange={(e) => setPhoneRaw(e.target.value)}
          required
        />
      </Field>

      <Field label={t('auth.passwordLabel')}>
        <TextInput
          type="password"
          dir="ltr"
          autoComplete="current-password"
          placeholder={t('auth.passwordPlaceholder')}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          required
        />
      </Field>

      <Button full type="submit" disabled={busy || cooldown > 0} aria-busy={busy}>
        {busy ? t('auth.phonePasswordBusy') : t('auth.phonePasswordSignInCta')}
      </Button>

      {/* لا رابط «حساب جديد» هنا بقصد: إنشاء حساب برقم وحده أُزيل
          (2026-12-12). التسجيل من تاب البريد. */}
      <p className="text-muted text-[12px] mt-3 mb-0 text-center">{t('auth.phonePasswordRecoveryNote')}</p>
    </form>
  )
}
