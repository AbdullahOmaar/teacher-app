import { useCallback, useEffect, useRef, useState, type ChangeEvent, type ReactElement } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { invalidatePrefixes } from '../../lib/invalidate'
import { t } from '../../i18n'
import { updateOwnAvatarUrl } from '../auth/api'
import {
  removeUploadedProfileImage,
  upsertMyProfile,
  uploadProfileImage,
  type ProfileImageKind,
} from './api'
import { COVER_HEIGHT, COVER_WIDTH, coverFileName, cropCoverImage } from './coverCrop'

export type { ProfileImageKind }

/** قيم صف الصفحة المحفوظة اللازمة لحفظ الغلاف وحده — null = لا صف محفوظ بعد */
export interface SavedProfileValues {
  slug: string
  headline: string | null
  bio: string | null
  isPublic: boolean
}

/** مبادئ كل أسطح الصورتين: إدارة الصفحة + المدرّس الحالي + الصفحة العامة بشقّيها */
const IMAGE_PREFIXES = ['profile', 'current-teacher', 'public-profile', 'public-profile-owner']

/**
 * رفع صورتَي الملف وحفظهما تلقائياً فور نجاح الرفع (نمط فيسبوك — بلا خطوة
 * حفظ منفصلة للصورة): الصورة الشخصية تُحفظ في teachers.avatar_url فوراً،
 * والغلاف يُحفظ في صف الصفحة القائم بقيمه المحفوظة. غلاف بلا صف محفوظ بعد
 * لا يُنشئ صفاً من الرفع وحده — رابطُه يرجع عبر onSaved لحالة النموذج
 * وحفظ النموذج هو ما ينشئ الصف ويحفظه (سلوك الإنشاء القائم كما هو).
 * الأخطاء دائماً رسائل مصممة — لا خطأ خاماً أبداً.
 */
export function useProfileImageUpload(
  teacherId: string,
  savedProfile: SavedProfileValues | null,
) {
  const qc = useQueryClient()
  const [pending, setPending] = useState<ProfileImageKind | null>(null)
  const [error, setError] = useState<{ kind: ProfileImageKind; message: string } | null>(null)
  /** آخر غلاف اتصغّر فاتكبّر للمقاس الإلزامي — للتسجيل في الواجهة/السجل */
  const [lastCoverUpscale, setLastCoverUpscale] = useState<{
    fromWidth: number
    fromHeight: number
  } | null>(null)

  const persist = useCallback(
    async (kind: ProfileImageKind, url: string | null): Promise<void> => {
      if (kind === 'avatar') {
        await updateOwnAvatarUrl(teacherId, url)
      } else if (savedProfile) {
        await upsertMyProfile(teacherId, { ...savedProfile, coverImageUrl: url })
      }
    },
    [teacherId, savedProfile],
  )

  // هيكل التشغيل المشترك للرفع/الإزالة: حالة الانتظار + خطأ مصمم +
  // إبطال الأسطح عند النجاح فقط — بلا خطأ خام أبداً
  const run = useCallback(
    async (
      kind: ProfileImageKind,
      action: () => Promise<void>,
      fallbackMessage: string,
    ): Promise<void> => {
      if (!teacherId || pending) return
      setPending(kind)
      setError(null)
      try {
        await action()
        void invalidatePrefixes(qc, IMAGE_PREFIXES)
      } catch (e) {
        setError({
          kind,
          message: e instanceof Error ? e.message : fallbackMessage,
        })
      } finally {
        setPending(null)
      }
    },
    [teacherId, pending, qc],
  )

  /**
   * تجهيز الملف قبل الرفع: الأفاتار كما هو (بلا أي تغيير)، والغلاف يتقص
   * إلزامياً إلى ١١٦٨×١٧٦. فشل القص = خطأ واضح للمستخدم، لا رفع لصورة
   * مقطوعة. الصورة الأصغر من المقاس بتتكبّر ويتسجّل إن فيه upscale.
   */
  const prepareFile = useCallback(
    async (kind: ProfileImageKind, file: File): Promise<File> => {
      if (kind !== 'cover') return file
      let cropped: Awaited<ReturnType<typeof cropCoverImage>>
      try {
        cropped = await cropCoverImage(file)
      } catch {
        throw new Error(t('profile.coverCropFailed'))
      }
      if (cropped.plan.upscaled) {
        setLastCoverUpscale({
          fromWidth: cropped.plan.sourceWidth,
          fromHeight: cropped.plan.sourceHeight,
        })
        console.info(
          `[profile-cover] upscaled to ${COVER_WIDTH}×${COVER_HEIGHT} from ${cropped.plan.sourceWidth}×${cropped.plan.sourceHeight}`,
        )
      } else {
        setLastCoverUpscale(null)
      }
      return new File([cropped.blob], coverFileName(file.name), { type: 'image/jpeg' })
    },
    [],
  )

  const upload = useCallback(
    async (
      kind: ProfileImageKind,
      file: File,
      currentUrl: string | null,
      onSaved: (url: string) => void,
    ): Promise<void> => {
      await run(
        kind,
        async () => {
          const prepared = await prepareFile(kind, file)
          const url = await uploadProfileImage(teacherId, kind, prepared, currentUrl)
          await persist(kind, url)
          onSaved(url)
        },
        t('profile.imgUploadFailed'),
      )
    },
    [run, teacherId, persist, prepareFile],
  )

  const remove = useCallback(
    async (
      kind: ProfileImageKind,
      currentUrl: string | null,
      onSaved: () => void,
    ): Promise<void> => {
      await run(
        kind,
        async () => {
          await persist(kind, null)
          await removeUploadedProfileImage(currentUrl)
          onSaved()
        },
        t('profile.errSaveGeneric'),
      )
    },
    [run, persist],
  )

  const clearError = useCallback(() => setError(null), [])

  return { pending, error, upload, remove, clearError, lastCoverUpscale }
}

