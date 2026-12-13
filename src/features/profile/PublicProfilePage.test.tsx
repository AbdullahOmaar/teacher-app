import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { PublicProfilePage } from './PublicProfilePage'
import type { PublicProfileLinkItem } from './api'

// ============================================================================
// الصفحة العامة /t/:handle (توحيد 2026-11-29): نفس تصميم صفحة المالك
// (#122) بنفس المكوّنات — الفرق الوحيد سياق المشاهد: الزائر يرى
// بيانات الـRPC العامة وأفعال الحجز، والمالك نفسه يرى التعديل في
// المكان وإدارة المنشورات/المحتوى في سكرول «نبذة».
// ============================================================================

const publicProfile = {
  found: true as const,
  displayName: 'مدرس تجريبي',
  avatarUrl: null,
  headline: 'مدرس رياضيات',
  bio: 'نبذة عامة عن المدرّس.',
  coverImageUrl: null,
  slug: 'mr_test',
  brandName: 'سنتر النور',
  brandLogoUrl: null,
  brandAccent: null,
  posts: [
    { id: 'p-1', title: 'إعلان مهم', body: 'نص الإعلان المنشور.', createdAt: '2026-11-25T10:00:00Z' },
  ],
  articles: [],
  books: [
    { id: 'b-1', title: 'كتاب التمارين', description: 'وصف الكتاب.', externalUrl: 'https://example.com/book', lessons: [] },
  ],
  courses: [
    { id: 'c-1', title: 'كورس الجبر', description: 'وصف الكورس.', externalUrl: 'https://example.com/course', lessons: [] },
  ],
  playlists: [],
  ratingsCount: 2,
  ratingsAverage: 4.5,
  ratings: [
    { id: 'r-1', stars: 5, comment: 'ممتاز جداً', reviewerKind: 'student' as const, studentName: 'أحمد', createdAt: '2026-11-20T10:00:00Z' },
    { id: 'r-2', stars: 4, comment: 'جيد', reviewerKind: 'guardian' as const, studentName: 'أحمد', createdAt: '2026-11-21T10:00:00Z' },
  ],
  bookingAvailable: true,
}

const teacherRow = {
  id: 'c-1',
  display_name: 'مدرس تجريبي',
  phone: '01000000000',
  avatar_url: null,
  handle: 'mr_test',
  owner_user_id: 'u-1',
  account_activated: true,
  created_at: '2025-01-15T00:00:00Z',
  updated_at: '2026-11-28T00:00:00Z',
}

const h = vi.hoisted(() => ({
  owner: false,
  playlists: [] as PublicProfileLinkItem[],
  headerArgs: null as { onCoverNeedsSheet?: () => void } | null,
  profilePatch: null as Record<string, unknown> | null,
}))

