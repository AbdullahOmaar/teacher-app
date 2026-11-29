import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AssistantPage } from './AssistantPage'
import { AssistantError } from './apiAssistant'

// ============================================================================
// سطح أخطاء حالة المساعد (إصلاح 2026-11-28): لا شريط عام أبداً — كل فشل
// له رسالته المحددة وطريقه لقدّام (جلسة منتهية ← إعادة دخول؛ شبكة/خدمة
// ← زر إعادة محاولة فعلي يعيد جلب الحالة؛ 503 ← بطاقة «مطفأ» كما هي).
// ============================================================================

const api = vi.hoisted(() => ({
  fetchAssistantStatus: vi.fn(),
  fetchAssistantPermissions: vi.fn(),
  sendAssistantMessage: vi.fn(),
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
    fetchAssistantGroups: vi.fn(async () => []),
    sendAssistantMessage: api.sendAssistantMessage,
  }
})

vi.mock('./aiUsage', () => ({
  fetchAiUsage: vi.fn(async () => null),
}))

vi.mock('../newFeatures/FeatureIntro', () => ({
  FeatureIntro: () => null,
}))

const GENERIC_TEXT = 'حصلت مشكلة — حاول تاني.'
const SERVICE_TEXT = 'خدمة المساعد فيها مشكلة دلوقتي من جهتنا — حاول تاني بعد شوية.'
const SESSION_TEXT = 'انتهت جلستك — سجّل دخولك من جديد عشان المساعد يشتغل.'
const NETWORK_TEXT = 'تعذّر الوصول للخادم — تحقّق من الاتصال وحاول تاني.'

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

beforeEach(() => {
  window.HTMLElement.prototype.scrollIntoView = () => undefined
  api.fetchAssistantStatus.mockReset()
  api.fetchAssistantPermissions.mockReset()
  api.fetchAssistantPermissions.mockResolvedValue({ reads: [], direct: [], confirm: [] })
})

afterEach(() => {
  cleanup()
})

describe('AssistantPage — status error surface', () => {
  it('service failure (500): specific service message + a working retry that refetches the status', async () => {
    api.fetchAssistantStatus
      .mockRejectedValueOnce(new AssistantError(500, null))
      .mockResolvedValue({
        enabled: true,
        has_key: false,
        provider: null,
        key_source: null,
        needs_key: false,
        planner_mode: 'deterministic',
      })
    renderPage()

    expect(await screen.findByText(SERVICE_TEXT)).toBeInTheDocument()
    expect(screen.queryByText(GENERIC_TEXT)).not.toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'إعادة المحاولة' }))
    await waitFor(() => expect(api.fetchAssistantStatus).toHaveBeenCalledTimes(2))
    await waitFor(() => expect(screen.queryByText(SERVICE_TEXT)).not.toBeInTheDocument())
    // الحالة نجحت في المحاولة الثانية: المحادثة جاهزة (حقل الإدخال ظاهر)
    expect(await screen.findByPlaceholderText('اكتب طلبك هنا…')).toBeInTheDocument()
  })

  it('session failure (401): specific session message + a button that goes to sign-in', async () => {
    api.fetchAssistantStatus.mockRejectedValue(new AssistantError(401, null))
    renderPage()

    expect(await screen.findByText(SESSION_TEXT)).toBeInTheDocument()
    expect(screen.queryByText(GENERIC_TEXT)).not.toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'تسجيل الدخول من جديد' }))
    expect(await screen.findByText('صفحة تسجيل الدخول')).toBeInTheDocument()
  })

  it('network failure (status 0): specific network message + retry button', async () => {
    api.fetchAssistantStatus.mockRejectedValue(new AssistantError(0, null))
    renderPage()

    expect(await screen.findByText(NETWORK_TEXT)).toBeInTheDocument()
    expect(screen.queryByText(GENERIC_TEXT)).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'إعادة المحاولة' })).toBeInTheDocument()
  })

  it('disabled (503): the designed disabled card stays — no retry strip', async () => {
    api.fetchAssistantStatus.mockRejectedValue(new AssistantError(503, null))
    renderPage()

    expect(await screen.findByText('المساعد مطفأ حالياً')).toBeInTheDocument()
    expect(screen.queryByText(GENERIC_TEXT)).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'إعادة المحاولة' })).not.toBeInTheDocument()
  })
})

