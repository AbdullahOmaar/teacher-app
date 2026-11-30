import { useEffect, useRef, useState } from 'react'
import { Check } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { Field, FormError, TextArea, TextInput } from '../../components/ui/form'
import { Sheet } from '../../components/ui/Sheet'
import { useToast } from '../../components/ui/toast'
import { t } from '../../i18n'
import { isReservedHandle, isValidHandle, normalizeHandleInput } from '../../lib/handle'
import { validateEgyptianMobile } from '../../lib/phone'
import {
  checkHandleAvailability,
  isMissingRpcFunction,
  setTeacherHandle,
} from '../auth/api'
import { useUpdateOwnProfile } from '../auth/hooks'
import {
  buildPublicProfileUrl,
  isProfileSchemaMissing,
  isSlugTakenByOther,
  isValidProfileSlug,
  normalizeProfileSlug,
} from './api'
import { useUpsertMyProfile } from './hooks'
import { ProfileImageField } from './ProfileImageField'
import {
  useProfileImageUpload,
  type SavedProfileValues,
} from './useProfileImageUpload'

/** الحقل الذي يبدأ مركّزاً عند فتح الشيت من زر كاميرا/قلم مكاني */
export type ProfileEditFocus = 'cover' | 'avatar' | 'bio' | null

export interface ProfileEditInitial {
  displayName: string
  phone: string | null
  avatarUrl: string | null
  handle: string | null
  headline: string
  bio: string
  coverUrl: string
  isPublic: boolean
}

/**
 * شيت «تعديل الملف الشخصي» الموحّد (أمر مالك 2026-11-29 — تعديل
 * في المكان بنمط فيسبوك): كل أقسام الصفحة في شاشة واحدة على بُعد
 * لمسة واحدة من الصفحة نفسها — الاسم/الموبايل/الصورة + اسم
 * المستخدم + العنوان التعريفي + النبذة + الغلاف + الظهور العام.
 * لا سلسلة صفحات بعد اليوم: أزرار الكاميرا على الغلاف/الأفاتار
 * وقلم «نبذة» وزر التعديل الرئيسي كلها تفتح هذا الشيت (مع تركيز
 * الحقل المقصود). يُستخدم في سياقَي المالك: /settings/profile
 * وصفحته العامة /t/:handle.
 *
 * الحفظ يعيد استخدام نفس بدائيات صفحة الإدارة القائمة حرفياً:
 * ادعاء الاسم عبر set_teacher_handle (0085) مع السقوط الآمن لمسار
 * السلاج القديم (0074) عند غياب الدالة، ثم upsertMyProfile،
 * والبيانات الأساسية عبر useUpdateOwnProfile — لا طبقة بيانات
 * جديدة ولا تغيير في التحقق.
 */
