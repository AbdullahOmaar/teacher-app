import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { HomeworkPage } from './HomeworkPage'

// MR-D92: تعليم «سلّم» لحصة قادمة (تاريخها بعد النهاردة) كان بيتحفظ
// عادي — بقى مقفولاً: ملحوظة مصممة في كارت الحصة + أزرار التبديل
// معطّلة + لا شيء يدخل قائمة المزامنة. وحصة النهاردة بتتعلّم عادي.
const state = vi.hoisted(() => ({
  sessionDate: '',
  enqueue: vi.fn(),
}))

function datePlus(days: number): string {
  const d = new Date()
  d.setDate(d.getDate() + days)
  const p = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`
}

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: { id: 't-1', display_name: 'مدرس تجريبي' },
    role: 'owner',
    permissions: {},
  }),
}))

vi.mock('../groups/hooks', () => ({
  useGroups: () => ({ data: [{ id: 'g1', name: 'مجموعة الاختبار' }] }),
}))

vi.mock('../schedule/hooks', () => ({
  SCHED: {},
  useGeneration: () => ({ isSuccess: true }),
}))

vi.mock('../attendance/hooks', () => ({
  ATT: {},
  useSessionById: () => ({ data: undefined }),
  useSessionRoster: () => ({ data: [{ id: 's1', name: 'طالب اختبار' }], isPending: false }),
  useSessionAttendance: () => ({
    data: [{ session_id: 'sess-1', student_id: 's1', status: 'p', homework_done: false }],
    isPending: false,
  }),
}))

vi.mock('./hooks', () => ({
  useGroupSessions: () => ({
    data: [
      {
        id: 'sess-1',
        teacher_id: 't-1',
        group_id: 'g1',
        session_date: state.sessionDate,
        start_time: '15:00',
        duration_minutes: 60,
        kind: 'regular',
        status: 'scheduled',
        origin_session_id: null,
        note: null,
        created_at: '2026-01-01T00:00:00Z',
        updated_at: '2026-01-01T00:00:00Z',
      },
    ],
    isPending: false,
  }),
  useHomeworkMarks: () => ({ data: [], isPending: false }),
}))

vi.mock('../attendance/offlineQueue', () => ({
  enqueueStored: state.enqueue,
}))

vi.mock('../attendance/useOfflineSync', () => ({
  useOfflineSync: () => ({ pendingCount: 0, isSyncing: false }),
  useOnlineStatus: () => true,
}))

vi.mock('../attendance/SyncStatusBar', () => ({
  SyncStatusBar: () => null,
}))

vi.mock('../../components/mascot/useMascotVisible', () => ({
  useMascotVisible: () => false,
  usePrefersReducedMotion: () => false,
}))

function renderPage() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter>
        <HomeworkPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

function hwToggle(container: HTMLElement) {
  const btn = container.querySelector('button[title*="سلّم"]')
  if (!btn) throw new Error('homework toggle missing')
  return btn as HTMLButtonElement
}

describe('HomeworkPage — قفل الحصة القادمة (MR-D92)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('حصة بعد أسبوع: ملحوظة القفل ظاهرة والتبديل معطّل ولا مزامنة', async () => {
    state.sessionDate = datePlus(7)
    const { container } = renderPage()
    expect(await screen.findByText(/الحصة دي لسه ما جاتش/)).toBeTruthy()
    const toggle = hwToggle(container)
    expect(toggle.disabled).toBe(true)
    fireEvent.click(toggle)
    expect(state.enqueue).not.toHaveBeenCalled()
  })

  it('حصة النهاردة: لا ملحوظة قفل والتبديل شغال وبيزامن', async () => {
    state.sessionDate = datePlus(0)
    const { container } = renderPage()
    expect(await screen.findByText('طالب اختبار')).toBeTruthy()
    expect(screen.queryByText(/الحصة دي لسه ما جاتش/)).toBeNull()
    const toggle = hwToggle(container)
    expect(toggle.disabled).toBe(false)
    fireEvent.click(toggle)
    expect(state.enqueue).toHaveBeenCalled()
  })
})
