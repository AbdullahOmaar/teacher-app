import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AssistantPage } from './AssistantPage'

// ============================================================================
// مسار «أضف طالب» التفاعلي (طلب المالك 2026-12-11 — من لقطة حقيقية:
// كتب «أضف طالب» فرد المساعد نفس الرسالة الطويلة، وبعدها كتب «محمد»
// فرد **نفس الرسالة بالحرف** تاني لأن الدالة بلا ذاكرة محادثة).
//
// العقد المختبر هنا: الخطوات التلاتة تُدار في الواجهة (اسم محفوظ ←
// مجموعات كأزرار ← إنشاء فعلي بكارت تأكيد)، والاسم اللي كتبه المدرّس
// بيتحفظ ويُستخدم ولا يتنسى، والقواعد الملزمة:
//   • الاسم والمجموعة في جملة واحدة = تنفيذ مباشر على مسار الدالة (بلا سؤال تاني)
//   • الاسم المكرر في نفس المجموعة = سؤال تأكيد قبل الإنشاء (لا تكرار صامت)
//   • ممنوع نفس الرد مرتين: رسالة مش اسم بتروح للدالة زي ما هي
//   • مشرف بلا مجموعات: تصريح صريح + «بدون مجموعة» و«أضف مجموعة الأول»
// ============================================================================

const api = vi.hoisted(() => ({
  fetchAssistantStatus: vi.fn(),
  fetchAssistantPermissions: vi.fn(),
  fetchAssistantGroups: vi.fn(),
  sendAssistantMessage: vi.fn(),
  confirmAssistantProposal: vi.fn(),
  stopAssistantRun: vi.fn(),
}))

const studentsApi = vi.hoisted(() => ({
  createStudentWithEnrollments: vi.fn(),
  updateStudent: vi.fn(),
}))

const groupsApi = vi.hoisted(() => ({
  fetchGroupRoster: vi.fn(),
}))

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

vi.mock('./apiAssistant', async (importOriginal) => {
  const actual = await importOriginal<typeof import('./apiAssistant')>()
  return {
    ...actual,
    fetchAssistantStatus: api.fetchAssistantStatus,
    fetchAssistantPermissions: api.fetchAssistantPermissions,
    fetchAssistantGroups: api.fetchAssistantGroups,
    fetchGroupName: vi.fn(async () => 'مجموعة السبت'),
    fetchStudentName: vi.fn(async () => 'طالب معروف'),
    fetchSessionLabel: vi.fn(async () => ({ date: '2026-11-30', groupId: 'g-1' })),
    sendAssistantMessage: api.sendAssistantMessage,
    confirmAssistantProposal: api.confirmAssistantProposal,
    stopAssistantRun: api.stopAssistantRun,
  }
})

vi.mock('../students/api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../students/api')>()
  return {
    ...actual,
    createStudentWithEnrollments: studentsApi.createStudentWithEnrollments,
    updateStudent: studentsApi.updateStudent,
  }
})

vi.mock('../groups/api', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../groups/api')>()
  return {
    ...actual,
    fetchGroupRoster: groupsApi.fetchGroupRoster,
  }
})

vi.mock('./aiUsage', () => ({
  fetchAiUsage: vi.fn(async () => null),
}))

vi.mock('../newFeatures/FeatureIntro', () => ({
  FeatureIntro: () => null,
}))

const READY_STATUS = {
  enabled: true,
  has_key: false,
  provider: null,
  key_source: null,
  needs_key: false,
  planner_mode: 'deterministic',
}

const STUDENT_ROW = {
  id: 's-1',
  teacher_id: 't-1',
  public_code: 'ABC12345',
  name: 'محمد',
  grade: null,
  school: null,
  paused: false,
  phone: null,
  guardian_name: null,
  guardian_phone: null,
  level_note: null,
  created_at: '2026-12-11T02:00:00.000Z',
  updated_at: '2026-12-11T02:00:00.000Z',
}

