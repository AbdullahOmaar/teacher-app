import { useState, type FormEvent } from 'react'
import { Button } from '../../components/ui/Button'
import { Field, TextInput } from '../../components/ui/form'
import { normalizeEgyptianPhone } from '../../lib/phone'
import { t } from '../../i18n'
import { signInWithPhonePassword } from './api'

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
export function PhonePasswordAuth() {
  const [phoneRaw, setPhoneRaw] = useState('')
  const [password, setPassword] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)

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
      const raw = err instanceof Error ? err.message : ''
      // «بيانات الدخول غير صحيحة» صيغة بريد؛ في مسار الرقم تظهر بصيغة الرقم
      const isCreds = /كلمة المرور غير صحيحة|Invalid login credentials/i.test(raw)
      setError(isCreds ? t('auth.errPhonePasswordWrong') : raw || t('auth.errPhonePasswordFailed'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <form noValidate onSubmit={handleSubmit}>
      {notice && (
        <p className="bg-soft text-primary text-[13.5px] rounded-xl px-3 py-2 mb-3 mt-0">{notice}</p>
      )}
      {error && (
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

      <Button full type="submit" disabled={busy} aria-busy={busy}>
        {busy ? t('auth.phonePasswordBusy') : t('auth.phonePasswordSignInCta')}
      </Button>

      {/* لا رابط «حساب جديد» هنا بقصد: إنشاء حساب برقم وحده أُزيل
          (2026-12-12). التسجيل من تاب البريد. */}
      <p className="text-muted text-[12px] mt-3 mb-0 text-center">{t('auth.phonePasswordRecoveryNote')}</p>
    </form>
  )
}
