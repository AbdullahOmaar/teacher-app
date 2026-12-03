import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { SettingsPage } from './SettingsPage'

// ============================================================================
// فهرس الإعدادات (حكم المالك 2026-11-28 — MR-D28): كل قسم صفحة مستقلة.
// الاختبار يثبّت أن الفهرس بطاقة بروفايل + صفوف تنقّل مجمّعة فقط — لا
// محتوى قسم inline ولا أي عنصر قابل للتوسّع (aria-expanded) — وأن
// الضغط على صف/بطاقة البروفايل ينقل لمسار القسم فعلاً.
// ويغطي أيضاً نقطة دخول «إدارة المنصة» (أمر مالك 2026-11-28 —
// 3A-950): الصف يُرسم فقط عند ثبوت صفة الأدمن عبر نفس خطاف بوابة
// ‎/admin‎ (useIsPlatformAdmin)، ويغيب تماماً عند النفي وأثناء الفحص.
// ============================================================================

const centre = {
  id: 'c-1',
  display_name: 'مدرس تجريبي',
  avatar_url: null,
  phone: null,
  owner_user_id: 'u-1',
  account_activated: true,
  created_at: '2026-11-20T00:00:00Z',
  updated_at: '2026-11-20T00:00:00Z',
}

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 'c-1',
    teacher: centre,
    role: 'owner',
    permissions: {},
    ownTeacher: centre,
    ownTeachers: [centre],
    memberships: [],
  }),
}))

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({
    user: { id: 'u-1', email: 'teacher@example.com' },
    signOut: vi.fn(async () => undefined),
    loading: false,
    configured: true,
  }),
}))

vi.mock('../../hooks/useTheme', () => ({
  useTheme: () => ({ mode: 'light', setMode: vi.fn(), toggle: vi.fn() }),
  hasExplicitThemeChoice: () => true,
}))

vi.mock('./hooks', () => ({
  useTeacherSettings: () => ({ data: null }),
}))

// حالة فحص أدمن المنصة قابلة للضبط لكل اختبار — الافتراضي «جارٍ»
// (لا بيانات بعد) فتبقى اختبارات الفهرس الأساسية بلا صفّ الأدمن.
const adminCheck = vi.hoisted(() => ({
  state: { data: undefined as boolean | undefined, isPending: true },
}))

vi.mock('../platform-admin/hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../platform-admin/hooks')>()
  return {
    ...actual,
    useIsPlatformAdmin: () => adminCheck.state,
  }
})

// حالة عدّاد الملاحظات غير المقروءة قابلة للضبط لكل اختبار —
// الافتراضي 0 (بلا شارة)؛ اختبار الشارة يضبطها على 3.
const unreadCheck = vi.hoisted(() => ({
  state: { data: 0 as number | undefined },
}))

vi.mock('../feedback/hooks', () => ({
  useFeedbackUnreadCount: () => unreadCheck.state,
}))

vi.mock('./EmailConfirmCard', () => ({
  EmailConfirmCard: () => null,
}))

vi.mock('../../lib/routePrefetch', () => ({
  prefetchRoute: vi.fn(),
  prefetchRoutesIdle: vi.fn(() => () => undefined),
  registerRouteLoaders: vi.fn(),
}))

function renderIndex() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/settings']}>
        <Routes>
          <Route path="/settings" element={<SettingsPage />} />
          <Route path="/admin" element={<p>لوحة أدمن المنصة المستقلة</p>} />
          <Route path="/support" element={<p>صفحة الدعم والملاحظات المدمجة</p>} />
          <Route path="/settings/brand" element={<p>صفحة هوية السنتر المستقلة</p>} />
          <Route path="/settings/profile" element={<p>صفحة ملف المدرس المستقلة</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
  adminCheck.state = { data: undefined, isPending: true }
  unreadCheck.state = { data: 0 }
})