function renderPage() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={['/assistant']}>
        <Routes>
          <Route path="/assistant" element={<AssistantPage />} />
          <Route path="/login" element={<p>صفحة تسجيل الدخول</p>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

async function type(text: string) {
  const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')
  fireEvent.change(input, { target: { value: text } })
  fireEvent.keyDown(input, { key: 'Enter' })
}

beforeEach(() => {
  // محادثة محفوظة من اختبار سابق ما تتسرّبش للاختبار اللي بعده
  window.localStorage.clear()
  window.HTMLElement.prototype.scrollIntoView = () => undefined
  api.fetchAssistantStatus.mockReset()
  api.fetchAssistantStatus.mockResolvedValue(READY_STATUS)
  api.fetchAssistantPermissions.mockReset()
  api.fetchAssistantPermissions.mockResolvedValue({ reads: [], direct: [], confirm: [] })
  api.fetchAssistantGroups.mockReset()
  api.fetchAssistantGroups.mockResolvedValue([
    { id: 'g-1', name: 'مجموعة السبت' },
    { id: 'g-2', name: 'مجموعة الأحد' },
  ])
  api.sendAssistantMessage.mockReset()
  api.confirmAssistantProposal.mockReset()
  api.stopAssistantRun.mockReset()
  studentsApi.createStudentWithEnrollments.mockReset()
  studentsApi.createStudentWithEnrollments.mockResolvedValue(STUDENT_ROW)
  studentsApi.updateStudent.mockReset()
  studentsApi.updateStudent.mockResolvedValue(STUDENT_ROW)
  groupsApi.fetchGroupRoster.mockReset()
  groupsApi.fetchGroupRoster.mockResolvedValue([])
})

afterEach(() => {
  cleanup()
})

describe('مسار «أضف طالب» — الخطوة ١: الاسم', () => {
  it('«أضف طالب» ترد بسطر واحد «اكتب اسم الطالب» — بلا مثال طويل وبلا نداء للدالة', async () => {
    renderPage()
    await type('أضف طالب')

    expect(await screen.findByText('اكتب اسم الطالب')).toBeInTheDocument()
    expect(screen.queryByText(/مثال/)).not.toBeInTheDocument()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })
})

describe('مسار «أضف طالب» — الخطوة ٢: الاسم يتحفظ والمجموعات أزرار', () => {
  it('الاسم اللي كتبه المدرّس بيتحفظ ويظهر في السؤال، والمجموعات تُعرض كأزرار + «بدون مجموعة»', async () => {
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')

    await type('محمد')

    expect(await screen.findByText('محمد: يحط في أنهي مجموعة؟')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'مجموعة السبت' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'مجموعة الأحد' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'بدون مجموعة' })).toBeInTheDocument()
    // لسه مفيش كتابة في القاعدة
    expect(studentsApi.createStudentWithEnrollments).not.toHaveBeenCalled()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })

  it('مدرّس بلا مجموعات: تصريح صريح + «بدون مجموعة» و«أضف مجموعة الأول»', async () => {
    api.fetchAssistantGroups.mockResolvedValue([])
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')

    await type('محمد')

    expect(await screen.findByText(/مفيش عندك مجموعات/)).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'بدون مجموعة' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'أضف مجموعة الأول' })).toBeInTheDocument()
  })
})

describe('مسار «أضف طالب» — الخطوة ٣: الإنشاء وكارت التأكيد', () => {
  it('ضغط المجموعة ينشئ الطالب فعلاً (اسم + مجموعة) ويعرض كارت الاسم والمجموعة والتاريخ', async () => {
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')
    await type('محمد')
    await screen.findByText('محمد: يحط في أنهي مجموعة؟')

    fireEvent.click(screen.getByRole('button', { name: 'مجموعة السبت' }))

    await waitFor(() => expect(studentsApi.createStudentWithEnrollments).toHaveBeenCalledTimes(1))
    const [teacherId, input, enrollments] = studentsApi.createStudentWithEnrollments.mock.calls[0]
    expect(teacherId).toBe('t-1')
    expect(input.name).toBe('محمد')
    expect(enrollments).toEqual([
      { group_id: 'g-1', price_override: null, prepaid_sessions: null },
    ])

    expect(await screen.findByText(/اتضاف الطالب/)).toBeInTheDocument()
    expect(screen.getByText(/الاسم: محمد/)).toBeInTheDocument()
    expect(screen.getByText(/المجموعة: مجموعة السبت/)).toBeInTheDocument()
    expect(screen.getByText(/تاريخ الإضافة/)).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'تعديل' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'إضافة طالب تاني' })).toBeInTheDocument()
  })

  it('«بدون مجموعة» ينشئ الطالب بلا تسجيل في أي مجموعة', async () => {
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')
    await type('محمد')
    await screen.findByText('محمد: يحط في أنهي مجموعة؟')

    fireEvent.click(screen.getByRole('button', { name: 'بدون مجموعة' }))

    await waitFor(() => expect(studentsApi.createStudentWithEnrollments).toHaveBeenCalledTimes(1))
    expect(studentsApi.createStudentWithEnrollments.mock.calls[0][2]).toEqual([])
    expect(groupsApi.fetchGroupRoster).not.toHaveBeenCalled()
  })

  it('«إضافة طالب تاني» يرجّع لخطوة الاسم من غير ما يعيد أي رسالة قديمة', async () => {
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')
    await type('محمد')
    await screen.findByText('محمد: يحط في أنهي مجموعة؟')
    fireEvent.click(screen.getByRole('button', { name: 'مجموعة السبت' }))
    await screen.findByText(/اتضاف الطالب/)

    fireEvent.click(screen.getByRole('button', { name: 'إضافة طالب تاني' }))

    const prompts = await screen.findAllByText('اكتب اسم الطالب')
    expect(prompts).toHaveLength(2)
  })
})