// ============================================================================
// تجربة المحادثة (3A-949): صندوق الإدخال لاصق أسفل الشاشة، الاقتراحات
// بطاقات كبيرة في الفراغ وحبوب مدمجة أثناء المحادثة، والعرض مثبّت على
// أحدث رسالة (أول تثبيت فوري ثم تمرير ناعم).
// ============================================================================

const READY_STATUS = {
  enabled: true,
  has_key: false,
  provider: null,
  key_source: null,
  needs_key: false,
  planner_mode: 'deterministic',
}

describe('AssistantPage — chat UX (3A-949)', () => {
  const scrollSpy = vi.fn()

  beforeEach(() => {
    scrollSpy.mockClear()
    window.HTMLElement.prototype.scrollIntoView = scrollSpy
    api.fetchAssistantStatus.mockResolvedValue(READY_STATUS)
    api.sendAssistantMessage.mockReset()
  })

  it('empty chat: suggestion cards above a sticky pinned composer, no scroll pin yet', async () => {
    renderPage()

    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')
    const composer = screen.getByTestId('assistant-composer')
    expect(composer.className).toContain('sticky')
    expect(composer.className).toContain(
      'bottom-[calc(88px+env(safe-area-inset-bottom,0px))]',
    )
    expect(composer.contains(input)).toBe(true)

    // بطاقات الاقتراحات السبع بعناوينها + سطر السؤال الجاهز في بطاقة القراءة
    expect(screen.getByText('جرّب تسأل المساعد')).toBeInTheDocument()
    for (const label of [
      'المتأخرات',
      'الغياب المتكرر',
      'تحصيل الشهر',
      'واجب مجموعة',
      'حصص مجموعة',
      'توليد حصص',
      'إضافة طالب',
    ]) {
      expect(screen.getByRole('button', { name: new RegExp(label) })).toBeInTheDocument()
    }
    expect(screen.getByText('مين عليه متأخرات؟')).toBeInTheDocument()

    // لا رسائل بعد — لا تثبيت تمرير
    expect(scrollSpy).not.toHaveBeenCalled()
  })

  it('sending pins the view (first pin instant, then smooth) and suggestions become pills', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      runId: 'r-1',
      tool: 'assistant_answer',
      result: { text: 'رد المساعد' },
    })
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /المتأخرات/ }))
    expect(await screen.findByText('رد المساعد')).toBeInTheDocument()
    expect(screen.getByText('مين عليه متأخرات؟')).toBeInTheDocument()

    expect(scrollSpy).toHaveBeenCalled()
    const behaviors = scrollSpy.mock.calls.map(
      (c) => (c[0] as ScrollIntoViewOptions | undefined)?.behavior,
    )
    // التثبيت الأول فوري دائماً وأي تثبيت بعده ناعم — الادعاء على نمط التسلسل
    // لا على عدد النداءات: تحديث رسالة المستخدم والرد قد يتجمّعا في تشغيل أثر
    // واحد (batching) فيصير النداء الوحيد «auto»، فلا يُشترط نداء أخير «smooth».
    expect(behaviors[0]).toBe('auto')
    expect(behaviors.slice(1).every((b) => b === 'smooth')).toBe(true)

    // الاقتراحات بقت حبوباً مدمجة فوق صندوق الكتابة بنفس الشريط اللاصق
    expect(screen.queryByText('جرّب تسأل المساعد')).not.toBeInTheDocument()
    expect(screen.getByText('إجراءات سريعة')).toBeInTheDocument()
    expect(screen.getByTestId('assistant-composer').className).toContain('sticky')
  })

  it('typing + Enter sends through the same pinned composer and pins the view', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      runId: 'r-2',
      tool: 'assistant_answer',
      result: { text: 'تمام' },
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'سؤال حر' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(await screen.findByText('تمام')).toBeInTheDocument()
    expect(api.sendAssistantMessage).toHaveBeenCalledWith('t-1', 'سؤال حر', [])
    expect(scrollSpy).toHaveBeenCalled()
  })

  it('a picker suggestion card opens the group picker panel (same flow as before)', async () => {
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /واجب مجموعة/ }))

    expect(await screen.findByText('اختار المجموعة:')).toBeInTheDocument()
    expect(await screen.findByText('لسه مفيش مجموعات مسجلة.')).toBeInTheDocument()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })

  it('the add-student suggestion card prefills the composer instead of sending', async () => {
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /إضافة طالب/ }))

    expect((input as HTMLInputElement).value).toBe('أضف طالب ')
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })
})
