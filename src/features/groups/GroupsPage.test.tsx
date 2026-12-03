import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { GroupRow } from '../../types/database'
import { GroupsPage } from './GroupsPage'

// ============================================================================
// كارت المجموعة — موضع اسم المساعد (قاعدة المالك الثابتة 2026-12-03،
// تصحيح 06:07): اسم المساعد في سطر مستقل تحت اسم المجموعة مباشرة — لا
// قصاده ولا جنبه أبداً. القاعدة بتحل محل موضع MR-D41 (الشارة جنب الاسم
// في سطر الاسم نفسه). وضمانا تصحيح 2026-11-30 باقيان كاملين: لا قصّ
// بنقاط لأي نص في الكارت — الاسم يلتف عند طوله والشارة تلتف داخل
// كبسولتها (break-words، بلا truncate وبلا سقف صامت).
// الاختبارات تثبّت: الشارة في السطر التالي لسطر الاسم مباشرة (الأخ
// التالي لصف الاسم داخل عمود الاسم)، وليست داخل صف الاسم نفسه، والاسم
// الكامل للمساعد الطويل في النشطة والمؤرشفة، وغياب كلاس القصّ عن الاسم
// والشارة، وبقاء شارة «مؤرشفة» في سطر الاسم.
// ============================================================================

const LONG_ASSISTANT = 'نورهان طارق السيد حسن عبد الرحمن'
const ASSISTANT_LINE = `مساعد: ${LONG_ASSISTANT}`

function groupRow(partial: Record<string, unknown>): GroupRow {
  return {
    id: 'g-1',
    teacher_id: 't-1',
    name: 'مجموعة الرياضيات — الصف الثالث الثانوي',
    assistant_name: LONG_ASSISTANT,
    archived_at: null,
    billing_type: 'monthly_fixed',
    price: 300,
    capacity: 20,
    room: 'قاعة 1',
    slots: [{ day: 0, start_time: '17:00', duration_minutes: 60 }],
    days: [0],
    start_time: '17:00',
    duration_minutes: 60,
    ...partial,
  } as unknown as GroupRow
}

const ACTIVE_WITH_ASSISTANT = groupRow({ id: 'g-active' })
const ACTIVE_NO_ASSISTANT = groupRow({
  id: 'g-plain',
  name: 'مجموعة الفيزياء — الصف الأول الثانوي',
  assistant_name: null,
})
const ARCHIVED_WITH_ASSISTANT = groupRow({
  id: 'g-archived',
  name: 'مجموعة الكيمياء — دفعة 2025',
  archived_at: '2026-11-01T00:00:00Z',
})

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: { id: 't-1', display_name: 'مدرس تجريبي' },
    role: 'owner',
    permissions: { can_manage_groups: true },
    ownTeacher: null,
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('../../hooks/useActivationGate', () => ({
  useActivationGate: () => ({ guard: () => true }),
}))

vi.mock('./hooks', () => ({
  useGroups: () => ({
    data: [ACTIVE_WITH_ASSISTANT, ACTIVE_NO_ASSISTANT, ARCHIVED_WITH_ASSISTANT],
    isPending: false,
    error: null,
  }),
  useActiveEnrollmentCounts: () => ({
    data: new Map<string, number>(),
    isPending: false,
    error: null,
  }),
}))

vi.mock('./GroupFormSheet', () => ({
  GroupFormSheet: () => null,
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

afterEach(() => cleanup())

describe('GroupsPage — موضع اسم المساعد في كارت المجموعة (قاعدة 2026-12-03)', () => {
  it('renders the assistant on its own line directly beneath the group name, not in the name row', () => {
    renderGroups()

    const nameEl = screen.getByText(ACTIVE_WITH_ASSISTANT.name)
    const assistantEl = screen.getByText(ASSISTANT_LINE)

    // سطر الاسم نفسه لا يحتوي الشارة — الاسم وحده (وشارة الأرشفة) في الصف
    const nameRow = nameEl.parentElement
    expect(nameRow).not.toBeNull()
    expect(nameRow!.contains(assistantEl)).toBe(false)
    // سطر المساعد هو الأخ التالي مباشرة لصف الاسم داخل عمود الاسم
    const assistantLine = nameRow!.nextElementSibling
    expect(assistantLine).not.toBeNull()
    expect(assistantLine!.contains(assistantEl)).toBe(true)
    // وترتيب DOM: المساعد بعد الاسم لا قبله
    expect(
      nameEl.compareDocumentPosition(assistantEl) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy()
  })

  it('shows a long assistant name in full on an active card with no truncation class', () => {
    renderGroups()

    const assistantEl = screen.getByText(ASSISTANT_LINE)
    expect(assistantEl.textContent).toBe(ASSISTANT_LINE)
    expect(assistantEl.className).not.toContain('truncate')
    // الالتفاف داخل الكبسولة مسموح (break-words) — القصّ بنقاط ممنوع
    expect(assistantEl.className).toContain('break-words')
  })

  it('shows a long assistant name in full on an archived card too, with the archived badge kept', () => {
    renderGroups()

    fireEvent.click(screen.getByText('المؤرشفة'))

    const assistantEl = screen.getByText(ASSISTANT_LINE)
    expect(assistantEl.textContent).toBe(ASSISTANT_LINE)
    expect(assistantEl.className).not.toContain('truncate')
    // شارة الأرشفة باقية في سطر الاسم كما هي، والمساعد في السطر تحته
    expect(screen.getByText('مؤرشفة')).toBeTruthy()
    const nameEl = screen.getByText(ARCHIVED_WITH_ASSISTANT.name)
    const nameRow = nameEl.parentElement!
    expect(nameRow.contains(screen.getByText('مؤرشفة'))).toBe(true)
    expect(nameRow.contains(assistantEl)).toBe(false)
    expect(nameRow.nextElementSibling!.contains(assistantEl)).toBe(true)
  })

  it('does not truncate the group name itself', () => {
    renderGroups()

    const nameEl = screen.getByText(ACTIVE_WITH_ASSISTANT.name)
    expect(nameEl.className).not.toContain('truncate')
    expect(nameEl.className).toContain('break-words')
  })

  it('renders no assistant badge for a group without an assistant', () => {
    renderGroups()

    // مجموعة واحدة بس بمساعد في العرض النشط — شارة مساعد واحدة فقط
    expect(screen.getAllByText(/^مساعد:/)).toHaveLength(1)
    expect(screen.getByText(ACTIVE_NO_ASSISTANT.name)).toBeTruthy()
  })
})
