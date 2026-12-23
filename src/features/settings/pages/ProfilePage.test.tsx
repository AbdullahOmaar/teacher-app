import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { ProfilePage } from './ProfilePage'
import { t } from '../../../i18n'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../../lib/defaultAvatar'

// ============================================================================
// صفحة «ملف المدرس» الشخصية (3A-953 — نمط فيسبوك): العرض هو الافتراضي
// (غلاف + أفاتار متمركز + الاسم وشارة الباقة و@handle + سطر المادة +
// سطر الأرقام + زرّا تعديل/مشاركة + تبويبات)، والتعديل من الداخل.
// ============================================================================

const centre = {
  id: 'c-1',
  display_name: 'مدرس تجريبي',
  avatar_url: null,
  phone: '01000000000',
  handle: 'mr_test',
  owner_user_id: 'u-1',
  account_activated: true,
  created_at: '2025-01-15T00:00:00Z',
  updated_at: '2026-11-28T00:00:00Z',
}

const futureDate = (() => {
  const d = new Date()
  d.setDate(d.getDate() + 7)
  return d.toISOString().slice(0, 10)
})()

const h = vi.hoisted(() => ({
  planSlug: 'pro' as string | null,
  coverImageUrl: null as string | null,
  copyResult: true,
  copyCalls: [] as string[],
  toastCalls: [] as string[],
  mutateCalls: [] as unknown[],
}))

vi.mock('../useManagedCentre', () => ({
  useManagedCentre: () => ({
    teacher: { status: 'ready' },
    ownTeacher: centre,
    ownTeachers: [centre],
    memberships: [],
    managedCentre: centre,
    managedCentreId: 'c-1',
    isOwnerWorkspace: true,
  }),
}))

vi.mock('../../profile/hooks', () => ({
  useMyProfile: () => ({
    data: {
      teacher_id: 'c-1',
      slug: 'mr_test',
      headline: 'مدرس رياضيات',
      bio: 'نبذة تجريبية عن المدرّس.',
      cover_image_url: h.coverImageUrl,
      is_public: true,
      created_at: '2025-03-01T00:00:00Z',
      updated_at: '2025-03-01T00:00:00Z',
    },
  }),
  useUpsertMyProfile: () => ({ mutate: () => {}, isPending: false }),
  useMyContent: () => ({
    data: [
      {
        id: 'ct-1',
        teacher_id: 'c-1',
        kind: 'course',
        title: 'كورس الجبر',
        description: 'شرح الجبر كاملاً.',
        body: null,
        external_url: 'https://example.com/course',
        is_published: true,
        sort_order: 0,
        created_at: '2026-11-01T00:00:00Z',
        updated_at: '2026-11-01T00:00:00Z',
      },
    ],
  }),
  useCreateContent: () => ({ mutate: () => {}, isPending: false }),
  useUpdateContent: () => ({ mutate: () => {}, isPending: false }),
  useDeleteContent: () => ({ mutate: () => {}, isPending: false }),
  useCreatePost: () => ({ mutate: () => {}, isPending: false }),
  useUpdatePost: () => ({ mutate: () => {}, isPending: false }),
  useDeletePost: () => ({ mutate: () => {}, isPending: false }),
  useMyRatings: () => ({
    data: [
      {
        id: 'r-1',
        teacher_id: 'c-1',
        student_id: 's-1',
        reviewer_kind: 'student',
        guardian_id: null,
        stars: 5,
        comment: 'ممتاز جداً',
        is_hidden: false,
        created_at: '2026-11-20T10:00:00Z',
        updated_at: '2026-11-20T10:00:00Z',
      },
      {
        id: 'r-2',
        teacher_id: 'c-1',
        student_id: 's-1',
        reviewer_kind: 'guardian',
        guardian_id: 'g-1',
        stars: 4,
        comment: 'جيد',
        is_hidden: false,
        created_at: '2026-11-21T10:00:00Z',
        updated_at: '2026-11-21T10:00:00Z',
      },
      {
        id: 'r-3',
        teacher_id: 'c-1',
        student_id: 's-1',
        reviewer_kind: 'student',
        guardian_id: null,
        stars: 5,
        comment: 'مخفي — لا يُحتسب',
        is_hidden: true,
        created_at: '2026-11-22T10:00:00Z',
        updated_at: '2026-11-22T10:00:00Z',
      },
    ],
  }),
  useMyPosts: () => ({
    data: [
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
      {
        id: 'p-2',
        teacher_id: 'c-1',
        title: 'مسودة',
        body: 'مسودة لا تظهر.',
        is_published: false,
        sort_order: 1,
        created_at: '2026-11-26T10:00:00Z',
        updated_at: '2026-11-26T10:00:00Z',
      },
    ],
  }),
}))

