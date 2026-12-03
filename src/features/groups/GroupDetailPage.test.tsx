import { cleanup, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { GroupDetailPage } from './GroupDetailPage'
import type { GroupRow } from '../../types/database'
import { t } from '../../i18n'

// ===========================================================================
// شارة «موقوف» في قائمة طلاب المجموعة (بلاغ المالك 2026-12-02 على بناء
// 8a8fb82 — «كلمة موقوف متصلحتش»): إصلاح تشريح الشارة 3A-651 (كوميت
// 5acc5e2 — inline-flex بدل span inline حتى لا تنكسر الكبسولة داخل سطر
// الاسم) وصل لقائمة الطلاب (بطاقة وجدول) وفات سطح المجموعة، فبقيت شارة
// القائمة هنا بالتشريح الأصلي (2026-11-20) تنكسر داخل سطر الاسم.
// هذه الحالات تثبّت: الشارة تظهر للطالب الموقوف فقط، وبتشريح الكبسولة
// الكامل المطابق لقائمة الطلاب (inline-flex + nowrap + leading-none).
//
// وموضعها (حكم المالك المصحَّح 2026-12-03 06:07 — يلغي ملحوظة 06:05):
// #275 أصلح التشريح لكن الشارة بقيت ملزوقة في الاسم على نفس السطر
// (ms-2 بعده مباشرة) فزحمته (مثال المالك: سارة فاطمة شعبان). الحكم:
// سطر الاسم صف flex مبرَّر — الاسم في طرف والشارة مثبّتة في الطرف
// الآخر من نفس السطر؛ لا ملزوقة في الاسم ولا نازلة في سطر التفاصيل.
// ===========================================================================

type RosterRow = {
  id: string
  teacher_id: string
  student_id: string
  group_id: string
  price_override: number | null
  prepaid_sessions: number | null
  created_at: string
  student_name: string
  student_code: string
  student_paused: boolean
}

const group: GroupRow = {
  id: 'g-1',
  teacher_id: 't-1',
  name: 'فيزياء — أولى ثانوي مكثفة (الجمعة)',
  billing_type: 'monthly_fixed',
  price: 400,
  days: [5],
  start_time: '16:00:00',
  duration_minutes: 90,
  slots: null,
  room: null,
  capacity: 20,
  assistant_name: null,
  links: [],
  created_at: '2026-09-01T07:00:00Z',
  updated_at: '2026-09-01T07:00:00Z',
  archived_at: null,
}

const roster: RosterRow[] = [
  {
    id: 'e-1',
    teacher_id: 't-1',
    student_id: 'st-paused',
    group_id: 'g-1',
    price_override: null,
    prepaid_sessions: 8,
    created_at: '2026-09-02T07:00:00Z',
    student_name: 'سارة فاطمة شعبان',
    student_code: 'ZJR6KGP6',
    student_paused: true,
  },
  {
    id: 'e-2',
    teacher_id: 't-1',
    student_id: 'st-active',
    group_id: 'g-1',
    price_override: null,
    prepaid_sessions: null,
    created_at: '2026-09-02T07:00:00Z',
    student_name: 'ريم حسن شعبان',
    student_code: 'M3E47WAJ',
    student_paused: false,
  },
]

const queryStub = (data: unknown) => ({ data, isPending: false, error: null })
const mutationStub = () => ({ mutate: vi.fn(), mutateAsync: vi.fn(), isPending: false })

// مجموعة قابلة للتبديل لكل اختبار (افتراضياً الثابتة فوق بلا مساعد) —
// لاختبارات موضع اسم المساعد في ترويسة التفاصيل.
const groupOverride = vi.hoisted(() => ({ current: null as GroupRow | null }))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: null,
    role: 'owner',
    permissions: {},
    ownTeacher: null,
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('./hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('./hooks')>()
  return {
    ...actual,
    useGroup: () => queryStub(groupOverride.current ?? group),
    useGroups: () => queryStub([group]),
    useGroupRoster: () => queryStub(roster),
    useWaitlist: () => queryStub([]),
    useGroupFootprint: () => queryStub(undefined),
    useAddWaitlistEntry: () => mutationStub(),
    useAcceptWaitlistEntry: () => mutationStub(),
    useDeleteWaitlistEntry: () => mutationStub(),
    useSetGroupArchived: () => mutationStub(),
    useDeleteGroup: () => mutationStub(),
  }
})

vi.mock('../students/hooks', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../students/hooks')>()
  return {
    ...actual,
    useStudents: () => queryStub([]),
  }
})

vi.mock('../../components/ui/toast', () => ({
  useToast: () => vi.fn(),
}))

