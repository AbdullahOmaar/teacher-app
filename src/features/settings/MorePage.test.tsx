import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { MorePage } from './MorePage'

// ============================================================================
// قائمة «المزيد» (3A-955 — خطة معتمدة 2026-11-29): 10 صفوف شغل يومي
// + صفّ «الحفظ والقرآن» (قرار مالك 2026-11-30 — صفحة «قريبًا»
// مصممة) — بنود البيانات والدعم (استيراد/سجل نشاط/نسخ احتياطي/تصدير/
// دعم وملاحظات) انتقلت لمجموعة «البيانات والدعم» في فهرس الإعدادات.
// الاختبار يثبّت القائمة النهائية حرفياً + أن الضغط ينقل فعلاً.
// ============================================================================

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 'c-1',
    teacher: { id: 'c-1', display_name: 'مدرس تجريبي' },
    role: 'owner',
    permissions: {},
    ownTeacher: null,
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('../newFeatures/hooks', () => ({
  useNewFeatures: () => ({ isUnseen: () => false }),
}))

vi.mock('../../lib/routePrefetch', () => ({
  prefetchRoute: vi.fn(),
  prefetchRoutesIdle: vi.fn(() => () => undefined),
  registerRouteLoaders: vi.fn(),
}))

function renderMore() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/more']}>
        <Routes>
          <Route path="/more" element={<MorePage />} />
          <Route path="/groups" element={<p>صفحة المجموعات المستقلة</p>} />
          <Route path="/quran" element={<p>صفحة الحفظ والقرآن المستقلة</p>} />
          <Route path="/settings" element={<p>فهرس الإعدادات المستقل</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => cleanup())

const KEPT_ROWS = [
  'الجدول والتقويم',
  'المجموعات',
  'الامتحانات والدرجات',
  'متابعة الواجبات',
  'الحفظ والقرآن',
  'المساعد الذكي',
  'المصروفات والأرباح',
  'التحليلات',
  'بوابة ولي الأمر',
  'إعلانات المنصة',
  'الإعدادات',
]

const MOVED_ROWS = [
  'استيراد طلاب من Excel',
  'سجل النشاط',
  'ملاحظاتك لفريق مستر',
  'الدعم الفني',
  'النسخ الاحتياطي',
  'تصدير واستيراد',
]

describe('MorePage — تنظيم «المزيد» (3A-955)', () => {
  it('renders exactly the 11 rows (10 daily-work + quran) and none of the moved data/support rows', () => {
    renderMore()

    for (const row of KEPT_ROWS) {
      expect(screen.getByText(row)).toBeInTheDocument()
    }
    for (const row of MOVED_ROWS) {
      expect(screen.queryByText(row)).not.toBeInTheDocument()
    }
    // بلا شارة ملاحظات هنا إطلاقاً — الشارة انتقلت مع البند المدمج
    // لصفّ «الدعم والملاحظات» في فهرس الإعدادات
    expect(screen.queryByText('ملاحظاتك لفريق مستر')).not.toBeInTheDocument()
  })

  it('navigates to the section page when a row is clicked', () => {
    renderMore()
    fireEvent.click(screen.getByText('المجموعات'))
    expect(screen.getByText('صفحة المجموعات المستقلة')).toBeInTheDocument()
  })

  it('the quran row navigates to the standalone quran page', () => {
    renderMore()
    fireEvent.click(screen.getByText('الحفظ والقرآن'))
    expect(screen.getByText('صفحة الحفظ والقرآن المستقلة')).toBeInTheDocument()
  })

  it('the settings row navigates to the settings index', () => {
    renderMore()
    fireEvent.click(screen.getByText('الإعدادات'))
    expect(screen.getByText('فهرس الإعدادات المستقل')).toBeInTheDocument()
  })
})