vi.mock('../../groups/hooks', () => ({
  useGroups: () => ({
    data: [
      { id: 'g-1', name: 'رياضيات — أولى ثانوي', capacity: 5, days: [6, 2] },
      { id: 'g-2', name: 'مجموعة ب', capacity: 10, days: [1, 3] },
    ],
  }),
  useActiveEnrollmentCounts: () => ({ data: new Map([['g-1', 5]]) }),
}))

vi.mock('../../students/hooks', () => ({
  useStudents: () => ({
    data: [{ id: 's-1', name: 'أحمد', paused: false }],
  }),
  useStudentsCount: () => ({ data: 12 }),
  useEnrollments: () => ({
    data: [{ id: 'e-1', teacher_id: 'c-1', group_id: 'g-1', student_id: 's-1' }],
  }),
}))

vi.mock('../../schedule/hooks', () => ({
  useScheduleSessions: () => ({
    data: [{ group_id: 'g-1', session_date: futureDate, start_time: '16:00' }],
  }),
}))

vi.mock('../../platform-admin/hooks', () => ({
  useEffectiveEntitlements: () => ({ data: { planSlug: h.planSlug } }),
}))

vi.mock('../../auth/hooks', () => ({
  useUpdateOwnProfile: () => ({
    mutate: (input: unknown) => {
      h.mutateCalls.push(input)
    },
    isPending: false,
  }),
}))

vi.mock('../../auth/api', () => ({
  checkHandleAvailability: async () => ({ available: true, reason: 'own_current' }),
  setTeacherHandle: async (_teacherId: string, handle: string) => handle,
  isMissingRpcFunction: () => false,
}))

vi.mock('../../auth/HandleField', () => ({
  HandleField: () => null,
}))

vi.mock('../../../lib/clipboard', () => ({
  copyText: async (text: string) => {
    h.copyCalls.push(text)
    return h.copyResult
  },
}))

vi.mock('../../../components/ui/toast', () => ({
  useToast: () => (msg: string) => {
    h.toastCalls.push(msg)
  },
}))

function renderProfile() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/settings/profile']}>
        <Routes>
          <Route path="/settings/profile" element={<ProfilePage />} />
          <Route path="/groups" element={<p>صفحة المجموعات</p>} />
          <Route path="/groups/:id" element={<p>تفاصيل المجموعة</p>} />
          <Route path="/profile-page" element={<p>إدارة محتوى الصفحة</p>} />
          <Route path="/profile-page/posts" element={<p>إدارة المنشورات</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
  h.planSlug = 'pro'
  h.coverImageUrl = null
  h.copyResult = true
  h.copyCalls = []
  h.toastCalls = []
  h.mutateCalls = []
})

