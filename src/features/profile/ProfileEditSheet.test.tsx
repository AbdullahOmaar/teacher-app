import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { ProfileEditSheet, type ProfileEditInitial } from './ProfileEditSheet'
import type { SavedProfileValues } from './useProfileImageUpload'

// ============================================================================
// ورقة تعديل الملف بعد رفع الصور: لا حقول روابط إطلاقاً — منتقيا ملفات
// للصورة والغلاف، واختيار صورة يحفظها تلقائياً فور نجاح الرفع (الأفاتار
// في teachers والغلاف في صف الصفحة المحفوظ)، ورفض التحقق يظهر كرسالة
// حقل مصممة. غلاف بلا صف محفوظ لا يُنشئ صفاً من الرفع وحده.
// ============================================================================

const UPLOADED = 'https://proj.example/storage/v1/object/public/brand-logos/t-1/avatar.png'

const h = vi.hoisted(() => ({
  uploadImage: vi.fn(),
  upsertProfile: vi.fn(),
  removeImage: vi.fn(),
  updateAvatar: vi.fn(),
}))

vi.mock('./api', () => ({
  buildPublicProfileUrl: (origin: string, slug: string) => `${origin}/t/${slug}`,
  isProfileSchemaMissing: () => false,
  isSlugTakenByOther: async () => false,
  isValidProfileSlug: () => true,
  normalizeProfileSlug: (s: string) => s,
  uploadProfileImage: h.uploadImage,
  upsertMyProfile: h.upsertProfile,
  removeUploadedProfileImage: h.removeImage,
}))

vi.mock('./coverCrop', () => ({
  COVER_WIDTH: 1168,
  COVER_HEIGHT: 176,
  COVER_ASPECT: 1168 / 176,
  coverFileName: (name: string) => `${name.replace(/\.[^./\\]+$/, '') || 'cover'}.jpg`,
  cropCoverImage: async (file: File) => ({
    blob: file,
    plan: {
      sourceWidth: 3000,
      sourceHeight: 1200,
      cropX: 0,
      cropY: 374,
      cropWidth: 3000,
      cropHeight: 452,
      targetWidth: 1168,
      targetHeight: 176,
      upscaled: false,
    },
  }),
}))

vi.mock('../auth/api', () => ({
  checkHandleAvailability: async () => ({ available: true, reason: 'ok' }),
  isMissingRpcFunction: () => false,
  setTeacherHandle: async (_id: string, handle: string) => handle,
  updateOwnAvatarUrl: h.updateAvatar,
}))

vi.mock('../auth/hooks', () => ({
  useUpdateOwnProfile: () => ({ mutate: vi.fn(), isPending: false }),
}))

vi.mock('./hooks', () => ({
  useUpsertMyProfile: () => ({ mutate: vi.fn(), isPending: false }),
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => () => {},
}))

const initial: ProfileEditInitial = {
  displayName: 'مدرس تجريبي',
  phone: '01000000000',
  avatarUrl: null,
  handle: 'mr_test',
  headline: 'مدرس رياضيات',
  bio: '',
  coverUrl: '',
  isPublic: true,
}

const savedProfile: SavedProfileValues = {
  slug: 'mr_test',
  headline: 'مدرس رياضيات',
  bio: null,
  isPublic: true,
}

function renderSheet(saved: SavedProfileValues | null) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <ProfileEditSheet
        open
        onClose={() => {}}
        teacherId="t-1"
        initial={initial}
        focusField={null}
        savedProfile={saved}
      />
    </QueryClientProvider>,
  )
}

// الشيت يُرسم عبر portal على document.body — البحث من الجذر لا من الحاوية
function fileInputs(): HTMLInputElement[] {
  return [...document.body.querySelectorAll('input[type="file"]')] as HTMLInputElement[]
}

beforeEach(() => {
  h.uploadImage.mockReset()
  h.upsertProfile.mockReset()
  h.removeImage.mockReset()
  h.updateAvatar.mockReset()
  h.uploadImage.mockResolvedValue(UPLOADED)
  h.upsertProfile.mockResolvedValue(undefined)
  h.removeImage.mockResolvedValue(undefined)
  h.updateAvatar.mockResolvedValue(undefined)
})

afterEach(() => {
  cleanup()
})

describe('ProfileEditSheet — رفع الصور بدل الروابط', () => {
  it('لا حقول روابط: لا placeholder روابط ومنتقيا ملفات للصورتين', () => {
    renderSheet(savedProfile)
    expect(document.body.querySelector('input[placeholder="https://…"]')).toBeNull()
    expect(fileInputs()).toHaveLength(2)
    for (const input of fileInputs()) {
      expect(input.getAttribute('accept')).toBe('image/jpeg,image/png,image/webp')
    }
  })

  it('اختيار صورة شخصية يرفعها ويحفظها تلقائياً فوراً', async () => {
    renderSheet(savedProfile)
    const file = new File(['x'], 'me.png', { type: 'image/png' })
    fireEvent.change(fileInputs()[0]!, { target: { files: [file] } })
    await waitFor(() => {
      expect(h.updateAvatar).toHaveBeenCalledWith('t-1', UPLOADED)
    })
    expect(h.uploadImage).toHaveBeenCalledWith('t-1', 'avatar', file, null)
  })

  it('اختيار غلاف يحفظه تلقائياً في صف الصفحة المحفوظ', async () => {
    renderSheet(savedProfile)
    const file = new File(['x'], 'cover.jpg', { type: 'image/jpeg' })
    fireEvent.change(fileInputs()[1]!, { target: { files: [file] } })
    await waitFor(() => {
      expect(h.upsertProfile).toHaveBeenCalledWith('t-1', {
        slug: 'mr_test',
        headline: 'مدرس رياضيات',
        bio: null,
        isPublic: true,
        coverImageUrl: UPLOADED,
      })
    })
  })

  it('غلاف بلا صف محفوظ: الرفع يتم والحفظ يُرحَّل لحفظ النموذج (لا upsert)', async () => {
    renderSheet(null)
    const file = new File(['x'], 'cover.jpg', { type: 'image/jpeg' })
    fireEvent.change(fileInputs()[1]!, { target: { files: [file] } })
    await waitFor(() => {
      // الغلاف بيوصل للمخزن كملف jpg بعد القص الإلزامي (١١٦٨×١٧٦)
      const uploaded = h.uploadImage.mock.calls[0]?.[2] as File
      expect(uploaded).toBeInstanceOf(File)
      expect(uploaded.name).toBe('cover.jpg')
      expect(uploaded.type).toBe('image/jpeg')
      expect(h.uploadImage).toHaveBeenCalledWith('t-1', 'cover', expect.any(File), null)
    })
    expect(h.upsertProfile).not.toHaveBeenCalled()
  })

  it('رفض التحقق يظهر كرسالة حقل مصممة ولا حفظ يحدث', async () => {
    h.uploadImage.mockRejectedValue(new Error(t('profile.imgFormatInvalid')))
    renderSheet(savedProfile)
    const file = new File(['x'], 'a.gif', { type: 'image/gif' })
    fireEvent.change(fileInputs()[0]!, { target: { files: [file] } })
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toContain(t('profile.imgFormatInvalid'))
    })
    expect(h.updateAvatar).not.toHaveBeenCalled()
  })
})
