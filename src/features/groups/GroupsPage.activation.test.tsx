import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import type { GroupRow } from '../../types/database'
import { GroupsPage } from './GroupsPage'

// عيب e2e ١١ ديسمبر: حساب جديد «مستني موافقة» كان زر «إنشاء مجموعة» فيه
// بيضغط ومفيش أي حاجة تحصل — لا نموذج ولا رسالة. البانر فوق بيقول إن
// الحساب مش مفعّل، فالسكوت بيخلّي المستخدم يفتكر التطبيق باظ. القاعدة:
// كل إجراء مقفول بسبب التفعيل يقول السبب، جوه الصفحة مش توست عابر.

const group: GroupRow = {
  id: 'g-1',
  teacher_id: 't-1',
  name: 'مجموعة السبت',
  assistant_name: null,
  archived_at: null,
  billing_type: 'monthly_fixed',
  price: 300,
  capacity: 2,
  room: null,
  slots: [{ day: 6, start_time: '17:00', duration_minutes: 60 }],
  days: [6],
  start_time: '17:00',
  duration_minutes: 60,
} as unknown as GroupRow

const activation = vi.hoisted(() => ({
  state: { known: true, activated: false } as { known: boolean; activated: boolean },
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: { id: 't-1', display_name: 'مدرس جديد' },
    role: 'owner',
    permissions: { can_manage_groups: true },
    ownTeacher: null,
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('../../hooks/useActivationGate', () => ({
  useActivationGate: () => ({
    ...activation.state,
    guard: () => activation.state.activated,
  }),
}))

vi.mock('./hooks', () => ({
  useGroups: () => ({ data: [group], isPending: false, error: null }),
  useActiveEnrollmentCounts: () => ({
    data: new Map<string, number>([['g-1', 2]]),
    isPending: false,
    error: null,
  }),
}))

vi.mock('./GroupFormSheet', () => ({
  GroupFormSheet: () => <div data-testid="group-form-sheet" />,
}))

function renderGroups() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/groups']}>
        <Routes>
          <Route path="/groups" element={<GroupsPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => {
  cleanup()
  activation.state = { known: true, activated: false }
})

describe('GroupsPage — حساب مستني التفعيل: الزر يقول السبب (عيب ١١ ديسمبر)', () => {
  it('الضغط على «إنشاء مجموعة» بيعرض رسالة التفعيل ومش بيفتح النموذج', () => {
    renderGroups()
    expect(screen.queryByTestId('group-form-sheet')).toBeNull()
    fireEvent.click(screen.getByLabelText(t('groups.fabAria')))
    expect(screen.queryByTestId('group-form-sheet')).toBeNull()
    const alerts = screen.getAllByRole('alert')
    expect(alerts.some((a) => a.textContent?.includes(t('common.accountNotActivated')))).toBe(true)
  })

  it('الرسالة ظاهرة من أول ما الصفحة تفتح — مش بعد الضغط بس', () => {
    renderGroups()
    const alerts = screen.getAllByRole('alert')
    expect(alerts.some((a) => a.textContent?.includes(t('common.accountNotActivated')))).toBe(true)
  })

  it('حساب مفعّل: مفيش رسالة، والنموذج بيفتح عادي', () => {
    activation.state = { known: true, activated: true }
    renderGroups()
    expect(screen.queryByText(t('common.accountNotActivated'), { exact: false })).toBeNull()
    fireEvent.click(screen.getByLabelText(t('groups.fabAria')))
    expect(screen.getByTestId('group-form-sheet')).toBeTruthy()
  })
})