describe('ProfilePage — صفحتي الشخصية (3A-953)', () => {
  it('العرض الافتراضي: غلاف بديل + أفاتار + الاسم وشارة الباقة و@handle وسطرا المادة والأرقام', () => {
    const { container } = renderProfile()

    expect(screen.getByRole('heading', { level: 1, name: 'مدرس تجريبي' })).toBeInTheDocument()
    expect(screen.getByText('@mr_test')).toBeInTheDocument()
    // العنوان التعريفي يظهر في سطر المادة وتحت تبويب «نبذة» في «لمحة سريعة»
    expect(screen.getAllByText('مدرس رياضيات')).toHaveLength(2)
    // سطر الأرقام: 12 طالباً + متوسط التقييمات الظاهرة فقط (5+4)/2 = 4.5
    expect(screen.getByText('12 طالب · 4.5 من 2 مراجعة')).toBeInTheDocument()
    // شارة الباقة الذهبية «برو»
    expect(screen.getByText('احترافي')).toBeInTheDocument()
    // لا نموذج تعديل في العرض الافتراضي
    expect(screen.queryByText('اسم المدرس')).not.toBeInTheDocument()
    // الغلاف البديل متدرّج (بلا صورة غلاف)
    expect(container.querySelector('.bg-gradient-to-b')).not.toBeNull()
    // بلا صورة شخصية مخزّنة: الصور الوحيدة هي الصورة الافتراضية
    // الموحّدة (بند 19 — نفس صورة شريط التطبيق) + شارة دوفي البرو
    // بجانب الاسم (تجربة مالك 2026-11-30 — الشارة فقط).
    // طبقة مؤشر السحب للتحديث (دُفّي اللابتوب الثابتة المخفية —
    // كروم الآلية منذ إصلاح 2026-12-03) ليست صورة محتوى فتُستبعد
    // وحدها؛ شارة الباقة نفسها aria-hidden زخرفية أصلاً لكنها
    // صورة محتوى مقصودة بهذا الفحص فتبقى داخله.
    const ptrLayer = [...container.querySelectorAll('div[aria-hidden="true"]')].find(
      (el) => el.classList.contains('fixed'),
    )
    const imgSrcs = [...container.querySelectorAll('img')]
      .filter((img) => !ptrLayer?.contains(img))
      .map((img) => img.getAttribute('src') ?? '')
    expect(imgSrcs.length).toBeGreaterThan(0)
    expect(imgSrcs).toContain(DEFAULT_TEACHER_AVATAR_SRC)
    expect(imgSrcs.some((s) => s.includes('doffy-pro-avatar'))).toBe(false)
    expect(imgSrcs.some((s) => s.includes('doffy-pro-badge'))).toBe(true)
  })

  it('التعديل في المكان: كاميرا على الغلاف/الأفاتار + شيت واحد بكل الأقسام، بلا سلسلة صفحات', () => {
    renderProfile()

    // زر كاميرا على الغلاف نفسه وشارة كاميرا على الأفاتار
    expect(screen.getByRole('button', { name: 'تغيير صورة الغلاف' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'تغيير الصورة الشخصية' })).toBeInTheDocument()

    // زر «تعديل الملف الشخصي» واحد فقط في الصفحة كلها — في الترويسة
    // بجانب «مشاركة» (أمر مالك 2026-11-30: أُزيل المكرّر بجانب «لمحة سريعة»)
    expect(screen.getAllByRole('button', { name: /تعديل الملف الشخصي/ })).toHaveLength(1)
    // وهو يفتح الشيت الموحّد داخل الصفحة نفسها
    fireEvent.click(screen.getAllByRole('button', { name: /تعديل الملف الشخصي/ })[0])
    // كل الأقسام في شاشة واحدة: الاسم + اسم المستخدم + النبذة
    expect(screen.getByDisplayValue('مدرس تجريبي')).toBeInTheDocument()
    expect(screen.getByDisplayValue('mr_test')).toBeInTheDocument()
    expect(screen.getByDisplayValue('نبذة تجريبية عن المدرّس.')).toBeInTheDocument()
    expect(screen.getByText('اسم المستخدم (رابط الصفحة)')).toBeInTheDocument()
    // لا رابط سلسلة «إدارة محتوى الصفحة» بعد اليوم
    expect(screen.queryByText(/إدارة محتوى الصفحة/)).not.toBeInTheDocument()

    // الإغلاق (Escape) يرجع للعرض
    fireEvent.keyDown(window, { key: 'Escape' })
    expect(screen.queryByDisplayValue('مدرس تجريبي')).not.toBeInTheDocument()
    expect(screen.getByRole('heading', { level: 1, name: 'مدرس تجريبي' })).toBeInTheDocument()
  })

  it('تبويب «نبذة»: النبذة + «لمحة سريعة» (المادة/السنتر/سنة الانضمام)', () => {
    renderProfile()

    expect(screen.getByText('نبذة تجريبية عن المدرّس.')).toBeInTheDocument()
    expect(screen.getByText('لمحة سريعة')).toBeInTheDocument()
    expect(screen.getByText('المادة')).toBeInTheDocument()
    expect(screen.getByText('السنتر')).toBeInTheDocument()
    expect(screen.getByText('سنة الانضمام')).toBeInTheDocument()
    expect(screen.getByText('2025')).toBeInTheDocument()
  })

  it('تبويب «المجموعات»: بطاقات التصميم المعتمد (أيام + عدد + شارة الحصة الجاية)', () => {
    renderProfile()

    fireEvent.click(screen.getByRole('tab', { name: 'المجموعات' }))
    expect(screen.getByText('المجموعات (2)')).toBeInTheDocument()
    expect(screen.getByText('رياضيات — أولى ثانوي')).toBeInTheDocument()
    expect(screen.getByText('مجموعة ب')).toBeInTheDocument()
    // سطر الأيام من أيام المجموعة نفسها
    expect(screen.getByText('الثلاثاء، السبت')).toBeInTheDocument()
    expect(screen.getByText('5 طالب')).toBeInTheDocument()
    expect(screen.getByText('0 طالب')).toBeInTheDocument()
    // الحصة الجاية لمجموعة أ فقط
    expect(screen.getByText(/الحصة الجاية:/)).toBeInTheDocument()
    // «عرض الكل» ينقل لصفحة المجموعات
    fireEvent.click(screen.getByRole('button', { name: 'عرض الكل' }))
    expect(screen.getByText('صفحة المجموعات')).toBeInTheDocument()
  })

  it('المنشورات داخل سكرول «نبذة»: إدارة في المكان (منشور/مسودة + عنصر جديد)، ولا تبويب منشورات', () => {
    renderProfile()

    // لا تبويب «المنشورات» المنفصل — التبويبات: نبذة/مجموعات/كورسات/مراجعات
    expect(screen.queryByRole('tab', { name: 'المنشورات' })).not.toBeInTheDocument()
    expect(screen.getByRole('tab', { name: 'الكورسات' })).toBeInTheDocument()
    // الإدارة في نفس السكرول الافتراضي: زر إنشاء + المنشوران بشارتيهما
    expect(screen.getByRole('button', { name: /منشور جديد/ })).toBeInTheDocument()
    expect(screen.getByText('إعلان مهم')).toBeInTheDocument()
    // شارة «منشور» مرتين: شارة المنشور + شارة الكورس المنشور في إدارة المحتوى
    expect(screen.getAllByText('منشور')).toHaveLength(2)
    // عنوان المسودة + شارة «مسودة»
    expect(screen.getAllByText('مسودة')).toHaveLength(2)
    // إدارة المحتوى في نفس السكرول أيضاً
    expect(screen.getByRole('button', { name: /عنصر جديد/ })).toBeInTheDocument()
    expect(screen.getByText('كورس الجبر')).toBeInTheDocument()
  })

  it('تبويب «الكورسات»: عناصر المحتوى من نوع كورس فقط', () => {
    renderProfile()

    fireEvent.click(screen.getByRole('tab', { name: 'الكورسات' }))
    expect(screen.getByText('كورس الجبر')).toBeInTheDocument()
    expect(screen.getByText('شرح الجبر كاملاً.')).toBeInTheDocument()
    expect(screen.getByText('افتح الرابط')).toBeInTheDocument()
  })

  it('تبويب «المراجعات»: بطاقة ملخص (المتوسط + التوزيع) ثم المراجعات الظاهرة فقط', () => {
    renderProfile()

    fireEvent.click(screen.getByRole('tab', { name: 'المراجعات' }))
    expect(screen.getByText('4.5')).toBeInTheDocument()
    expect(screen.getByText('4.5 من 2 مراجعة')).toBeInTheDocument()
    expect(screen.getByText('ممتاز جداً')).toBeInTheDocument()
    expect(screen.getByText('جيد')).toBeInTheDocument()
    expect(screen.queryByText('مخفي — لا يُحتسب')).not.toBeInTheDocument()
    expect(screen.getByText('الطالب أحمد')).toBeInTheDocument()
    expect(screen.getByText('ولي أمر الطالب أحمد')).toBeInTheDocument()
  })

  it('زر «مشاركة» ينسخ رابط الصفحة العامة (/t/<handle>)', async () => {
    renderProfile()

    fireEvent.click(screen.getByRole('button', { name: /مشاركة/ }))
    await vi.waitFor(() => expect(h.copyCalls).toContain('http://localhost:3000/t/mr_test'))
    expect(h.toastCalls).toContain('اتنسخ رابط صفحتك.')
  })

  it('موبايل «abc» يُرفض برسالة عربية ولا يُحفظ (MR-D53)', () => {
    renderProfile()

    // زر التعديل واحد فقط في الترويسة — نفس نمط اختبار «التعديل في المكان»
    fireEvent.click(screen.getAllByRole('button', { name: /تعديل الملف الشخصي/ })[0])
    fireEvent.change(screen.getByDisplayValue('01000000000'), {
      target: { value: 'abc' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'حفظ' }))
    expect(screen.getByText(t('settings.profilePhoneError'))).toBeInTheDocument()
    expect(h.mutateCalls).toHaveLength(0)
  })

  it('موبايل صالح يمرّ للحفظ كما أُدخل', async () => {
    renderProfile()

    // زر التعديل واحد فقط في الترويسة — نفس نمط اختبار «التعديل في المكان»
    fireEvent.click(screen.getAllByRole('button', { name: /تعديل الملف الشخصي/ })[0])
    fireEvent.change(screen.getByDisplayValue('01000000000'), {
      target: { value: '01112223334' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'حفظ' }))
    // الحفظ في الشيت غير متزامن (ادعاء الاسم عبر RPC قبل التحديث) — انتظار النداء
    await vi.waitFor(() => expect(h.mutateCalls).toHaveLength(1))
    expect(h.mutateCalls[0]).toMatchObject({ phone: '01112223334' })
  })
})

