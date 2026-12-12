import { invalidatePrefixes } from '../../lib/invalidate'
import { useState, type FormEvent } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Check, GraduationCap } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { Field, TextInput } from '../../components/ui/form'
import { useAuth } from '../../lib/useAuth'
import {
  ensureTeacherProfile,
  isMissingRpcFunction,
  onboardingPrefill,
  setTeacherHandle,
} from './api'
import { HandleField, type HandleCheckState } from './HandleField'
import { savePendingHandle } from './pendingHandle'
import { isActivationError } from '../../lib/activationGate'
import { normalizeHandleInput, suggestHandles } from '../../lib/handle'
import { t } from '../../i18n'

/**
 * شاشة إكمال الإعداد (Onboarding): تظهر لمستخدم مسجل دخوله لكن لا يوجد
 * له صف teachers بعد — غالباً لأن تأكيد البريد أجّل إنشاء الملف، أو
 * الحساب أُنشئ قبل بناء خطوة Auth. تُنشئ صف المدرس + إعداداته
 * الافتراضية بمعرّف المستخدم الحالي فقط (متوافق مع RLS).
 */
export function Onboarding() {
  const { user, signOut } = useAuth()
  const qc = useQueryClient()
  // التعبئة من بيانات الحساب (3A-931): display_name لمسجّل الإيميل،
  // وfull_name/name لحساب جوجل، والرقم من البيانات أو هوية الحساب
  // نفسها لحسابات الهاتف (P5-3) — نفس الشاشة لكل المصادر
  const prefill = onboardingPrefill(user)

  const [displayName, setDisplayName] = useState(prefill.displayName)
  const [phone, setPhone] = useState(prefill.phone)
  // اسم المستخدم (0085): اقتراح أولي من البريد/الاسم — الادعاء صراحةً
  // بعد إنشاء الملف وسبب رفضه يظهر هنا قبل الدخول (لا دخول باسم فاشل)
  const suggestions = suggestHandles(displayName, user?.email ?? '')
  const [handle, setHandle] = useState(() => suggestions[0] ?? '')
  const [handleCheck, setHandleCheck] = useState<HandleCheckState>({ kind: 'idle' })
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [pendingNote, setPendingNote] = useState<string | null>(null)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!user) return
    if (!displayName.trim()) {
      setError(t('auth.nameRequired'))
      return
    }
    // OS-42 (قرار المالك 2026-12-11): اسم المستخدم إجباري قبل الإرسال —
    // الحساب ما يتعملش أصلاً بلا اسم، فالفحص هنا قبل أي إنشاء.
    if (!handle.trim()) {
      setError(t('auth.handleRequired'))
      return
    }
    // رفض محلي قاطع قبل أي إنشاء: الاسم بصيغة باطلة أو محجوز لا يُرسَل
    if (handle && handleCheck.kind === 'invalid') {
      setError(t('auth.handleInvalid'))
      return
    }
    if (handle && handleCheck.kind === 'reserved') {
      setError(t('auth.handleReserved'))
      return
    }
    if (handle && handleCheck.kind === 'taken') {
      setError(t('auth.handleTaken'))
      return
    }
    setError(null)
    setBusy(true)
    try {
      // (D121/0115) الاسم بيتمرّر مع الإنشاء نفسه — بيتحفظ في الصف قبل
      // التفعيل، فمفيش داعي لخطوة الادعاء المنفصلة لو رجع الاسم محفوظاً.
      const teacher = await ensureTeacherProfile(user.id, displayName, phone || null, handle || null)
      if (handle && teacher.handle !== normalizeHandleInput(handle)) {
        try {
          await setTeacherHandle(teacher.id, handle)
        } catch (err) {
          // 0085 غير مطبّقة بعد = الميزة نائمة: الدخول يكمل بلا اسم،
          // وأي رفض حقيقي (اتّخد في سباق) يبقي المستخدم هنا ليختار
          // غيره — الملف نفسه قائم والادعاء آمن التكرار.
          // 0091 (D121): الحساب الجديد غير مفعّل فترفض البوابة كتابة الاسم.
          // لا نرمي خطأً عاماً يضيّع اختياره: نحفظ الاسم معلّقاً ونطبّقه
          // أوتوماتيك عند التفعيل، ونقول له الحقيقة صراحة.
          // setTeacherHandle يترجم رفض البوابة إلى نص التفعيل قبل الرمي،
          // فنفحص الشكلين: علّامة الخادم الخام والنص المصمَّم المترجم.
          if (
            isActivationError(err) ||
            (err instanceof Error && err.message === t('common.accountNotActivated'))
          ) {
            savePendingHandle(teacher.id, handle)
            setPendingNote(t('auth.handlePendingActivation', { handle: normalizeHandleInput(handle) }))
          } else if (!isMissingRpcFunction(err as { code?: string; message?: string })) {
            throw err
          }
        }
      }
      await invalidatePrefixes(qc, ['current-teacher'])
    } catch (err) {
      setError(err instanceof Error ? err.message : t('auth.profileCreateFailed'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Card className="text-center py-6">
      <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
        <GraduationCap size={28} />
      </div>
      <div className="type-section mb-1">{t('auth.onboardingTitle')}</div>
      <p className="text-muted text-[13.5px] mb-4">
        {/* البريد داخل جملة عربية: عزل اتجاه (bdi + dir=ltr) حتى لا
            ينكسر ترتيب أجزائه عبر الأسطر (تدقيق أول استخدام — M2) */}
        {t('auth.onboardingBodyBefore')}
        <bdi dir="ltr">{user?.email ?? user?.phone ?? ''}</bdi>
        {t('auth.onboardingBodyAfter')}
      </p>
      {error && (
        <p className="bg-bad-soft text-bad-text text-[13.5px] rounded-xl px-3 py-2 mb-3" role="alert">
          {error}
        </p>
      )}
      {pendingNote && (
        <p className="bg-soft text-primary text-[13.5px] rounded-xl px-3 py-2 mb-3" role="status">
          {pendingNote}
        </p>
      )}
      <form noValidate onSubmit={handleSubmit} className="text-start">
        <Field label={t('auth.teacherNameLabel')}>
          <TextInput
            autoComplete="name"
            placeholder={t('auth.teacherNamePlaceholder')}
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            required
          />
        </Field>
        <Field label={t('auth.phoneLabel')}>
          <TextInput
            type="tel"
            dir="ltr"
            autoComplete="tel"
            placeholder="01xxxxxxxxx"
            value={phone}
            onChange={(e) => setPhone(e.target.value)}
          />
        </Field>
        <HandleField
          value={handle}
          onChange={setHandle}
          suggestions={suggestions}
          onCheckChange={setHandleCheck}
        />
        <Button full type="submit" disabled={busy || !handle.trim()}>
          <Check size={18} />
          {busy ? t('auth.creatingProfile') : t('auth.createProfileSubmit')}
        </Button>
      </form>
      <button
        type="button"
        onClick={() => void signOut()}
        className="mt-2 inline-flex items-center min-h-[48px] bg-transparent border-0 text-muted text-[13.5px] cursor-pointer underline"
      >
        {t('auth.signOut')}
      </button>
    </Card>
  )
}
