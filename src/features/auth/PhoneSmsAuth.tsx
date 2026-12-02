import { invalidatePrefixes } from '../../lib/invalidate'
import { useEffect, useRef, useState, type FormEvent } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Check, Loader2, Send } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { Field, TextInput } from '../../components/ui/form'
import { normalizeEgyptianPhone } from '../../lib/phone'
import {
  claimTeacherInvites,
  PhoneOtpError,
  phoneOtpErrorMessage,
  requestPhoneSmsOtp,
  verifyPhoneSmsOtp,
} from './api'
import { usePhoneProviderGate } from './hooks'
import {
  clearPhoneVerifyFailures,
  isCompleteOtpCode,
  phoneVerifyWaitSeconds,
  recordPhoneVerifyFailure,
} from './phoneSignIn'
import { t } from '../../i18n'

type Step = 'phone' | 'code'

/** مهلة إعادة الإرسال — تطابق sms_max_frequency المضبوطة في Auth (60 ث) */
const RESEND_SECONDS = 60

/**
 * الدخول/التسجيل برقم الهاتف عبر SMS (بند المالك 10 — 2026-12-02؛
 * docs/PHONE-SIGNIN.md) — لا يُعرَض إلا خلف علم العميل
 * VITE_PHONE_SIGNIN_ENABLED (lib/phone.ts).
 *
 * مصادقة هاتف Supabase الأصلية بقناة SMS عبر مزوّد المشروع،
 * وshouldCreateUser=true: رقم مسجّل = دخول، ورقم جديد = بداية
 * إنشاء حساب — وبعد الجلسة يسقط المستخدم في نفس مسار ما بعد
 * التسجيل الذي يسلكه مسجّل البريد وجوجل (ادعاء دعوات هنا، وإنشاء
 * الملف من شاشة الإكمال عبر RPC البوابة 0057 فبوابة التفعيل
 * 0091 — لا مسار موازٍ). بوابة الإعداد الحية (usePhoneProviderGate)
 * تسبق النموذج: مزوّد غير مفعّل على المشروع = حالة مصممة
 * (errPhoneSignInNotEnabled) لا نموذج يرمي أخطاء خام. محاولات
 * التحقق مخنوقة في العميل بنمط F2 (phoneSignIn.ts).
 */