// ============================================================================
// السحب للتحديث (إصلاح عيب مالك 2026-12-03): مسار نجاح هذه الصفحة
// لا يمر بقشرة الإعدادات الفرعية أصلاً فبقي بلا آلية سحب. خطافات
// البيانات مُحاكاة في هذا الملف فلا تسجّل استعلامات حقيقية —
// المسابير تسجّل مفاتيح قراءات الصفحة نفسها في نفس عميل
// الاستعلامات، والإيماءة الحقيقية يجب أن تعيد جلبها كلها.
// ============================================================================

const ptrCounts = vi.hoisted(() => ({ profile: 0, sg: 0, schedule: 0, admin: 0, teacher: 0 }))

function PtrProbes() {
  useQuery({
    queryKey: ['profile', 'mine', 'c-1'],
    queryFn: async () => {
      ptrCounts.profile += 1
      return null
    },
  })
  useQuery({
    queryKey: ['sg', 'groups', 'c-1'],
    queryFn: async () => {
      ptrCounts.sg += 1
      return null
    },
  })
  useQuery({
    queryKey: ['schedule', 'sessions', 'c-1'],
    queryFn: async () => {
      ptrCounts.schedule += 1
      return null
    },
  })
  useQuery({
    queryKey: ['platform-admin', 'entitlements', 'c-1'],
    queryFn: async () => {
      ptrCounts.admin += 1
      return null
    },
  })
  useQuery({
    queryKey: ['current-teacher', 'u-1', null],
    queryFn: async () => {
      ptrCounts.teacher += 1
      return null
    },
  })
  return null
}