vi.mock('./api', () => ({
  fetchPublicProfile: async () => ({
    ...publicProfile,
    playlists: h.playlists,
    ...(h.profilePatch ?? {}),
  }),
  fetchMyProfile: async (teacherId: string) =>
    teacherId === 'c-1'
      ? {
          teacher_id: 'c-1',
          slug: 'mr_test',
          headline: 'مدرس رياضيات',
          bio: 'نبذة عامة عن المدرّس.',
          cover_image_url: null,
          is_public: true,
          created_at: '2025-03-01T00:00:00Z',
          updated_at: '2025-03-01T00:00:00Z',
        }
      : null,
  fetchMyPosts: async () => [
    {
      id: 'p-1',
      teacher_id: 'c-1',
      title: 'إعلان مهم',
      body: 'نص الإعلان المنشور.',
      is_published: true,
      sort_order: 0,
      created_at: '2026-11-25T10:00:00Z',
      updated_at: '2026-11-25T10:00:00Z',
    },
  ],
  fetchMyContent: async () => [],
  createPost: async () => ({}),
  updatePost: async () => ({}),
  deletePost: async () => ({}),
  createContent: async () => ({}),
  updateContent: async () => ({}),
  deleteContent: async () => ({}),
  upsertMyProfile: async () => ({}),
  buildPublicProfileUrl: (origin: string, slug: string) => `${origin}/t/${slug}`,
  isPdfContentUrl: (url: string | null | undefined) => {
    if (!url) return false
    return url.split(/[?#]/)[0].toLowerCase().endsWith('.pdf')
  },
  isProfileSchemaMissing: () => false,
  isSlugTakenByOther: async () => false,
  isValidCoverUrl: () => true,
  isValidProfileSlug: () => true,
  normalizeProfileSlug: (s: string) => s,
  validateContentInput: () => null,
}))

vi.mock('../enrol/api', () => ({
  fetchEnrolPageByProfile: async () => ({
    brand: { name: 'سنتر النور', logo_url: null, accent: null },
    groups: [
      { id: 'g-1', name: 'رياضيات — أولى ثانوي', days: [6, 2], start_time: '16:00', duration_minutes: 60 },
    ],
  }),
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () =>
    h.owner
      ? {
          status: 'ready',
          teacherId: 'c-1',
          teacher: teacherRow,
          ownTeacher: teacherRow,
          ownTeachers: [teacherRow],
          memberships: [],
        }
      : { status: 'signed-out' },
}))

vi.mock('../auth/hooks', () => ({
  useUpdateOwnProfile: () => ({ mutate: () => {}, isPending: false }),
}))

vi.mock('../auth/api', () => ({
  checkHandleAvailability: async () => ({ available: true, reason: 'own_current' }),
  setTeacherHandle: async (_teacherId: string, handle: string) => handle,
  isMissingRpcFunction: () => false,
}))

vi.mock('../../lib/clipboard', () => ({
  copyText: async () => true,
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => () => {},
}))

// هوك رفع الترويسة مُستبدل هنا لالتقاط وسائطه: اختبار التمرير يتحقق أن
// الصفحة العامة تمرّر onCoverNeedsSheet (غيابه = نجاح كاذب للغلاف بلا صف)
vi.mock('./useProfileImageUpload', () => ({
  useHeaderImageUpload: (args: { onCoverNeedsSheet?: () => void }) => {
    h.headerArgs = args
    return { pick: () => {}, inputs: null, pending: null }
  },
  useProfileImageUpload: () => ({
    pending: null,
    error: null,
    upload: async () => {},
    remove: async () => {},
    clearError: () => {},
  }),
}))

function renderPublic() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/t/mr_test']}>
        <Routes>
          <Route path="/t/:slug" element={<PublicProfilePage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
  h.owner = false
  h.playlists = []
  h.headerArgs = null
  h.profilePatch = null
})

describe('PublicProfilePage — الصفحة العامة الموحّدة', () => {
  it('الزائر: نفس ترويسة #122 (اسم + @handle + مادة + سطر التقييم) وأفعال الحجز فقط', async () => {
    renderPublic()

    expect(await screen.findByRole('heading', { level: 1, name: 'مدرس تجريبي' })).toBeInTheDocument()
    expect(screen.getByText('@mr_test')).toBeInTheDocument()
    expect(screen.getByText('4.5 من 2 مراجعة')).toBeInTheDocument()
    // لا شارة باقة للزائر (لا مصدر عاماً لها)
    expect(screen.queryByText('احترافي')).not.toBeInTheDocument()
    // الحجز في صف الأفعال + الشريط السفلي الثابت
    expect(screen.getAllByText('احجز مكانك')).toHaveLength(2)
    // لا أفعال مالك: لا تعديل ولا كاميرات
    expect(screen.queryByRole('button', { name: /تعديل الملف الشخصي/ })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'تغيير صورة الغلاف' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'تغيير الصورة الشخصية' })).not.toBeInTheDocument()
  })

  it('الزائر: سكرول «نبذة» واحد — النبذة ثم المنشورات ثم الكتب؛ ولا تبويب «المنشورات»', async () => {
    renderPublic()

    expect(await screen.findByText('نبذة عامة عن المدرّس.')).toBeInTheDocument()
    expect(screen.getByText('لمحة سريعة')).toBeInTheDocument()
    // صفّا المادة والسنتر فقط — لا سنة انضمام (لا مصدر عاماً لها)
    expect(screen.getByText('المادة')).toBeInTheDocument()
    expect(screen.getByText('السنتر')).toBeInTheDocument()
    expect(screen.queryByText('سنة الانضمام')).not.toBeInTheDocument()
    // المنشورات والكتب في نفس السكرول بلا أي نقر
    expect(screen.getByText('إعلان مهم')).toBeInTheDocument()
    expect(screen.getByText('كتاب التمارين')).toBeInTheDocument()
    // التبويبات الأربع النهائية
    expect(screen.queryByRole('tab', { name: 'المنشورات' })).not.toBeInTheDocument()
    expect(screen.getByRole('tab', { name: 'الكورسات' })).toBeInTheDocument()
  })

  it('الزائر: تبويب المجموعات — بطاقة التصميم المعتمد بلا عدد طلاب ولا أسماء', async () => {
    renderPublic()

    fireEvent.click(await screen.findByRole('tab', { name: 'المجموعات' }))
    expect(await screen.findByText('رياضيات — أولى ثانوي')).toBeInTheDocument()
    expect(screen.getByText('المجموعات (1)')).toBeInTheDocument()
    expect(screen.getByText('الثلاثاء، السبت')).toBeInTheDocument()
    expect(screen.getByText(/الحصة الجاية:/)).toBeInTheDocument()
    // لا عدد طلاب في العام (مسار الحجز لا يكشفه) ولا أسماء طلاب إطلاقاً
    expect(screen.queryByText(/^\d+ طالب$/)).not.toBeInTheDocument()
    expect(screen.queryByText('أحمد')).not.toBeInTheDocument()
  })

  it('الزائر: تبويب الكورسات — عناصر المحتوى من نوع كورس بروابطها', async () => {
    renderPublic()

    fireEvent.click(await screen.findByRole('tab', { name: 'الكورسات' }))
    expect(await screen.findByText('كورس الجبر')).toBeInTheDocument()
    expect(screen.getByText('وصف الكورس.')).toBeInTheDocument()
    expect(screen.getByText('افتح الرابط')).toBeInTheDocument()
  })

  it('الزائر: تبويب المراجعات — ملخص بقيم الـRPC الدقيقة ثم البطاقات', async () => {
    renderPublic()

    fireEvent.click(await screen.findByRole('tab', { name: 'المراجعات' }))
    expect(await screen.findByText('ممتاز جداً')).toBeInTheDocument()
    // سطر التقييم في الترويسة + بطاقة الملخص
    expect(screen.getAllByText('4.5 من 2 مراجعة')).toHaveLength(2)
    expect(screen.getByText('ولي أمر أحمد')).toBeInTheDocument()
  })

  it('الزائر: المراجعة تعرض الاسم الأول فقط من اسم كامل (قرار المالك 2026-12-07)', async () => {
    h.profilePatch = {
      ratings: [
        { id: 'r-1', stars: 5, comment: 'ممتاز جداً', reviewerKind: 'student' as const, studentName: 'أحمد محمد علي', createdAt: '2026-11-20T10:00:00Z' },
        { id: 'r-2', stars: 4, comment: 'جيد', reviewerKind: 'guardian' as const, studentName: 'منى حسن إبراهيم', createdAt: '2026-11-21T10:00:00Z' },
      ],
    }
    renderPublic()

    fireEvent.click(await screen.findByRole('tab', { name: 'المراجعات' }))
    expect(await screen.findByText('أحمد')).toBeInTheDocument()
    expect(screen.getByText('ولي أمر منى')).toBeInTheDocument()
    // الاسم الكامل لا يظهر للزائر إطلاقاً
    expect(screen.queryByText('أحمد محمد علي')).not.toBeInTheDocument()
    expect(screen.queryByText('ولي أمر منى حسن إبراهيم')).not.toBeInTheDocument()
    expect(screen.queryByText(/حسن إبراهيم/)).not.toBeInTheDocument()
  })

  it('الزائر: مراجعة بلا اسم متاح تعرض «طالب»/«ولي أمر» بلا أي اسم', async () => {
    h.profilePatch = {
      ratings: [
        { id: 'r-1', stars: 5, comment: 'ممتاز جداً', reviewerKind: 'student' as const, studentName: '', createdAt: '2026-11-20T10:00:00Z' },
        { id: 'r-2', stars: 4, comment: 'جيد', reviewerKind: 'guardian' as const, studentName: '   ', createdAt: '2026-11-21T10:00:00Z' },
      ],
    }
    renderPublic()

    fireEvent.click(await screen.findByRole('tab', { name: 'المراجعات' }))
    expect(await screen.findByText('ممتاز جداً')).toBeInTheDocument()
    expect(screen.getByText('طالب')).toBeInTheDocument()
    expect(screen.getByText('ولي أمر')).toBeInTheDocument()
  })

  it('الزائر: لا شارة باقة حتى لو الحمولة العامة جابت planSlug (والمالك بيشوفها)', async () => {
    h.profilePatch = { planSlug: 'pro' }
    const first = renderPublic()
    expect(await screen.findByRole('heading', { level: 1, name: 'مدرس تجريبي' })).toBeInTheDocument()
    expect(screen.queryByText('احترافي')).not.toBeInTheDocument()
    first.unmount()

    h.owner = true
    renderPublic()
    expect(await screen.findAllByText('احترافي')).not.toHaveLength(0)
  })

  it('المالك نفسه: التعديل في المكان بدل الحجز (كاميرات + زر تعديل، ولا حجز)', async () => {
    h.owner = true
    renderPublic()

    // زر «تعديل الملف الشخصي» واحد فقط (الترويسة — المكرّر بجانب
    // «لمحة سريعة» أُزيل بأمر مالك 2026-11-30) + كاميرات، ولا حجز
    expect(await screen.findAllByRole('button', { name: /تعديل الملف الشخصي/ })).toHaveLength(1)
    expect(screen.getByRole('button', { name: 'تغيير صورة الغلاف' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'تغيير الصورة الشخصية' })).toBeInTheDocument()
    expect(screen.queryByText('احجز مكانك')).not.toBeInTheDocument()
  })

  it('المالك نفسه: إدارة المنشورات والمحتوى في سكرول «نبذة» نفسه', async () => {
    h.owner = true
    renderPublic()

    expect(await screen.findByRole('button', { name: /منشور جديد/ })).toBeInTheDocument()
    expect(screen.getByText('إعلان مهم')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /عنصر جديد/ })).toBeInTheDocument()
  })

  it('المالك: تمرير onCoverNeedsSheet للهوك — استدعاؤه يفتح ورقة التعديل مركّزة على الغلاف (إصلاح النجاح الكاذب)', async () => {
    h.owner = true
    renderPublic()

    expect((await screen.findAllByRole('button', { name: /تعديل الملف الشخصي/ })).length).toBeGreaterThan(0)
    // التمرير موجود: غيابه كان يعني غلافاً يُرفع ويُرمى رابطه بتوست «تم الحفظ»
    expect(h.headerArgs?.onCoverNeedsSheet).toBeTypeOf('function')
    await act(async () => {
      h.headerArgs?.onCoverNeedsSheet?.()
    })
    // الورقة انفتحت على حقل الغلاف — الرفع يصير داخلها لا من الترويسة
    expect(await screen.findByText('صورة الغلاف (اختياري)')).toBeInTheDocument()
  })
})

