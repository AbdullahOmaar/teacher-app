import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { UserPlus } from 'lucide-react'
import { t, type I18nKey } from '../../../i18n'
import { Button } from '../../../components/ui/Button'
import { Card } from '../../../components/ui/Card'
import {
  Field,
  FormError,
  Select,
  TextInput,
} from '../../../components/ui/form'
import { PanelSection } from '../PanelSection'
import { WorkspaceRow } from '../PlatformAdminPage'
import {
  ACTIVATION_CHOICES,
  filterWorkspaces,
  type ActivationChoice,
} from '../dashboard'
import {
  usePlatformWorkspaces,
  useRegisterTeacher,
} from '../hooks'
import { panelSectionState } from '../panel'
import { activationChoiceLabel } from '../labels'

/**
 * صفحة المدرسين (3A-949 — الدفعة 1): قائمة مساحات العمل قابلة
 * للبحث (اسم/هاندل/إيميل — مرشّح نقي) وصفّ الإدارة نفسه. وفوق
 * القائمة فعل «تسجيل مدرس»: الأدمن ينشئ الحساب ويفعّله بباقته
 * في تدفق واحد.
 * جولة الأدمن A-1 (2026-12-04): «إدارة» بقى تنقّلًا لصفحة مدرس
 * مستقلة (/admin/teachers/:teacherId) — لا مدير مضمّنًا تحت
 * القائمة بعد اليوم (BR-D01 + MR-D101)، والبحث يفضل محفوظًا
 * عند الرجوع.
 */
/** مفتاح حفظ بحث القائمة — الرجوع من صفحة إدارة مدرس يلاقي البحث
 *  زي ما كان (جولة الأدمن A-1) */
const TEACHERS_QUERY_KEY = 'admin-teachers-query'

export function TeachersPage() {
  const navigate = useNavigate()
  const workspacesQ = usePlatformWorkspaces(true)
  const [query, setQuery] = useState(
    () => sessionStorage.getItem(TEACHERS_QUERY_KEY) ?? '',
  )
  useEffect(() => {
    sessionStorage.setItem(TEACHERS_QUERY_KEY, query)
  }, [query])
  const state = panelSectionState({
    pending: workspacesQ.isPending,
    failed: workspacesQ.isError,
    missing: workspacesQ.data === null,
  })
  const workspaces = workspacesQ.data ?? []
  const filtered = filterWorkspaces(workspaces, query)

  return (
    <div className="space-y-6">
      <RegisterTeacherCard />
      <PanelSection
        title={t('platformAdmin.navTeachers')}
        state={state}
        onRetry={() => void workspacesQ.refetch()}
      >
        <div className="space-y-3">
          <TextInput
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={t('platformAdmin.teachersSearchPlaceholder')}
            aria-label={t('platformAdmin.teachersSearchPlaceholder')}
          />
          {workspaces.length === 0 ? (
            <Card>
              <p className="text-muted type-secondary mb-0">
                {t('platformAdmin.workspacesEmpty')}
              </p>
            </Card>
          ) : filtered.length === 0 ? (
            <Card>
              <p className="text-muted type-secondary mb-0">
                {t('platformAdmin.teachersNoMatch')}
              </p>
            </Card>
          ) : (
            <div className="space-y-2">
              {filtered.map((w) => (
                <WorkspaceRow
                  key={w.teacherId}
                  workspace={w}
                  selected={false}
                  onSelect={() => navigate(`/admin/teachers/${w.teacherId}`)}
                />
              ))}
            </div>
          )}
        </div>
      </PanelSection>
    </div>
  )
}

// ---------------------------------------------------------------------------
// تسجيل مدرس من اللوحة (3A-956): إنشاء حساب مصادقة + تفعيل فوري
// بباقة مختارة عبر الدالة الحدّية admin-register-teacher — الحساب
// مولود مفعّلاً لأن الأدمن هو المفعِّل. الفشل مصنّف برسائل مصممة
// (إيميل مكرر / بيانات ناقصة / فشل عام) — لا خطأ خام أبداً.
// ---------------------------------------------------------------------------

function RegisterTeacherCard() {
  const [open, setOpen] = useState(false)
  const [displayName, setDisplayName] = useState('')
  const [email, setEmail] = useState('')
  const [phone, setPhone] = useState('')
  const [password, setPassword] = useState('')
  const [choice, setChoice] = useState<ActivationChoice>('pro_trial')
  const [done, setDone] = useState(false)
  const [errorKey, setErrorKey] = useState<I18nKey | null>(null)
  const mutation = useRegisterTeacher()

  const valid =
    displayName.trim() !== '' &&
    email.trim() !== '' &&
    password.length >= 8

  function submit() {
    if (!valid) {
      setErrorKey('platformAdmin.registerInvalid')
      return
    }
    setErrorKey(null)
    setDone(false)
    mutation.mutate(
      { displayName, email, phone, password, choice },
      {
        onSuccess: (result) => {
          if (result.kind === 'ok') {
            setDone(true)
            setDisplayName('')
            setEmail('')
            setPhone('')
            setPassword('')
          } else if (result.kind === 'email_exists') {
            setErrorKey('platformAdmin.registerEmailExists')
          } else {
            setErrorKey('platformAdmin.registerError')
          }
        },
        onError: () => setErrorKey('platformAdmin.registerError'),
      },
    )
  }

  return (
    <Card className="space-y-3">
      <div className="flex items-center justify-between gap-3 flex-wrap">
        <h2 className="type-section mb-0">{t('platformAdmin.registerTeacherTitle')}</h2>
        {!open && (
          <Button
            size="sm"
            onClick={() => {
              setDone(false)
              setErrorKey(null)
              setOpen(true)
            }}
          >
            <UserPlus size={16} />
            {t('platformAdmin.registerTeacher')}
          </Button>
        )}
      </div>
      {done && (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.registerDone')}
        </p>
      )}
      {open && (
        <div className="space-y-3">
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <Field label={t('platformAdmin.registerNameLabel')}>
              <TextInput
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
              />
            </Field>
            <Field label={t('platformAdmin.registerEmailLabel')}>
              <TextInput
                type="email"
                dir="ltr"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
              />
            </Field>
            <Field label={t('platformAdmin.registerPhoneLabel')}>
              <TextInput
                type="tel"
                dir="ltr"
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
              />
            </Field>
            <Field label={t('platformAdmin.registerPasswordLabel')}>
              <TextInput
                type="password"
                dir="ltr"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
              />
            </Field>
          </div>
          <Field label={t('platformAdmin.activationPlanLabel')}>
            <Select
              value={choice}
              onChange={(e) => setChoice(e.target.value as ActivationChoice)}
            >
              {ACTIVATION_CHOICES.map((c) => (
                <option key={c} value={c}>
                  {activationChoiceLabel(c)}
                </option>
              ))}
            </Select>
          </Field>
          {errorKey && <FormError message={t(errorKey)} />}
          <div className="flex gap-2">
            <Button
              size="sm"
              disabled={mutation.isPending}
              onClick={submit}
            >
              {t('platformAdmin.registerSubmit')}
            </Button>
            <Button size="sm" variant="ghost" onClick={() => setOpen(false)}>
              {t('platformAdmin.cancel')}
            </Button>
          </div>
        </div>
      )}
    </Card>
  )
}