function touchEvent(type: 'touchstart' | 'touchmove' | 'touchend', x: number, y: number) {
  const event = new Event(type, { bubbles: true, cancelable: true })
  Object.defineProperty(event, 'touches', {
    value: type === 'touchend' ? [] : [{ clientX: x, clientY: y }],
  })
  return event
}

describe('ProfilePage — السحب للتحديث (إصلاح 2026-12-03)', () => {
  it('الإفلات فوق العتبة يعيد جلب قراءات الصفحة الخمس', async () => {
    const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
    render(
      <QueryClientProvider client={qc}>
        <PtrProbes />
        <MemoryRouter initialEntries={['/settings/profile']}>
          <Routes>
            <Route path="/settings/profile" element={<ProfilePage />} />
          </Routes>
        </MemoryRouter>
      </QueryClientProvider>,
    )
    expect(
      await screen.findByRole('heading', { level: 1, name: 'مدرس تجريبي' }),
    ).toBeInTheDocument()
    await waitFor(() => expect(ptrCounts.profile).toBe(1))

    const node = screen.getByRole('heading', { level: 1, name: 'مدرس تجريبي' })
    fireEvent(node, touchEvent('touchstart', 100, 100))
    fireEvent(node, touchEvent('touchmove', 100, 140))
    fireEvent(node, touchEvent('touchmove', 100, 320))
    fireEvent(node, touchEvent('touchend', 100, 320))

    await waitFor(() => {
      expect(ptrCounts.profile).toBe(2)
      expect(ptrCounts.sg).toBe(2)
      expect(ptrCounts.schedule).toBe(2)
      expect(ptrCounts.admin).toBe(2)
      expect(ptrCounts.teacher).toBe(2)
    })
  })
})
