import { useState } from 'react'
import { Link } from 'react-router-dom'
import { Check, Copy, ExternalLink, Lock } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { Field, FormError, TextArea, TextInput } from '../../components/ui/form'
import { ErrorState, LoadingState } from '../../components/ui/states'
import { useToast } from '../../components/ui/toast'
import { t } from '../../i18n'
import { copyText } from '../../lib/clipboard'
import { isReservedHandle, isValidHandle } from '../../lib/handle'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import {
  checkHandleAvailability,
  isMissingRpcFunction,
  setTeacherHandle,
} from '../auth/api'
import {
  buildPublicProfileUrl,
  isProfileSchemaMissing,
  isSlugTakenByOther,
  isValidProfileSlug,
  normalizeProfileSlug,
} from './api'
import { useMyPersonalPageStatus, useMyProfile, useUpsertMyProfile } from './hooks'
import { ProfileComingSoon, ProfileManageShell } from './ManageShell'
import { ProfileImageField } from './ProfileImageField'
import { useProfileImageUpload } from './useProfileImageUpload'

/**
 * شاشة «بيانات الصفحة والظهور» (0074 + 0085): حقل الاسم هو محرّر
 * اسم المستخدم نفسه — الاسم هو رابط الصفحة، والادعاء عبر
 * set_teacher_handle يزامن السلاج خادمياً في نفس الاستدعاء.
 * قبل تطبيق 0085 (دالة الفحص غائبة) يسقط الحفظ على المسار القديم
 * (سلاج 0074) فتفضل الصفحة شغالة على الديمو بلا كسر.
 */