describe('SettingsPage — فهرس الإعدادات (MR-D28)', () => {
  it('renders the profile card + grouped navigation rows only', () => {
    renderIndex()

    // بطاقة البروفايل: الاسم والبريد الحقيقيان + رابط عرض الملف الشخصي
    // (الاسم يظهر أيضاً تلميحاً تحت صف السناتر — السنتر النشط — فنتحقق من وجوده)
    expect(screen.getAllByText('مدرس تجريبي').length).toBeGreaterThan(0)
    expect(screen.getByText('teacher@example.com')).toBeInTheDocument()
    expect(screen.getByText('عرض الملف الشخصي')).toBeInTheDocument()
    expect(screen.queryByText('تعديل البروفايل')).not.toBeInTheDocument()

    // عناوين المجموعات الأربع
    for (const heading of ['الحساب والفريق', 'التطبيق والمظهر', 'الربط والتكاملات', 'البيانات والدعم']) {
      expect(screen.getByText(heading)).toBeInTheDocument()
    }

    // صفوف التنقّل لكل الوجهات القائمة
    for (const row of [
      'السناتر ومساحات العمل',
      'فريق العمل (المساعدون)',
      'إعدادات التطبيق',
      'هوية السنتر',
      'الماسكوت دُفّي',
      'خط طباعة المستندات',
      'تثبيت التطبيق',
      'إشعارات Push',
      'صفحة الحجز العامة',
      'باقتك الحالية',
      'استيراد طلاب من Excel',
      'سجل النشاط',
      'النسخ الاحتياطي',
      'تصدير واستيراد',
      'الدعم والملاحظات',
      'حول التطبيق',
    ]) {
      expect(screen.getByText(row)).toBeInTheDocument()
    }

    // قيمة حالية حقيقية: المظهر الحالي «فاتح» بجانب صف إعدادات التطبيق
    expect(screen.getByText('فاتح')).toBeInTheDocument()

    // تسجيل الخروج باقٍ في أسفل الفهرس كما كان
    expect(screen.getByRole('button', { name: 'تسجيل الخروج' })).toBeInTheDocument()

    // صفّا «حسابي» و«حذف الحساب» أُلغيا من الفهرس (أمر مالك 2026-11-30):
    // «حسابي» حُذف نهائياً (محتواه مكرر أو منقول للصفحة الشخصية) ودخول
    // «حذف الحساب» انتقل لأسفل الصفحة الشخصية — لا صفّ لأيٍّ منهما هنا
    expect(screen.queryByText('حسابي')).not.toBeInTheDocument()
    expect(screen.queryByText('حذف الحساب')).not.toBeInTheDocument()

    // بندا مالك 2026-12-01 (30/31): واتساب (الدخول بالهاتف) ومفتاح
    // المزوّد BYOK مخفيان من المدرّس تماماً في v1 (lib/v1Hidden)
    expect(screen.queryByText('واتساب — الدخول بالهاتف (اختياري)')).not.toBeInTheDocument()
    expect(screen.queryByText('مفتاح مزوّد الذكاء (BYOK)')).not.toBeInTheDocument()
  })

  it('renders NO section content inline and NO expandable element', () => {
    const { container } = renderIndex()

    // محتوى قسم «حسابي» (معرّف الحساب) لا يُرسم في الفهرس
    expect(screen.queryByText(/معرّف حسابي/)).not.toBeInTheDocument()
    // محتوى قسم «ملف المدرس» (حقل اسم المدرس) لا يُرسم في الفهرس
    expect(screen.queryByText('اسم المدرس')).not.toBeInTheDocument()
    // لا أكورديون: لا عنصر واحد قابل للتوسّع في الصفحة كلها
    expect(container.querySelectorAll('[aria-expanded]')).toHaveLength(0)
  })

  it('navigates to the section page when a row is clicked', () => {
    renderIndex()
    fireEvent.click(screen.getByText('هوية السنتر'))
    expect(screen.getByText('صفحة هوية السنتر المستقلة')).toBeInTheDocument()
  })

  it('navigates to the profile page when the profile card is clicked', () => {
    renderIndex()
    fireEvent.click(screen.getByRole('button', { name: /عرض الملف الشخصي/ }))
    expect(screen.getByText('صفحة ملف المدرس المستقلة')).toBeInTheDocument()
  })

  it('عنوان «السناتر ومساحات العمل» سطر واحد واسم السنتر تلميح تحته (3A-953)', () => {
    renderIndex()
    const row = screen.getByRole('button', { name: /السناتر ومساحات العمل/ })
    const label = screen.getByText('السناتر ومساحات العمل')
    // الاسم يظهر مرتين: بطاقة البروفايل + تلميح صف السناتر — التلميح داخل الصف
    const hintInRow = screen.getAllByText('مدرس تجريبي').find((el) => row.contains(el))
    expect(hintInRow).toBeDefined()
    expect(row).toContainElement(label)
    // التلميح داخل نفس الصف وتحت العنوان — لا قيمة بجانبه
    expect(label.parentElement).toBe(hintInRow!.parentElement)
  })
})

describe('SettingsPage — مجموعة «البيانات والدعم» بعد تنظيم «المزيد» (3A-955)', () => {
  it('صفّ «الدعم والملاحظات» المدمج يظهر شارة عدّاد غير المقروء للمالك', () => {
    unreadCheck.state = { data: 3 }
    renderIndex()

    const row = screen.getByRole('button', { name: /الدعم والملاحظات/ })
    expect(row).toContainElement(screen.getByText('3'))
  })

  it('لا شارة على صفّ «الدعم والملاحظات» عندما لا توجد ملاحظات غير مقروءة', () => {
    unreadCheck.state = { data: 0 }
    renderIndex()

    const row = screen.getByRole('button', { name: /الدعم والملاحظات/ })
    // الشارة الوحيدة المحتملة في الصف هي العدّاد — لا رقم فيها
    expect(row.querySelector('.bg-warn\\/15')).toBeNull()
  })

  it('ضغط صفّ «الدعم والملاحظات» ينقل لصفحة الدعم المدمجة', () => {
    renderIndex()
    fireEvent.click(screen.getByText('الدعم والملاحظات'))
    expect(screen.getByText('صفحة الدعم والملاحظات المدمجة')).toBeInTheDocument()
  })

  it('صفّ «سجل أخطاء التطبيق» غائب كلياً من الفهرس (بند مالك 33 — مخفي من المدرّس في v1)', () => {
    renderIndex()
    expect(screen.queryByText('سجل أخطاء التطبيق')).not.toBeInTheDocument()
  })
})