vi.mock('./GroupBookingLinkCard', () => ({ GroupBookingLinkCard: () => null }))
vi.mock('./GroupStarCheer', () => ({ GroupStarCheer: () => null }))
vi.mock('./GroupFormSheet', () => ({ GroupFormSheet: () => null }))
vi.mock('../students/EnrollStudentSheet', () => ({ EnrollStudentSheet: () => null }))

function renderPage() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/groups/g-1']}>
        <Routes>
          <Route path="/groups/:id" element={<GroupDetailPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

afterEach(() => cleanup())

describe('GroupDetailPage — شارة «موقوف» في قائمة الطلاب', () => {
  it('تظهر للموقوف فقط وبتشريح الكبسولة الكامل (inline-flex) زي قائمة الطلاب', () => {
    renderPage()
    expect(screen.getByText('سارة فاطمة شعبان')).toBeInTheDocument()
    expect(screen.getByText('ريم حسن شعبان')).toBeInTheDocument()

    const badges = screen.getAllByText(t('groups.badgePaused'))
    expect(badges).toHaveLength(1)
    const badge = badges[0]!
    // التشريح المُصلح (3A-651): كبسولة لا تنكسر داخل سطر الاسم
    expect(badge.className).toContain('inline-flex')
    expect(badge.className).toContain('items-center')
    expect(badge.className).toContain('whitespace-nowrap')
    expect(badge.className).toContain('leading-none')
    // الشارة داخل صف الطالبة الموقوفة نفسها (رابط ملفها) مش أي صف تاني
    expect(badge.closest('a')?.getAttribute('href')).toBe('/students/st-paused')
  })

  it('الموضع المصحَّح (06:07): الشارة في آخر سطر الاسم نفسه — صف flex مبرَّر، لا ملزوقة ولا في سطر التفاصيل', () => {
    renderPage()
    const badge = screen.getAllByText(t('groups.badgePaused'))[0]!

    // سطر الاسم صف flex بـjustify-between: الاسم طرف والشارة الطرف الآخر
    const line = badge.parentElement
    expect(line?.className).toContain('flex')
    expect(line?.className).toContain('justify-between')
    // الاسم أول عنصر في السطر والشارة آخر عنصر فيه
    expect(line?.firstElementChild?.textContent).toBe('سارة فاطمة شعبان')
    expect(line?.lastElementChild).toBe(badge)
    // مش ملزوقة في الاسم: لا هامش بداية يلصقها بالنص مباشرة
    expect(badge.className).not.toContain('ms-2')
    // ومش في سطر التفاصيل: سطر التفاصيل هو الشقيق التالي لحاوية العنوان
    // داخل عمود الصف، والشارة ليست من ذريته
    const detailsLine = line?.parentElement?.nextElementSibling
    expect(detailsLine).not.toBeNull()
    expect(detailsLine?.contains(badge)).toBe(false)
  })

  it('صف الموقوف باهت (opacity-60) وصف النشط لا — سلوك قائم لا يتغيّر', () => {
    renderPage()
    const pausedLink = screen.getByText('سارة فاطمة شعبان').closest('a')
    const activeLink = screen.getByText('ريم حسن شعبان').closest('a')
    expect(pausedLink?.innerHTML).toContain('opacity-60')
    expect(activeLink?.innerHTML).not.toContain('opacity-60')
  })
})

describe('GroupDetailPage — موضع اسم المساعد في الترويسة (قاعدة 2026-12-03)', () => {
  afterEach(() => {
    groupOverride.current = null
  })

  it('اسم المساعد هو أول سطر في كتلة البيانات تحت اسم المجموعة مباشرة — قبل الفوترة والمواعيد', () => {
    groupOverride.current = { ...group, assistant_name: 'أستاذة منى' }
    renderPage()

    const assistantLine = t('groups.detailAssistant', { name: 'أستاذة منى' })
    const nameEl = screen.getByText(group.name)
    // كتلة البيانات هي العنصر التالي بعد صف الترويسة (الاسم + زر التعديل)
    const meta = nameEl.parentElement!.nextElementSibling!
    expect(meta).not.toBeNull()
    // السطر الأول في الكتلة هو اسم المساعد — يسبق سطر الفوترة/السعر
    expect(meta.textContent!.startsWith(assistantLine)).toBe(true)
    expect(meta.textContent!.indexOf(assistantLine)).toBeLessThan(
      meta.textContent!.indexOf(t('format.billingMonthlyFixed')),
    )
  })

  it('بلا مساعد لا يظهر سطر المساعد وتبدأ الكتلة بالفوترة كما هي', () => {
    renderPage()

    const nameEl = screen.getByText(group.name)
    const meta = nameEl.parentElement!.nextElementSibling!
    expect(meta.textContent).not.toContain('مساعد:')
    expect(meta.textContent!.startsWith(t('format.billingMonthlyFixed'))).toBe(true)
  })
})