function ProfileForm({ teacherId }: { teacherId: string }) {
  const toast = useToast()
  const profileQ = useMyProfile(teacherId, true)
  const pageStatusQ = useMyPersonalPageStatus(teacherId, true)
  const upsert = useUpsertMyProfile(teacherId)
  const teacherRes = useCurrentTeacher()
  const currentHandle =
    teacherRes.status === 'ready' ? (teacherRes.teacher?.handle ?? null) : null

  const [slug, setSlug] = useState('')
  const [headline, setHeadline] = useState('')
  const [bio, setBio] = useState('')
  const [cover, setCover] = useState('')
  const [isPublic, setIsPublic] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [hydrated, setHydrated] = useState(false)

  // رفع الغلاف + حفظ تلقائي فور نجاح الرفع (بقيم الصف المحفوظة) — بلا
  // صف محفوظ يبقى الرابط في حالة النموذج وحفظ النموذج هو ما يحفظه.
  const coverUpload = useProfileImageUpload(
    teacherId,
    profileQ.data
      ? {
          slug: profileQ.data.slug,
          headline: profileQ.data.headline,
          bio: profileQ.data.bio,
          isPublic: profileQ.data.is_public,
        }
      : null,
  )

  // تهيئة الحقول من الصف المحمّل مرة واحدة (ضبط حالة أثناء التصيير —
  // نمط DangerConfirmSheet)؛ بعدها الحقول ملك المستخدم حتى الحفظ
  if (!hydrated && profileQ.data !== undefined) {
    const p = profileQ.data
    setSlug(currentHandle ?? p?.slug ?? '')
    setHeadline(p?.headline ?? '')
    setBio(p?.bio ?? '')
    setCover(p?.cover_image_url ?? '')
    setIsPublic(p?.is_public ?? false)
    setHydrated(true)
  }

  if (profileQ.isPending) return <LoadingState />
  if (profileQ.isError) {
    if (isProfileSchemaMissing(profileQ.error)) return <ProfileComingSoon />
    return (
      <ErrorState
        message={t('profile.errSaveGeneric')}
        onRetry={() => void profileQ.refetch()}
      />
    )
  }

  // MR-D71: مدرّس غير مستحق للصفحة (باقته ما تشملهاش) كان بياخد
  // محرّرًا كاملًا ورابطًا «جاهزًا» بيفتح للزائر «الصفحة غير متاحة».
  // الحالة الخادمية (0106) صريحة entitled=false ⇒ حالة مقفولة
  // بالباقة مصممة بدل المحرّر. الحالة غير المعروفة (قبل تطبيق
  // 0106 أو خطأ عابر) بتكمل زي النهاردة — القفل لا يظهر إلا بيقين.
  if (pageStatusQ.data && !pageStatusQ.data.entitled) {
    return (
      <Card className="text-center py-8">
        <div className="flex justify-center mb-3 text-muted">
          <Lock size={28} />
        </div>
        <div className="type-section mb-1">{t('profile.pagePlanLockedTitle')}</div>
        <p className="text-muted type-secondary mb-0">{t('profile.pagePlanLockedBody')}</p>
      </Card>
    )
  }

  const publicUrl = slug ? buildPublicProfileUrl(window.location.origin, slug) : ''

  const onSave = async () => {
    setError(null)
    const coverTrimmed = cover.trim()
    // لا فحص رابط للغلاف: القيمة من رفع ملف أو قيمة محفوظة قائمة،
    // وحارس upsertMyProfile (MR-D52) يبقى الحكم الأخير.

    // (0085) الادعاء أولاً ثم الـupsert بالاسم نفسه؛ غياب دالة الفحص
    // (قبل تطبيق 0085) = سقوط آمن على مسار السلاج القديم (0074).
    // القيمة المفحوصة والمُدّعاة هي القيمة المرئية في الحقل كما هي
    // (MR-D42 — بلا تنقية صامتة): أي حرف خارج صيغة الاسم يجعل الفحص
    // المحلي يرفضها برسالة عربية قبل أي ادعاء.
    const typedHandle = slug
    let availability: Awaited<ReturnType<typeof checkHandleAvailability>> | null =
      null
    try {
      availability = await checkHandleAvailability(typedHandle)
    } catch {
      // فشل شبكة عابر — الفحص لا يحكم؛ المسار القديم يحفظ كما كان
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
      if (!isValidHandle(typedHandle)) {
        setError(t('profile.errSlugInvalid'))
        return
      }
      if (isReservedHandle(typedHandle)) {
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
        finalSlug = await setTeacherHandle(teacherId, typedHandle)
      } catch (e) {
        if (isMissingRpcFunction(e as { code?: string; message?: string } | null)) {
          // الدالة اختفت بين الفحص والادعاء — رجوع للمسار القديم
          const legacy = normalizeProfileSlug(slug)
          if (!isValidProfileSlug(legacy)) {
            setError(t('profile.errSlugInvalid'))
            return
          }
          finalSlug = legacy
        } else {
          // رسالة عربية مترجمة من setTeacherHandle (محجوز/مستخدم/…) —
          // لا خطأ خام
          setError(e instanceof Error ? e.message : t('profile.errSaveGeneric'))
          return
        }
      }
    }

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
          setSlug(finalSlug)
          toast(t('profile.savedToast'))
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
  }

  return (
    <Card>
      {teacherRes.status === 'ready' && currentHandle === null ? (
        <p className="text-muted text-[12.5px] mt-0 mb-4">
          {t('settings.handleNotSet')}{' '}
          <Link to="/settings" className="text-primary underline">
            {t('settings.moreSettings')}
          </Link>
        </p>
      ) : null}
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
          onChange={(e) => setBio(e.target.value)}
          placeholder={t('profile.bioPlaceholder')}
        />
      </Field>

      <ProfileImageField
        kind="cover"
        label={t('profile.coverLabel')}
        hint={t('profile.coverHint')}
        value={cover || null}
        uploading={coverUpload.pending === 'cover'}
        error={coverUpload.error?.kind === 'cover' ? coverUpload.error.message : null}
        onPick={(file) =>
          void coverUpload.upload('cover', file, cover || null, (url) => setCover(url))
        }
        onRemove={() =>
          void coverUpload.remove('cover', cover || null, () => setCover(''))
        }
      />

      <label className="flex items-center justify-between gap-3 mt-2 mb-4 cursor-pointer">
        <span>
          <span className="text-[14px] font-semibold block">
            {t('profile.isPublicLabel')}
          </span>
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

      <div className="flex flex-wrap gap-2 mt-3">
        <Button onClick={() => void onSave()} disabled={upsert.isPending}>
          <Check size={18} />
          {t('profile.saveAction')}
        </Button>
        {profileQ.data ? (
          <>
            <Link to={`/t/${encodeURIComponent(profileQ.data.slug)}`} target="_blank">
              <Button variant="ghost">
                <ExternalLink size={17} />
                {t('profile.viewPage')}
              </Button>
            </Link>
            <Button
              variant="soft"
              onClick={() => {
                void copyText(
                  buildPublicProfileUrl(window.location.origin, profileQ.data!.slug),
                ).then((ok) => {
                  if (ok) toast(t('profile.linkCopied'))
                })
              }}
            >
              <Copy size={17} />
              {t('profile.copyLink')}
            </Button>
          </>
        ) : null}
      </div>
    </Card>
  )
}

export function ProfileManagePage() {
  return (
    <ProfileManageShell>
      {({ teacherId }) => <ProfileForm teacherId={teacherId} />}
    </ProfileManageShell>
  )
}
