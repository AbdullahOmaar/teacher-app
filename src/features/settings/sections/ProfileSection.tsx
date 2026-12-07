import { useState, type Dispatch, type FormEvent, type SetStateAction } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Save } from 'lucide-react'
import { Button } from '../../../components/ui/Button'
import { Field, TextInput } from '../../../components/ui/form'
import type { TeacherRow } from '../../../types/database'
import type { useUpdateOwnProfile } from '../../auth/hooks'
import { t } from '../../../i18n'
import { normalizeHandleInput } from '../../../lib/handle'
import { safeImageUrl } from '../../../lib/imageUrl'
import { invalidatePrefixes } from '../../../lib/invalidate'
import { HandleField, type HandleCheckState } from '../../auth/HandleField'
import { setTeacherHandle } from '../../auth/api'
import { useActivationGate } from '../../../hooks/useActivationGate'

/**
 * محرّر اسم المستخدم (0085) داخل «ملف المدرس» — ادعاء/تغيير/استرجاع
 * عبر set_teacher_handle، مع فحص إتاحة حي عبر HandleField. الحفظ
 * معطّل ما لم يكن الاسم جاهزاً ومختلفاً عن الحالي؛ بعد نجاح الحفظ
 * يُبطل كاش المدرس الحالي فيُعرض الاسم الجديد في كل الأسطح.
 * قبل تطبيق 0085 (فحص الإتاحة نائم) لا يُرسم المحرّر إطلاقاً.
 */
function HandleEditor({
  teacherId,
  currentHandle,
}: {
  teacherId: string
  currentHandle: string | null
}) {
  const qc = useQueryClient()
  const [value, setValue] = useState(currentHandle ?? '')
  const [current, setCurrent] = useState(currentHandle)
  const [check, setCheck] = useState<HandleCheckState>({ kind: 'idle' })
  const [msg, setMsg] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  // التفعيل (0091): الحساب غير المفعّل لا يقدر يحفظ اسم مستخدم —
  // الخادم بيرفض set_teacher_handle، فبنقفل الحقل بدل حفظ بيفشل
  // بصمت (قرار سند: لا فشل صامت + الاسم بيتولّد بعد التفعيل)
  const gate = useActivationGate()
  const locked = gate.known && !gate.activated

  // الميزة نائمة قبل تطبيق 0085: لا محرّر إطلاقاً (لا حالة كاذبة)
  if (check.kind === 'dormant') return null

  const normalized = normalizeHandleInput(value)
  const unchanged = normalized === (current ?? '')
  const canSave = !locked && !saving && !unchanged && check.kind === 'ready'

  const handleSave = async () => {
    if (!canSave) return
    setSaving(true)
    setMsg(null)
    try {
      const claimed = await setTeacherHandle(teacherId, normalized)
      setCurrent(claimed)
      setMsg(t('settings.handleSaved'))
      await invalidatePrefixes(qc, ['current-teacher'])
    } catch {
      // مصير واضح: رسالة عربية مصممة، لا خطأ خام
      setMsg(t('settings.handleSaveFailed'))
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="mt-4 pt-4 border-t border-border">
      <HandleField
        value={value}
        onChange={setValue}
        onCheckChange={setCheck}
        disabled={locked}
      />
      {locked ? (
        <p className="text-muted text-[12.5px] mt-1 mb-2" role="status">
          {t('settings.handleLockedNote')}
        </p>
      ) : current === null ? (
        <p className="text-bad-text text-[12.5px] mt-1 mb-2" role="alert">
          {t('settings.handleAutoFailed')}
        </p>
      ) : null}
      <Button full onClick={handleSave} disabled={!canSave}>
        {saving ? t('settings.saving') : t('settings.handleSave')}
      </Button>
      {msg && (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mt-3 mb-0">{msg}</p>
      )}
      <p className="text-muted text-[12.5px] mt-3 mb-0">
        {t('settings.handleTombstoneNote')}
      </p>
    </div>
  )
}

/** محتوى قسم «ملف المدرس» — بيانات السنتر المُدار (الاسم/الموبايل/الصورة) */
export function ProfileSection({
  managedCentre,
  profileMsg,
  profileName,
  profilePhone,
  profileAvatar,
  setProfileName,
  setProfilePhone,
  setProfileAvatar,
  handleProfileSave,
  updateProfile,
}: {
  managedCentre: TeacherRow
  profileMsg: string | null
  profileName: string | null
  profilePhone: string | null
  profileAvatar: string | null
  setProfileName: Dispatch<SetStateAction<string | null>>
  setProfilePhone: Dispatch<SetStateAction<string | null>>
  setProfileAvatar: Dispatch<SetStateAction<string | null>>
  handleProfileSave: (e: FormEvent) => void
  updateProfile: ReturnType<typeof useUpdateOwnProfile>
}) {
  // MR-D52: معاينة الصورة تعرض الرابط الآمن فقط — رابط غير آمن لا
  // يُرسم إطلاقاً (ولا معاينة له)، والحفظ يرفضه برسالة مصمّمة.
  const previewAvatar = safeImageUrl(profileAvatar ?? managedCentre.avatar_url)
  return (
    <>
      {profileMsg && <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-3 mt-0">{profileMsg}</p>}
      <form noValidate onSubmit={handleProfileSave}>
        <Field label={t('settings.teacherNameLabel')}>
          <TextInput
            value={profileName ?? managedCentre.display_name}
            onChange={(e) => setProfileName(e.target.value)}
            required
          />
        </Field>
        <Field label={t('settings.phoneLabel')}>
          <TextInput
            type="tel"
            dir="ltr"
            value={profilePhone ?? managedCentre.phone ?? ''}
            onChange={(e) => setProfilePhone(e.target.value)}
            placeholder="01xxxxxxxxx"
          />
        </Field>
        <Field label={t('settings.avatarUrlLabel')}>
          <TextInput
            type="url"
            dir="ltr"
            value={profileAvatar ?? managedCentre.avatar_url ?? ''}
            onChange={(e) => setProfileAvatar(e.target.value)}
            placeholder="https://…"
          />
        </Field>
        {previewAvatar && (
          <div className="flex items-center gap-2 mb-3">
            <img
              src={previewAvatar}
              alt={t('settings.teacherPhotoAlt')}
              className="w-10 h-10 rounded-full object-cover border border-border"
            />
            <span className="text-muted text-[12px]">{t('settings.photoPreview')}</span>
          </div>
        )}
        <Button full type="submit" disabled={updateProfile.isPending}>
          <Save size={18} />
          {updateProfile.isPending ? t('settings.saving') : t('settings.save')}
        </Button>
      </form>
      <HandleEditor teacherId={managedCentre.id} currentHandle={managedCentre.handle} />
    </>
  )
}