/**
 * نسخة ترويسة الصفحة الشخصية: مدخلا ملف مخفيان + pick(kind) يفتح منتقي
 * الجهاز مباشرة عند ضغط الصورة/الغلاف. غلاف بلا صف محفوظ (صفحة الإعدادات
 * أو الصفحة العامة قبل إنشاء الصفحة) يتحوّل لفتح ورقة التعديل مركّزة على
 * الغلاف عبر onCoverNeedsSheet بدل رفعٍ ينجح زيفاً ويُرمى رابطه — بلا
 * البديل لا يفتح المنتقي أبداً عند غياب الصف.
 */
export function useHeaderImageUpload(args: {
  teacherId: string
  savedProfile: SavedProfileValues | null
  avatarUrl: string | null
  coverUrl: string | null
  onSuccess: () => void
  onError: (message: string) => void
  onCoverNeedsSheet?: () => void
}): { pick: (kind: ProfileImageKind) => void; inputs: ReactElement; pending: ProfileImageKind | null } {
  const { teacherId, savedProfile, avatarUrl, coverUrl, onSuccess, onCoverNeedsSheet } = args
  const { pending, error, upload, clearError } = useProfileImageUpload(
    teacherId,
    savedProfile,
  )
  // منتقٍ واحد مشترك: النوع المطلوب يُحفظ في مرجع عند الضغط ثم يُقرأ
  // عند اختيار الملف
  const inputRef = useRef<HTMLInputElement | null>(null)
  const kindRef = useRef<ProfileImageKind>('avatar')
  const onErrorRef = useRef(args.onError)
  useEffect(() => {
    onErrorRef.current = args.onError
  })

  useEffect(() => {
    if (!error) return
    onErrorRef.current(error.message)
    clearError()
  }, [error, clearError])

  const pick = useCallback(
    (kind: ProfileImageKind) => {
      if (kind === 'cover' && !savedProfile && onCoverNeedsSheet) {
        onCoverNeedsSheet()
        return
      }
      kindRef.current = kind
      inputRef.current?.click()
    },
    [savedProfile, onCoverNeedsSheet],
  )

  const onFile = (e: ChangeEvent<HTMLInputElement>): void => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file) return
    const kind = kindRef.current
    void upload(kind, file, kind === 'avatar' ? avatarUrl : coverUrl, () => {
      onSuccess()
    })
  }

  const inputs = (
    <input
      ref={inputRef}
      type="file"
      accept="image/jpeg,image/png,image/webp"
      className="hidden"
      onChange={onFile}
    />
  )

  return { pick, inputs, pending }
}