export function PhoneSmsAuth() {
  const qc = useQueryClient()
  const gate = usePhoneProviderGate()
  const [step, setStep] = useState<Step>('phone')
  const [phoneRaw, setPhoneRaw] = useState('')
  const [phoneE164, setPhoneE164] = useState('')
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)
  // حارس إرسال مكرر (3A-914) — نفس نمط شاشات المصادقة الأخرى
  const busyRef = useRef(false)
  const beginBusy = () => {
    if (busyRef.current) return false
    busyRef.current = true
    setBusy(true)
    return true
  }
  const endBusy = () => {
    busyRef.current = false
    setBusy(false)
  }
  const [error, setError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [resendIn, setResendIn] = useState(0)

  // عدّاد إعادة الإرسال — نفس نمط PhoneAuth (3A-361)
  useEffect(() => {
    if (resendIn <= 0) return
    const id = window.setInterval(() => setResendIn((s) => Math.max(0, s - 1)), 1000)
    return () => window.clearInterval(id)
  }, [resendIn])

  /** رسالة خطأ مصنّفة من مسار SMS — أي خطأ آخر يسقط للرسالة العامة للمرحلة */
  const showError = (err: unknown, phase: 'send' | 'verify') => {
    if (err instanceof PhoneOtpError) {
      setError(phoneOtpErrorMessage(err.kind, phase))
    } else {
      setError(
        phase === 'verify' ? t('auth.errOtpInvalid') : t('auth.errOtpSendFailed'),
      )
    }
  }

  const handleSend = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    setNotice(null)
    const normalized = normalizeEgyptianPhone(phoneRaw)
    if (!normalized) {
      setError(t('auth.errInvalidPhone'))
      return
    }
    if (!beginBusy()) return
    try {
      await requestPhoneSmsOtp(normalized)
      setPhoneE164(normalized)
      setStep('code')
      setCode('')
      setResendIn(RESEND_SECONDS)
      setNotice(t('auth.phoneSmsCodeSentNotice'))
    } catch (err) {
      showError(err, 'send')
    } finally {
      endBusy()
    }
  }

  const handleResend = async () => {
    setError(null)
    if (!beginBusy()) return
    try {
      await requestPhoneSmsOtp(phoneE164)
      setResendIn(RESEND_SECONDS)
      setNotice(t('auth.phoneSmsCodeSentNotice'))
    } catch (err) {
      showError(err, 'send')
    } finally {
      endBusy()
    }
  }

  const handleVerify = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    if (!isCompleteOtpCode(code)) {
      setError(t('auth.errCodeLength'))
      return
    }
    // خنق العميل (مرآة F2): قفل تصاعدي بعد فشل متكرر لنفس الرقم
    // على هذا الجهاز — يُفحص قبل أي نداء شبكة.
    const waitSec = phoneVerifyWaitSeconds(localStorage, phoneE164, Date.now())
    if (waitSec > 0) {
      setError(t('auth.errLoginThrottled', { seconds: waitSec }))
      return
    }
    if (!beginBusy()) return
    try {
      const { userId } = await verifyPhoneSmsOtp(phoneE164, code)
      clearPhoneVerifyFailures(localStorage, phoneE164)
      if (userId) {
        // نفس عقد ما بعد دخول البريد في LoginPage — الفشل هنا لا
        // يمنع الدخول: إنشاء الملف/استكماله تستكمله شاشة الإكمال.
        try {
          await claimTeacherInvites()
        } catch {
          // تجاهل: لا دعوات أو ستُدّعى في دخول قادم
        }
        await invalidatePrefixes(qc, ['current-teacher'])
      }
      // تغيّر الجلسة في AuthProvider يعيد التوجيه من LoginPage تلقائياً
    } catch (err) {
      recordPhoneVerifyFailure(localStorage, phoneE164, Date.now())
      showError(err, 'verify')
    } finally {
      endBusy()
    }
  }

  // بوابة الإعداد: الفحص لم يحسم بعد — حالة تحميل هادئة بلا نموذج
  if (gate === 'checking') {
    return (
      <p className="text-muted text-[13.5px] text-center py-4 m-0">
        <Loader2 size={18} className="animate-spin inline-block" /> {t('auth.verifying')}
      </p>
    )
  }

  // مزوّد الهاتف غير مفعّل على المشروع: حالة مصممة لا خطأ خام —
  // الدخول بالإيميل يبقى الطريق الشغال (قاعدة المالك 18:06)
  if (gate === 'unavailable') {
    return (
      <div>
        <p className="bg-soft text-primary text-[13.5px] rounded-xl px-3 py-2 mb-3 mt-0">
          {t('auth.errPhoneSignInNotEnabled')}
        </p>
        <p className="text-muted text-[12px] mt-1.5 mb-0 text-center">
          {t('auth.phoneEmailFallbackHint')}
        </p>
      </div>
    )
  }

  return (
    <div>
      {notice && (
        <p className="bg-soft text-primary text-[13.5px] rounded-xl px-3 py-2 mb-3 mt-0">{notice}</p>
      )}
      {error && (
        <p className="bg-bad-soft text-bad-text text-[13.5px] font-semibold rounded-xl px-3 py-2 mb-3 mt-0" role="alert">
          {error}
        </p>
      )}

      {step === 'phone' ? (
        <form noValidate onSubmit={handleSend}>
          <Field label={t('auth.phoneNumberLabel')}>
            <TextInput
              type="tel"
              dir="ltr"
              autoComplete="tel"
              inputMode="tel"
              placeholder={t('auth.phoneNumberPlaceholder')}
              value={phoneRaw}
              onChange={(e) => setPhoneRaw(e.target.value)}
              required
            />
          </Field>
          <Button full type="submit" disabled={busy} aria-busy={busy}>
            <Send size={18} />
            {busy ? t('auth.sendingCode') : t('auth.phoneSmsSendCode')}
          </Button>
          <p className="text-muted text-[12px] mt-3 mb-0 text-center">{t('auth.phoneSmsSignupNote')}</p>
          <p className="text-muted text-[12px] mt-1.5 mb-0 text-center">
            {t('auth.phoneEmailFallbackHint')}
          </p>
        </form>
      ) : (
        <form noValidate onSubmit={handleVerify}>
          <Field label={t('auth.codeLabel')}>
            <TextInput
              type="text"
              dir="ltr"
              autoComplete="one-time-code"
              inputMode="numeric"
              placeholder="••••••"
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
              required
            />
          </Field>
          <Button full type="submit" disabled={busy} aria-busy={busy}>
            <Check size={18} />
            {busy ? t('auth.verifying') : t('auth.verifyCode')}
          </Button>
          <div className="flex items-center justify-between mt-3">
            <button
              type="button"
              onClick={() => {
                setStep('phone')
                setError(null)
                setNotice(null)
              }}
              className="bg-transparent border-0 cursor-pointer text-primary font-bold text-[13.5px]"
            >
              {t('auth.changeNumber')}
            </button>
            {resendIn > 0 ? (
              <span className="text-muted text-[13.5px]">{t('auth.resendIn', { seconds: resendIn })}</span>
            ) : (
              <button
                type="button"
                onClick={handleResend}
                disabled={busy}
                className="bg-transparent border-0 cursor-pointer text-primary font-bold text-[13.5px]"
              >
                {t('auth.resendCode')}
              </button>
            )}
          </div>
        </form>
      )}
    </div>
  )
}