describe('SettingsPage — نقطة دخول إدارة المنصة (3A-950)', () => {
  it('renders the «إدارة المنصة» row for a proven platform admin and navigates to /admin', () => {
    adminCheck.state = { data: true, isPending: false }
    renderIndex()

    expect(screen.getByText('لوحة أدمن المنصة')).toBeInTheDocument()
    fireEvent.click(screen.getByText('إدارة المنصة'))
    expect(screen.getByText('لوحة أدمن المنصة المستقلة')).toBeInTheDocument()
  })

  it('renders NO trace of the admin entry for a non-admin', () => {
    adminCheck.state = { data: false, isPending: false }
    const { container } = renderIndex()

    expect(screen.queryByText('إدارة المنصة')).not.toBeInTheDocument()
    expect(screen.queryByText('لوحة أدمن المنصة')).not.toBeInTheDocument()
    expect(container.querySelector('a[href="/admin"], [data-path="/admin"]')).toBeNull()
  })

  it('renders NO admin entry while the admin check is still pending', () => {
    adminCheck.state = { data: undefined, isPending: true }
    renderIndex()

    expect(screen.queryByText('إدارة المنصة')).not.toBeInTheDocument()
    expect(screen.queryByText('لوحة أدمن المنصة')).not.toBeInTheDocument()
  })
})

// ============================================================================
// السحب للتحديث (إصلاح عيب مالك 2026-12-03): فهرس الإعدادات لم يكن
// ملفوفاً بآلية السحب أصلاً. خطافات الصفحة مُحاكاة هنا (كبقية
// الملف) فلا تسجّل استعلامات حقيقية — المسابير أدناه تسجّل مفاتيح
// قراءات الفهرس نفسها في نفس عميل الاستعلامات، والإيماءة الحقيقية
// يجب أن تعيد جلبها كلها.
// ============================================================================

const ptrProbeCounts = vi.hoisted(() => ({ settings: 0, admin: 0, feedback: 0, teacher: 0 }))

function PtrProbes() {
  // ملحوظة: مفتاح ['settings','teacher-settings',…] نفسه تستعمله
  // مرآة دُفّي (useMascotVisible داخل مؤشر السحب) بدالة جلب أخرى —
  // فالمسبار هنا على مفتاح إعدادات آخر تحت نفس البادئة حتى لا
  // يتقاسم الاستعلامَين مراقبٌ واحد بدالة مختلفة.
  useQuery({
    queryKey: ['settings', 'whatsapp-templates', 'c-1'],
    queryFn: async () => {
      ptrProbeCounts.settings += 1
      return null
    },
  })
  useQuery({
    queryKey: ['platform-admin', 'is-admin'],
    queryFn: async () => {
      ptrProbeCounts.admin += 1
      return true
    },
  })
  useQuery({
    queryKey: ['feedback', 'unread', 'c-1'],
    queryFn: async () => {
      ptrProbeCounts.feedback += 1
      return 0
    },
  })
  useQuery({
    queryKey: ['current-teacher', 'u-1', null],
    queryFn: async () => {
      ptrProbeCounts.teacher += 1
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

describe('SettingsPage — السحب للتحديث (إصلاح 2026-12-03)', () => {
  it('الإفلات فوق العتبة يعيد جلب قراءات الفهرس الأربع', async () => {
    const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
    render(
      <QueryClientProvider client={qc}>
        <PtrProbes />
        <MemoryRouter initialEntries={['/settings']}>
          <Routes>
            <Route path="/settings" element={<SettingsPage />} />
          </Routes>
        </MemoryRouter>
      </QueryClientProvider>,
    )
    expect(await screen.findByText('teacher@example.com')).toBeInTheDocument()
    await waitFor(() => expect(ptrProbeCounts.settings).toBe(1))

    const node = screen.getByText('teacher@example.com')
    fireEvent(node, touchEvent('touchstart', 100, 100))
    fireEvent(node, touchEvent('touchmove', 100, 140))
    fireEvent(node, touchEvent('touchmove', 100, 320))
    fireEvent(node, touchEvent('touchend', 100, 320))

    await waitFor(() => {
      expect(ptrProbeCounts.settings).toBe(2)
      expect(ptrProbeCounts.admin).toBe(2)
      expect(ptrProbeCounts.feedback).toBe(2)
      expect(ptrProbeCounts.teacher).toBe(2)
    })
  })
})