export function ProfileEditSheet({
  open,
  onClose,
  teacherId,
  initial,
  focusField,
  savedProfile,
}: {
  open: boolean
  onClose: () => void
  teacherId: string
  initial: ProfileEditInitial
  focusField: ProfileEditFocus
  /** صف الصفحة المحفوظ حالياً — لحفظ الغلاف تلقائياً فور رفعه؛ null = لا صف بعد */
  savedProfile: SavedProfileValues | null
}) {
  const toast = useToast()
  const updateOwn = useUpdateOwnProfile(teacherId)
  const upsert = useUpsertMyProfile(teacherId)
  // رفع الصورتين + حفظ تلقائي فور نجاح الرفع (بلا خطوة حفظ منفصلة)
  const imageUpload = useProfileImageUpload(teacherId, savedProfile)

  const [name, setName] = useState('')
  const [phone, setPhone] = useState('')
  const [avatarUrl, setAvatarUrl] = useState('')
  const [slug, setSlug] = useState('')
  const [headline, setHeadline] = useState('')
  const [bio, setBio] = useState('')
  const [cover, setCover] = useState('')
  const [isPublic, setIsPublic] = useState(false)
  const [error, setError] = useState<string | null>(null)

  // إعادة تهيئة الحقول من القيم الحالية عند كل فتح (بعدها الحقول
  // ملك المستخدم حتى الحفظ أو الإغلاق)
  const wasOpen = useRef(false)
  useEffect(() => {
    if (open && !wasOpen.current) {
      setName(initial.displayName)
      setPhone(initial.phone ?? '')
      setAvatarUrl(initial.avatarUrl ?? '')
      setSlug(initial.handle ?? '')
      setHeadline(initial.headline)
      setBio(initial.bio)
      setCover(initial.coverUrl)
      setIsPublic(initial.isPublic)
      setError(null)
    }
    wasOpen.current = open
  }, [open, initial])

  const publicUrl = slug ? buildPublicProfileUrl(window.location.origin, slug) : ''

  const onSave = async () => {
    setError(null)
    if (!name.trim()) {
      setError(t('settings.teacherNameRequired'))
      return
    }
    const coverTrimmed = cover.trim()
    // لا فحص رابط للغلاف بعد اليوم: القيمة تأتي من رفع ملف أو من قيمة
    // محفوظة قائمة، وحارس upsertMyProfile (MR-D52) يبقى الحكم الأخير.
    // موبايل الملف لازم يكون رقماً مصرياً صحيحاً (MR-D53): كان يُقبل أي
    // نص («abc») ويُحفظ برسالة نجاح. الفحص هنا فوري، ونفس القاعدة في
    // updateOwnTeacherProfile تحرس كل المتصلين (بطاقة واتساب وغيرها).
    // (نُقل من نموذج ProfilePage القديم أثناء ريباز #124 — الشيت هو
    // النموذج الآن.)
    const phoneRaw = phone.trim()
    if (phoneRaw !== '' && validateEgyptianMobile(phoneRaw) === null) {
      setError(t('settings.profilePhoneError'))
      return
    }

    // (0085) الادعاء أولاً ثم الـupsert بالاسم نفسه — نفس مسار
    // صفحة الإدارة: غياب دالة الفحص = سقوط آمن على مسار 0074.
    const cleanHandle = normalizeHandleInput(slug)
    let availability: Awaited<ReturnType<typeof checkHandleAvailability>> | null = null
    try {
      availability = await checkHandleAvailability(cleanHandle)
    } catch {
      availability = null
    }

    let finalSlug: string
    if (availability === null) {
      const legacy = normalizeProfileSlug(slug)
      if (!isValidProfileSlug(legacy)) {
        setError(t('profile.errSlugInvalid'))
        return
      }
      try {
        if (await isSlugTakenByOther(teacherId, legacy)) {
          setError(t('profile.errSlugTaken'))
          return
        }
      } catch {
        // فحص الودّي فشل (شبكة) — الحفظ نفسه هو الحاكم بقيد التفرد
      }
      finalSlug = legacy
    } else {
      if (!isValidHandle(cleanHandle)) {
        setError(t('profile.errSlugInvalid'))
        return
      }
      if (isReservedHandle(cleanHandle)) {
        setError(t('profile.errSlugReserved'))
        return
      }
      if (
        !availability.available &&
        availability.reason !== 'own_current' &&
        availability.reason !== 'own_released'
      ) {
        setError(
          availability.reason === 'reserved'
            ? t('profile.errSlugReserved')
            : availability.reason === 'invalid'
              ? t('profile.errSlugInvalid')
              : t('profile.errSlugTaken'),
        )
        return
      }
      try {
        finalSlug = await setTeacherHandle(teacherId, cleanHandle)
      } catch (e) {
        if (isMissingRpcFunction(e as { code?: string; message?: string } | null)) {
          const legacy = normalizeProfileSlug(slug)
          if (!isValidProfileSlug(legacy)) {
            setError(t('profile.errSlugInvalid'))
            return
          }
          finalSlug = legacy
        } else {
          setError(e instanceof Error ? e.message : t('profile.errSaveGeneric'))
          return
        }
      }
    }

    // الأساسيات (الاسم/الموبايل/الصورة) أولاً، ثم بيانات الصفحة
    updateOwn.mutate(
      {
        display_name: name.trim(),
        phone: phone.trim() || null,
        avatar_url: avatarUrl.trim() || null,
      },
      {
        onError: () => setError(t('settings.profileSaveFailed')),
        onSuccess: () => {
          upsert.mutate(
            {
              slug: finalSlug,
              headline: headline.trim() === '' ? null : headline.trim(),
              bio: bio.trim() === '' ? null : bio.trim(),
              coverImageUrl: coverTrimmed === '' ? null : coverTrimmed,
              isPublic,
            },
            {
              onSuccess: () => {
                toast(t('profile.savedToast'))
                onClose()
              },
              onError: (e) => {
                if (isProfileSchemaMissing(e)) {
                  setError(t('profile.comingSoonHint'))
                } else if (
                  (e as { code?: string }).code === '23505' ||
                  (e instanceof Error && e.message.includes('duplicate'))
                ) {
                  setError(t('profile.errSlugTaken'))
                } else {
                  setError(t('profile.errSaveGeneric'))
                }
              },
            },
          )
        },
      },
    )
  }

  const pending = updateOwn.isPending || upsert.isPending

  return (
    <Sheet open={open} title={t('profile.myEditProfile')} onClose={onClose}>
      <Field label={t('settings.teacherNameLabel')}>
        <TextInput value={name} onChange={(e) => setName(e.target.value)} />
      </Field>

      <Field label={t('settings.phoneLabel')}>
        <TextInput
          dir="ltr"
          value={phone}
          onChange={(e) => setPhone(e.target.value)}
          placeholder="01xxxxxxxxx"
        />
      </Field>

      <ProfileImageField
        kind="avatar"
        label={t('settings.avatarUrlLabel')}
        value={avatarUrl || null}
        uploading={imageUpload.pending === 'avatar'}
        error={imageUpload.error?.kind === 'avatar' ? imageUpload.error.message : null}
        autoFocus={focusField === 'avatar'}
        onPick={(file) =>
          void imageUpload.upload('avatar', file, avatarUrl || null, (url) =>
            setAvatarUrl(url),
          )
        }
        onRemove={() =>
          void imageUpload.remove('avatar', avatarUrl || null, () => setAvatarUrl(''))
        }
      />

      <Field label={t('profile.slugLabel')}>
        <TextInput
          dir="ltr"
          value={slug}
          onChange={(e) => setSlug(e.target.value.toLowerCase())}
          placeholder="mr_ahmed"
        />
      </Field>
      <p className="text-muted text-[12.5px] mt-1 mb-4">
        {t('profile.slugHint', { url: publicUrl || '…' })}
      </p>

      <Field label={t('profile.headlineLabel')}>
        <TextInput
          value={headline}
          maxLength={120}
          onChange={(e) => setHeadline(e.target.value)}
          placeholder={t('profile.headlinePlaceholder')}
        />
      </Field>

      <Field label={t('profile.bioLabel')}>
        <TextArea
          value={bio}
          rows={5}
          maxLength={4000}
          autoFocus={focusField === 'bio'}
          onChange={(e) => setBio(e.target.value)}
          placeholder={t('profile.bioPlaceholder')}
        />
      </Field>

      <ProfileImageField
        kind="cover"
        label={t('profile.coverLabel')}
        hint={t('profile.coverHint')}
        value={cover || null}
        uploading={imageUpload.pending === 'cover'}
        error={imageUpload.error?.kind === 'cover' ? imageUpload.error.message : null}
        autoFocus={focusField === 'cover'}
        onPick={(file) =>
          void imageUpload.upload('cover', file, cover || null, (url) => setCover(url))
        }
        onRemove={() =>
          void imageUpload.remove('cover', cover || null, () => setCover(''))
        }
      />

      <label className="flex items-center justify-between gap-3 mt-2 mb-4 cursor-pointer">
        <span>
          <span className="text-[14px] font-semibold block">{t('profile.isPublicLabel')}</span>
          <span className="text-muted text-[12.5px]">{t('profile.isPublicHint')}</span>
        </span>
        <input
          type="checkbox"
          className="h-6 w-6 shrink-0 accent-primary"
          checked={isPublic}
          onChange={(e) => setIsPublic(e.target.checked)}
        />
      </label>

      {error ? <FormError message={error} /> : null}

      <Button full onClick={() => void onSave()} disabled={pending}>
        <Check size={18} />
        {t('profile.saveAction')}
      </Button>
    </Sheet>
  )
}
