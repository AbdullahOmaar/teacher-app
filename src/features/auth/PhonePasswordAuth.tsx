import { useState, type FormEvent } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Button } from '../../components/ui/Button'
import { Field, TextInput } from '../../components/ui/form'
import { normalizeEgyptianPhone } from '../../lib/phone'
import { invalidatePrefixes } from '../../lib/invalidate'
import { t } from '../../i18n'
import {
  claimTeacherInvites,
  createTeacherProfileViaRpc,
  signInWithPhonePassword,
  signUpWithPhonePassword,
} from './api'

type PhoneMode = 'signin' | 'signup'

/**
 * الدخول والتسجيل برقم الهاتف + كلمة مرور — بلا SMS وبلا مزوّد
 * (قرار المالك 2026-12-11). الرقم يُطبَّع إلى E.164 في العميل قبل أي
 * طلب، ويُشتق منه بريد داخلي في طبقة الـAPI وحدها؛ البريد المشتق لا
 * يظهر في أي حقل ولا في أي رسالة هنا.
 *
 * التسجيل يمرّ بنفس عقد الإيميل: ادعاء دعوات معلّقة ثم إنشاء ملف
 * المدرس عبر نفس RPC (بالرقم في p_phone) — فلا مسار حساب ثانٍ.
 * الاستعادة بلا SMS مستحيلة عملياً، فالمعروض «كلّم الأدمن» صراحةً.
 */
export function PhonePasswordAuth() {
  const qc = useQueryClient()
  const [mode, setMode] = useState<PhoneMode>('signin')
  const [phoneRaw, setPhoneRaw] = useState('')
  const [password, setPassword] = useState('')
  const [displayName, setDisplayName] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)

  const switchMode = (next: PhoneMode) => {
    setMode(next)
    setError(null)
    setNotice(null)
  }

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
      if (mode === 'signin') {
        await signInWithPhonePassword(phoneE164, password)
        setNotice(t('auth.phonePasswordSigningIn'))
      } else {
        const result = await signUpWithPhonePassword(phoneE164, password, displayName)
        if (result.hasSession) {
          try {
            await claimTeacherInvites()
          } catch {
            /* الادعاء ليس شرطاً لإنشاء الملف */
          }
          try {
            await createTeacherProfileViaRpc(displayName.trim(), phoneE164)
          } catch {
            /* شاشة الإعداد تكمل الإنشاء بعد الدخول */
          }
          invalidatePrefixes(qc, ['current-teacher'])
        }
        setNotice(t('auth.phonePasswordCreated'))
      }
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
      <div className="flex bg-soft rounded-xl p-1 mb-4" role="tablist" aria-label={t('auth.authTabsLabel')}>
        <button
          type="button"
          role="tab"
          aria-selected={mode === 'signin'}
          onClick={() => switchMode('signin')}
          className={`flex-1 min-h-[44px] rounded-xl border-0 cursor-pointer font-bold text-[14px] ${
            mode === 'signin' ? 'bg-card text-primary shadow-card' : 'bg-transparent text-muted'
          }`}
        >
          {t('auth.signInTab')}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={mode === 'signup'}
          onClick={() => switchMode('signup')}
          className={`flex-1 min-h-[44px] rounded-xl border-0 cursor-pointer font-bold text-[14px] ${
            mode === 'signup' ? 'bg-card text-primary shadow-card' : 'bg-transparent text-muted'
          }`}
        >
          {t('auth.signUpTab')}
        </button>
      </div>

      {mode === 'signup' && (
        <Field label={t('auth.teacherNameLabel')}>
          <TextInput
            type="text"
            placeholder={t('auth.teacherNamePlaceholder')}
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            required
          />
        </Field>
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
          autoComplete={mode === 'signin' ? 'current-password' : 'new-password'}
          placeholder={t('auth.passwordPlaceholder')}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          required
        />
      </Field>

      <Button full type="submit" disabled={busy} aria-busy={busy}>
        {busy
          ? t('auth.phonePasswordBusy')
          : mode === 'signin'
            ? t('auth.phonePasswordSignInCta')
            : t('auth.phonePasswordSignUpCta')}
      </Button>

      <p className="text-muted text-[12px] mt-3 mb-0 text-center">{t('auth.phonePasswordRecoveryNote')}</p>
    </form>
  )
}
