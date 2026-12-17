import { cleanup, fireEvent, render, screen, within } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import type { AppAlert } from '../../features/notifications/api'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../lib/defaultAvatar'
import { t } from '../../i18n'
import { AppShell } from './AppShell'

// ============================================================================
// AppShell — أفاتار شريط التطبيق يفتح صفحة البروفايل الشخصية (3A-953)
// ============================================================================

// تنبيهات القشرة قابلة للضبط لكل حالة (MR-D46): الشارة تعدّ عناصر
// التنبيهات غير الصامتة لا أنواعها
const homeAlertsState = vi.hoisted(() => ({ data: [] as AppAlert[] }))

vi.mock('../../hooks/useTheme', () => ({
  useTheme: () => ({ toggle: vi.fn() }),
}))

const h = vi.hoisted(() => ({
  avatarUrl: null as string | null,
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacher: {
      id: 'c-1',
      display_name: 'مدرس تجريبي',
      avatar_url: h.avatarUrl,
    },
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('../../features/home/hooks', () => ({
  useHomeAlerts: () => ({ data: homeAlertsState.data }),
}))

vi.mock('../../features/newFeatures/hooks', () => ({
  useNewFeatures: () => ({ unseen: [] }),
}))

vi.mock('../../hooks/useAccountDeleted', () => ({
  useAccountDeletedAt: () => null,
}))

vi.mock('../../features/attendance/SyncBridge', () => ({
  AttendanceSyncBridge: () => null,
}))

vi.mock('../../features/feedback/hooks', () => ({
  useFeedbackUnreadCount: () => ({ data: 0 }),
}))

vi.mock('../../features/auth/Onboarding', () => ({
  Onboarding: () => null,
}))

vi.mock('../../features/layout/AccountDeletedScreen', () => ({
  AccountDeletedScreen: () => null,
}))

vi.mock('../../components/ui/InstallButton', () => ({
  InstallButton: () => null,
}))

function renderShell(initialPath = '/') {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={[initialPath]}>
        <Routes>
          <Route element={<AppShell />}>
            <Route path="/" element={<p>الصفحة الرئيسية</p>} />
            <Route path="/profile" element={<p>صفحة البروفايل</p>} />
            <Route path="/settings" element={<p>صفحة الإعدادات</p>} />
            <Route path="/announcements" element={<p>صفحة الإعلانات</p>} />
            <Route path="/support" element={<p>صفحة الدعم</p>} />
            <Route path="/profile-page/posts" element={<p>منشورات</p>} />
            <Route path="/profile-page" element={<p>الصفحة الشخصية</p>} />
          </Route>
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
  h.avatarUrl = null
})

describe('AppShell — عنوان الشريط العلوي لكل شاشة (2026-12-18)', () => {
  it('الصفحة الرئيسية: «الرئيسية»', () => {
    renderShell('/')
    expect(screen.getAllByText(t('shell.title.home')).length).toBeGreaterThan(0)
  })

  it.each([
    ['/announcements', t('settings.moreAnnouncements')],
    ['/support', t('settings.moreSupport')],
    ['/profile-page', t('profile.manageTitle')],
    ['/profile-page/posts', t('profile.postsManageTitle')],
  ])('%s بيعرض عنوانه الصحيح مش «الرئيسية»', (path, title) => {
    renderShell(path)
    const header = screen.getByRole('banner')
    expect(within(header).getByText(title)).toBeInTheDocument()
    expect(within(header).queryByText(t('shell.title.home'))).not.toBeInTheDocument()
  })
})

describe('AppShell — أفاتار شريط التطبيق (3A-953)', () => {
  it('الضغط على الأفاتار يفتح صفحة البروفايل الشخصية — لا صفحة الإعدادات', () => {
    renderShell()

    const avatar = screen.getByRole('button', { name: 'الملف الشخصي' })
    expect(avatar).toBeInTheDocument()
    fireEvent.click(avatar)
    expect(screen.getByText('صفحة البروفايل')).toBeInTheDocument()
    expect(screen.queryByText('صفحة الإعدادات')).not.toBeInTheDocument()
  })
})

describe('AppShell — أفاتار غير آمن (MR-D52)', () => {
  it('رابط javascript: لا يُرسم إطلاقاً — الصورة الافتراضية المصمّمة بديلاً (MR-D79)', () => {
    h.avatarUrl = 'javascript:alert(1)'
    renderShell()

    const avatar = screen.getByRole('button', { name: 'الملف الشخصي' })
    // الصورة بلا alt نصي (alt="") فلا تُسأل بدور img — الاستعلام DOM مباشر
    const img = avatar.querySelector('img')
    expect(img).not.toBeNull()
    expect(img?.getAttribute('src')).toBe(DEFAULT_TEACHER_AVATAR_SRC)
    expect(img?.getAttribute('src')).not.toContain('javascript:')
    expect(within(avatar).queryByText('م')).toBeNull()
  })

  it('رابط https سليم يُرسم كصورة', () => {
    h.avatarUrl = 'https://cdn.example.com/a.png'
    renderShell()

    const avatar = screen.getByRole('button', { name: 'الملف الشخصي' })
    const img = avatar.querySelector('img')
    expect(img).not.toBeNull()
    expect(img?.getAttribute('src')).toBe('https://cdn.example.com/a.png')
  })

  it('رابط سليم الشكل لكن مكسور التحميل يسقط على الصورة الافتراضية (إكمال MR-D79)', () => {
    h.avatarUrl = 'https://cdn.example.com/dead.png'
    renderShell()

    const avatar = screen.getByRole('button', { name: 'الملف الشخصي' })
    const img = avatar.querySelector('img')
    expect(img?.getAttribute('src')).toBe('https://cdn.example.com/dead.png')
    fireEvent.error(img!)
    expect(img?.getAttribute('src')).toBe(DEFAULT_TEACHER_AVATAR_SRC)
  })
})

describe('AppShell — شارة الجرس تعدّ عناصر التنبيهات (MR-D46)', () => {
  const alert = (kind: AppAlert['kind'], silent = false): AppAlert => ({
    kind,
    text: 'تنبيه',
    to: '/notifications',
    ...(silent ? { silent: true } : {}),
  })

  // نطاق الاستعلام = حاوية هذا الـrender بالذات، لا document كله
  // (ملاحظة: ظهرت شارة قديمة «5» داخل render سابق أثناء التشغيل —
  // الـquery العام يلتقط أول زر جرس في الصفحة)
  const bellBadge = (container: HTMLElement) => {
    // زر الجرس في الشريط العلوي وحده يحمل aria-label «الإشعارات»؛
    // نسخة الشريط الجانبي بلا aria-label (اسمها من محتواها مع العدد)
    const bell = container.querySelector('button[aria-label="الإشعارات"]')
    if (!bell) throw new Error('زر الجرس غير موجود')
    return within(bell as HTMLElement)
  }

  beforeEach(() => {
    homeAlertsState.data = []
  })

  it('الشارة تساوي عدّ عناصر الصفحة: متأخرتان + درجة منخفضة + تنبيهان آخران = 5 لا 3 أنواع', () => {
    homeAlertsState.data = [
      alert('fin'),
      alert('fin'),
      alert('grade'),
      alert('att'),
      alert('absence'),
    ]
    const { container } = renderShell()
    expect(bellBadge(container).getByText('5')).toBeInTheDocument()
  })

  it('عنصران من النوع نفسه يُجمعان: متأخرتان = 2 لا نوع واحد', () => {
    homeAlertsState.data = [alert('fin'), alert('fin')]
    const { container } = renderShell()
    expect(bellBadge(container).getByText('2')).toBeInTheDocument()
  })

  it('التنبيه الصامت لا يرفع الشارة: عنصران غير صامتين + معلومة نسخ احتياطي = 2', () => {
    homeAlertsState.data = [alert('fin'), alert('grade'), alert('backup', true)]
    const { container } = renderShell()
    expect(bellBadge(container).getByText('2')).toBeInTheDocument()
  })
})

describe('AppShell — سطر ختم الإصدار محصور برّه القشرة (قرار المالك 2026-12-02)', () => {
  it('لا يظهر سطر الإصدار في فوتر القشرة داخل التطبيق', () => {
    renderShell()
    expect(screen.queryByText(/الإصدار/)).not.toBeInTheDocument()
  })
})