// شكل بيانات الديمو الحية: قائمة تشغيل يوتيوب منشورة (رابط قائمة
// بلا دروس) — لازم تترسم في سكرول «نبذة» للزائر وللمالك نفسه على
// حد سواء (عيب مالك 2026-12-03: المالك لا يجد قائمته في صفحته).
const demoPlaylist: PublicProfileLinkItem = {
  id: 'pl-1',
  title: 'قائمة تشغيل: الشبكات العصبية والتعلم العميق (3Blue1Brown)',
  description: null,
  externalUrl:
    'https://www.youtube.com/playlist?list=PLZHQObOWTQDNU6R1_67000Dx_ZCJB-3pi',
  // «بلا دروس» في شكل البيانات الحقيقي = قائمة فاضية — المحلّلات في
  // api.ts تضمن lessons دائماً مصفوفة (parseLinkItems/parseCourseItems)
  lessons: [],
}

describe('PublicProfilePage — قائمة التشغيل المنشورة (بيانات الديمو)', () => {
  it('الزائر: قسم قوائم التشغيل بالعنوان وواجهة المشغّل', async () => {
    h.playlists = [demoPlaylist]
    renderPublic()

    expect(await screen.findByText('قوائم تشغيل')).toBeInTheDocument()
    expect(screen.getByText(demoPlaylist.title)).toBeInTheDocument()
    expect(
      screen.getByRole('button', { name: `تشغيل: ${demoPlaylist.title}` }),
    ).toBeInTheDocument()
  })

  it('المالك نفسه: القائمة مرسومة كمان تحت أدوات الإدارة (لا تُستبدل بها)', async () => {
    h.owner = true
    h.playlists = [demoPlaylist]
    renderPublic()

    // أدوات الإدارة قائمة (نستنى تحقّق المالك زي اختبار الإدارة نفسه —
    // مهلة أطول صراحة: سلسلة استعلامين متتاليين بتتأخر في بيئات
    // التشغيل البطيئة، والانتظار هنا لتحقّق الهوية لا لسلوك جديد)…
    expect(
      await screen.findByRole('button', { name: /منشور جديد/ }, { timeout: 10000 }),
    ).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /عنصر جديد/ })).toBeInTheDocument()
    // …والقائمة المنشورة مرسومة تحتها زي ما الزائر بيشوفها
    expect(screen.getByText(demoPlaylist.title)).toBeInTheDocument()
    expect(
      screen.getByRole('button', { name: `تشغيل: ${demoPlaylist.title}` }),
    ).toBeInTheDocument()
  })
})