describe('مسار «أضف طالب» — الاسم والمجموعة في جملة واحدة', () => {
  it('«أضف طالب محمد في مجموعة السبت» يروح للدالة مباشرة بلا سؤال إضافي', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      runId: 'r-1',
      tool: 'assistant_answer',
      result: { text: 'تمام' },
      options: [],
      answerText: null,
    })
    renderPage()
    await type('أضف طالب محمد في مجموعة السبت')

    await waitFor(() => expect(api.sendAssistantMessage).toHaveBeenCalledTimes(1))
    expect(studentsApi.createStudentWithEnrollments).not.toHaveBeenCalled()
    expect(screen.queryByText('اكتب اسم الطالب')).not.toBeInTheDocument()
  })
})

describe('مسار «أضف طالب» — الاسم المكرر في نفس المجموعة', () => {
  it('يسأل تأكيد قبل الإنشاء ولا ينشئ إلا بعد «أيوه، أضفه»', async () => {
    groupsApi.fetchGroupRoster.mockResolvedValue([
      {
        id: 'e-1',
        teacher_id: 't-1',
        student_id: 's-9',
        group_id: 'g-1',
        price_override: null,
        prepaid_sessions: null,
        created_at: '2026-12-01T00:00:00.000Z',
        student_name: 'محمد',
        student_code: 'ZZZ11111',
        student_paused: false,
      },
    ])
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')
    await type('محمد')
    await screen.findByText('محمد: يحط في أنهي مجموعة؟')

    fireEvent.click(screen.getByRole('button', { name: 'مجموعة السبت' }))

    expect(
      await screen.findByText('فيه طالب بنفس الاسم في المجموعة دي، تأكد؟'),
    ).toBeInTheDocument()
    expect(studentsApi.createStudentWithEnrollments).not.toHaveBeenCalled()

    fireEvent.click(screen.getByRole('button', { name: 'أيوه، أضفه' }))

    await waitFor(() => expect(studentsApi.createStudentWithEnrollments).toHaveBeenCalledTimes(1))
  })
})

describe('مسار «أضف طالب» — ممنوع نفس الرد مرتين', () => {
  it('رسالة مش اسم في خطوة الاسم تروح للدالة زي ما هي (مش تتعامل كاسم ولا تتكرر نفس الجملة)', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      runId: 'r-2',
      tool: 'assistant_answer',
      result: { text: 'تقرير مجموعة السبت' },
      options: [],
      answerText: null,
    })
    renderPage()
    await type('أضف طالب')
    await screen.findByText('اكتب اسم الطالب')

    await type('تقرير مجموعة السبت')

    await waitFor(() => expect(api.sendAssistantMessage).toHaveBeenCalledTimes(1))
    expect(api.sendAssistantMessage.mock.calls[0][1]).toBe('تقرير مجموعة السبت')
    expect(studentsApi.createStudentWithEnrollments).not.toHaveBeenCalled()
    expect(screen.getAllByText('اكتب اسم الطالب')).toHaveLength(1)
  })
})
