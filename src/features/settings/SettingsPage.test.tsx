import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { SettingsPage } from './SettingsPage'

// ============================================================================
// فهرس الإعدادات (حكم المالك 2026-11-28 — MR-D28): كل قسم صفحة مستقلة.
// الاختبار يثبّت أن الفهرس بطاقة بروفايل + صفوف تنقّل مجمّعة فقط — لا
// محتوى قسم inline ولا أي عنصر قابل للتوسّع (aria-expanded) — وأن
// الضغط على صف/بطاقة البروفايل ينقل لمسار القسم فعلاً.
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
          <Route path="/settings/brand" element={<p>صفحة هوية السنتر المستقلة</p>} />
          <Route path="/settings/profile" element={<p>صفحة ملف المدرس المستقلة</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
})

describe('SettingsPage — فهرس الإعدادات (MR-D28)', () => {
  it('renders the profile card + grouped navigation rows only', () => {
    renderIndex()

    // بطاقة البروفايل: الاسم والبريد الحقيقيان + رابط تعديل البروفايل
    // (الاسم يظهر أيضاً كقيمة صف السناتر — السنتر النشط — فنتحقق من وجوده)
    expect(screen.getAllByText('مدرس تجريبي').length).toBeGreaterThan(0)
    expect(screen.getByText('teacher@example.com')).toBeInTheDocument()
    expect(screen.getByText('تعديل البروفايل')).toBeInTheDocument()

    // عناوين المجموعات الأربع
    for (const heading of ['الحساب والفريق', 'التطبيق والمظهر', 'الربط والتكاملات', 'البيانات والدعم']) {
      expect(screen.getByText(heading)).toBeInTheDocument()
    }

    // صفوف التنقّل لكل الوجهات القائمة
    for (const row of [
      'حسابي',
      'السناتر ومساحات العمل',
      'فريق العمل (المساعدون)',
      'حذف الحساب',
      'إعدادات التطبيق',
      'هوية السنتر',
      'الماسكوت دُفّي',
      'خط طباعة المستندات',
      'تثبيت التطبيق',
      'إشعارات Push',
      'واتساب — الدخول بالهاتف (اختياري)',
      'مفتاح مزوّد الذكاء (BYOK)',
      'صفحة الحجز العامة',
      'باقتك الحالية',
      'النسخ الاحتياطي',
      'تصدير واستيراد',
      'سجل أخطاء التطبيق',
      'حول التطبيق',
    ]) {
      expect(screen.getByText(row)).toBeInTheDocument()
    }

    // قيمة حالية حقيقية: المظهر الحالي «فاتح» بجانب صف إعدادات التطبيق
    expect(screen.getByText('فاتح')).toBeInTheDocument()

    // تسجيل الخروج باقٍ في أسفل الفهرس كما كان
    expect(screen.getByRole('button', { name: 'تسجيل الخروج' })).toBeInTheDocument()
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
    fireEvent.click(screen.getByRole('button', { name: /تعديل البروفايل/ }))
    expect(screen.getByText('صفحة ملف المدرس المستقلة')).toBeInTheDocument()
  })
})
