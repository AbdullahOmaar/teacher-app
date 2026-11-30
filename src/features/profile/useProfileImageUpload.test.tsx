import { describe, expect, it, vi, afterEach } from 'vitest'
import { render, screen, fireEvent, cleanup } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { useHeaderImageUpload, type ProfileImageKind, type SavedProfileValues } from './useProfileImageUpload'

vi.mock('./api', () => ({
  uploadProfileImage: vi.fn(),
  upsertMyProfile: vi.fn(),
  removeUploadedProfileImage: vi.fn(),
}))

vi.mock('../auth/api', () => ({
  updateOwnAvatarUrl: vi.fn(),
}))

const SAVED: SavedProfileValues = {
  slug: 'mr_test',
  headline: 'مدرس رياضيات',
  bio: 'نبذة عامة عن المدرّس.',
  isPublic: true,
}

function Probe({
  savedProfile,
  kind,
  onCoverNeedsSheet,
}: {
  savedProfile: SavedProfileValues | null
  kind: ProfileImageKind
  onCoverNeedsSheet?: () => void
}) {
  const h = useHeaderImageUpload({
    teacherId: 'c-1',
    savedProfile,
    avatarUrl: null,
    coverUrl: null,
    onSuccess: () => {},
    onError: () => {},
    onCoverNeedsSheet,
  })
  return (
    <div>
      {h.inputs}
      <button type="button" onClick={() => h.pick(kind)}>
        pick-{kind}
      </button>
    </div>
  )
}

function renderProbe(props: {
  savedProfile: SavedProfileValues | null
  kind: ProfileImageKind
  onCoverNeedsSheet?: () => void
}) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <Probe {...props} />
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

describe('useHeaderImageUpload — غلاف بلا صف محفوظ لا ينجح زيفاً', () => {
  it('غلاف بلا صف محفوظ + onCoverNeedsSheet: الضغط يفتح ورقة التعديل ولا يفتح منتقي الملفات — بلا رفع وبلا توست «تم الحفظ»', () => {
    const clickSpy = vi.spyOn(HTMLInputElement.prototype, 'click')
    const onCoverNeedsSheet = vi.fn()
    renderProbe({ savedProfile: null, kind: 'cover', onCoverNeedsSheet })
    fireEvent.click(screen.getByRole('button', { name: 'pick-cover' }))
    expect(onCoverNeedsSheet).toHaveBeenCalledTimes(1)
    expect(clickSpy).not.toHaveBeenCalled()
  })

  it('غلاف مع صف محفوظ: الضغط يفتح منتقي الملفات مباشرة ولا يفتح الورقة', () => {
    const clickSpy = vi.spyOn(HTMLInputElement.prototype, 'click')
    const onCoverNeedsSheet = vi.fn()
    renderProbe({ savedProfile: SAVED, kind: 'cover', onCoverNeedsSheet })
    fireEvent.click(screen.getByRole('button', { name: 'pick-cover' }))
    expect(clickSpy).toHaveBeenCalledTimes(1)
    expect(onCoverNeedsSheet).not.toHaveBeenCalled()
  })

  it('أفاتار بلا صف محفوظ: الضغط يفتح منتقي الملفات — الأفاتار يُحفظ في teachers.avatar_url ولا يحتاج صفاً', () => {
    const clickSpy = vi.spyOn(HTMLInputElement.prototype, 'click')
    const onCoverNeedsSheet = vi.fn()
    renderProbe({ savedProfile: null, kind: 'avatar', onCoverNeedsSheet })
    fireEvent.click(screen.getByRole('button', { name: 'pick-avatar' }))
    expect(clickSpy).toHaveBeenCalledTimes(1)
    expect(onCoverNeedsSheet).not.toHaveBeenCalled()
  })

  it('غلاف بلا صف محفوظ وبلا onCoverNeedsSheet: المنتقي يفتح — عقد الهوك: الصفحة هي من يمرّر البديل (وهذا ما أصلحه تمريره في الصفحة العامة)', () => {
    const clickSpy = vi.spyOn(HTMLInputElement.prototype, 'click')
    renderProbe({ savedProfile: null, kind: 'cover' })
    fireEvent.click(screen.getByRole('button', { name: 'pick-cover' }))
    expect(clickSpy).toHaveBeenCalledTimes(1)
  })
})
