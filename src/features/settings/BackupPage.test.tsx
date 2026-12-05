import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { BackupPage } from './BackupPage'

// ============================================================================
// صفحة النسخ الاحتياطي — السحب للتحديث (إصلاح عيب مالك 2026-12-03):
// الصفحة لم تكن ملفوفة بآلية السحب أصلاً. الاختبار يقود الإيماءة
// الحقيقية ويثبت: (١) الإفلات فوق العتبة يعيد جلب إعدادات المدرس
// (طابع آخر تصدير)، (٢) نص النسخة الملصوق في حقل الاستيراد — حالة
// محلية غير محفوظة — يبقى بعد التحديث (إبطال بلا إعادة تركيب).
// ============================================================================

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: { id: 't-1', display_name: 'مدرس تجريبي' },
    role: 'owner',
    permissions: {},
  }),
}))

vi.mock('./hooks', () => ({
  useTeacherSettings: () => ({ data: { last_export_at: null } }),
  useDownloadBackup: () => ({ mutate: vi.fn(), isPending: false, isError: false, error: null }),
  useImportBackup: () => ({ mutate: vi.fn(), isPending: false, isError: false, error: null }),
}))

// مؤشر دُفّي محايد في الاختبار: لا مرآة تفضيل ولا استعلام إعدادات
vi.mock('../../components/mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
}))

const fetchState = vi.hoisted(() => ({ count: 0 }))

/** مسبار: استعلام إعدادات المدرس الذي تقرؤه الصفحة فعلاً */
function SettingsProbe() {
  const q = useQuery({
    queryKey: ['settings', 'teacher-settings', 't-1'],
    queryFn: async () => {
      fetchState.count += 1
      return fetchState.count
    },
  })
  return <span data-testid="probe-settings">{q.data ?? '…'}</span>
}

function renderPage() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <SettingsProbe />
      <BackupPage />
    </QueryClientProvider>,
  )
}

function touchEvent(type: 'touchstart' | 'touchmove' | 'touchend', x: number, y: number) {
  const event = new Event(type, { bubbles: true, cancelable: true })
  Object.defineProperty(event, 'touches', {
    value: type === 'touchend' ? [] : [{ clientX: x, clientY: y }],
  })
  return event
}

/** سحب من القمة فوق عتبة الإطلاق (إزاحة 220 ← سحب بصري 92 ≥ 64) */
function pullPastThreshold(node: Element) {
  fireEvent(node, touchEvent('touchstart', 100, 100))
  fireEvent(node, touchEvent('touchmove', 100, 140))
  fireEvent(node, touchEvent('touchmove', 100, 320))
  fireEvent(node, touchEvent('touchend', 100, 320))
}

afterEach(() => {
  cleanup()
  fetchState.count = 0
})

describe('BackupPage — نتيجة التحقق ظاهرة دايماً (MR-D91)', () => {
  it('لصق نص تالف: رسالة الخطأ المصممة بتظهر', async () => {
    renderPage()
    const area = screen.getByPlaceholderText(/\{"format": "teacher-app-backup"/)
    fireEvent.change(area, { target: { value: 'not-json{{{' } })
    fireEvent.click(screen.getByRole('button', { name: /التحقق من النسخة الملصوقة/ }))
    expect(await screen.findByText(/الملف مش JSON صالح/)).toBeTruthy()
  })

  it('لصق نسخة سليمة: رسالة النجاح بتظهر بعدّاداتها', async () => {
    renderPage()
    const backup = JSON.stringify({
      format: 'teacher-app-backup',
      version: 1,
      exported_at: '2026-12-01T00:00:00.000Z',
      teacher_id: 't-1',
      data: { students: [{ id: 's-1' }] },
    })
    const area = screen.getByPlaceholderText(/\{"format": "teacher-app-backup"/)
    fireEvent.change(area, { target: { value: backup } })
    fireEvent.click(screen.getByRole('button', { name: /التحقق من النسخة الملصوقة/ }))
    expect(await screen.findByText(/النسخة سليمة/)).toBeTruthy()
  })
})

describe('BackupPage — السحب للتحديث', () => {
  it('الإفلات فوق العتبة يعيد جلب الإعدادات ونص اللصق المحلي يبقى', async () => {
    renderPage()
    expect(await screen.findByText('1', { selector: '[data-testid="probe-settings"]' })).toBeInTheDocument()

    const paste = screen.getByPlaceholderText('{"format": "teacher-app-backup", ...}')
    fireEvent.change(paste, { target: { value: '{"format":"draft"}' } })
    expect(paste).toHaveValue('{"format":"draft"}')

    pullPastThreshold(paste)

    await waitFor(() =>
      expect(screen.getByTestId('probe-settings')).toHaveTextContent('2'),
    )
    expect(fetchState.count).toBe(2)
    expect(paste).toHaveValue('{"format":"draft"}')
  })
})
