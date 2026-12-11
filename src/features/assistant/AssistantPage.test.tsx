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
  fetchAssistantGroups: vi.fn(),
  sendAssistantMessage: vi.fn(),
  confirmAssistantProposal: vi.fn(),
  stopAssistantRun: vi.fn(),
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
  // محادثة محفوظة من اختبار سابق ما تتسرّبش للاختبار اللي بعده
  window.localStorage.clear()
  window.HTMLElement.prototype.scrollIntoView = () => undefined
  api.fetchAssistantStatus.mockReset()
  api.fetchAssistantPermissions.mockReset()
  api.fetchAssistantPermissions.mockResolvedValue({ reads: [], direct: [], confirm: [] })
  api.fetchAssistantGroups.mockReset()
  api.fetchAssistantGroups.mockResolvedValue([])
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
// تجربة المحادثة (3A-949، بصيغة التصميم المدمج 2026-11-30): صندوق
// الإدخال لاصق أسفل الشاشة وخانة كتابة واحدة بس، الاقتراحات أسطر
// نصية بسيطة في منطقة المحادثة (فراغاً ومحادثةً)، والعرض مثبّت على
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

  it('empty chat: small content-width suggestion pills in the thread, a bare sticky composer, no scroll pin yet', async () => {
    renderPage()

    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')
    const composer = screen.getByTestId('assistant-composer')
    expect(composer.className).toContain('sticky')
    expect(composer.className).toContain(
      'bottom-[calc(88px+env(safe-area-inset-bottom,0px))]',
    )
    expect(composer.contains(input)).toBe(true)

    // الاقتراحات السبع حبوب صغيرة مدوّرة بعرض محتواها بس (أيقونة +
    // نص قصير) في منطقة المحادثة — لا بطاقات بعرض الشاشة، وبرّه
    // الملحّن (الملحّن خانة كتابة بس)
    for (const label of [
      'المتأخرات',
      'الغياب المتكرر',
      'تحصيل الشهر',
      'واجب مجموعة',
      'حصص مجموعة',
      'توليد حصص',
      'إضافة طالب',
    ]) {
      const pill = screen.getByRole('button', { name: label })
      expect(pill).toBeInTheDocument()
      expect(pill.className).toContain('rounded-full')
      expect(pill.className).toContain('inline-flex')
      expect(pill.className).not.toContain('w-full')
      expect(pill.querySelector('svg')).not.toBeNull()
      expect(composer.contains(pill)).toBe(false)
    }

    // لا رسائل بعد — لا تثبيت تمرير
    expect(scrollSpy).not.toHaveBeenCalled()
  })

  it('the chat surface carries the patterned chat background on the page root (owner closure item 2026-12-02)', async () => {
    renderPage()

    const composer = await screen.findByTestId('assistant-composer')
    // خلفية الشات على جذر الصفحة نفسه (كلاس chat-bg في index.css —
    // نقش نقاط من توكن الحدود) وبتغلّف منطقة المحادثة والملحّن معاً،
    // من غير أي لمس لموضع الملحّن المثبّت (MR-D74)
    const surface = composer.closest('.chat-bg')
    expect(surface).not.toBeNull()
    expect(surface?.className).toContain('max-w-[720px]')
    expect(composer.className).toContain('sticky')
  })

  it('sending pins the view (first pin instant, then smooth) and the home suggestions disappear', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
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

    // التحية والاقتراحات بتختفي نهائياً مع أول رسالة (بيت الفراغ بس)
    // — والملحّن بيبقى خانة الكتابة بس في كل الحالات
    expect(screen.queryByRole('button', { name: 'المتأخرات' })).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'تحصيل الشهر' })).not.toBeInTheDocument()
    expect(screen.getByTestId('assistant-composer').className).toContain('sticky')
  })

  it('while the reply is pending the waiting bubble is the Doffy loader, and the reply replaces it', async () => {
    let resolveSend!: (value: {
      kind: string
      runId: string
      tool: string
      result: { text: string }
    }) => void
    api.sendAssistantMessage.mockImplementation(
      () =>
        new Promise((resolve) => {
          resolveSend = resolve
        }),
    )
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /المتأخرات/ }))

    // أثناء الانتظار: لودنج دُفّي نفسه (MascotLoader — عنصر img باسم
    // الماسكوت) + نص «بجمع البيانات…» في فقاعة الحالة — لا مؤشر عام
    expect(
      await screen.findByRole('img', { name: 'دُفّي — ماسكوت تطبيق المدرس' }),
    ).toBeInTheDocument()
    expect(screen.getByRole('status', { name: 'بجمع البيانات…' })).toBeInTheDocument()
    expect(screen.getByText('بجمع البيانات…')).toBeInTheDocument()

    resolveSend({
      kind: 'answered',
      runId: 'r-doffy',
      tool: 'assistant_answer',
      result: { text: 'رد المساعد' },
    })

    // الرد وصل: الفقاعة النصية تحل محل لودنج الانتظار نهائياً
    expect(await screen.findByText('رد المساعد')).toBeInTheDocument()
    await waitFor(() =>
      expect(
        screen.queryByRole('img', { name: 'دُفّي — ماسكوت تطبيق المدرس' }),
      ).not.toBeInTheDocument(),
    )
  })

  it('typing + Enter sends through the same pinned composer and pins the view', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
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

  it('the send control is an icon-only circular button labelled إرسال, disabled until text is typed (floating composer polish)', async () => {
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    const send = screen.getByRole('button', { name: /^إرسال$/ })
    // زر أيقونة فقط: لا نص ظاهر أبداً، جواه رسم الإرسال، ودائري ثابت المقاس
    expect(send.textContent).toBe('')
    expect(send.querySelector('svg')).not.toBeNull()
    expect(send.className).toContain('rounded-full')
    // مقاس الزر بعد تنقيح المالك 2026-12-04 (أصغر: 40px بدل 48px)
    expect(send.className).toContain('w-10')
    expect(send.className).toContain('h-10')
    // الشريط كبسولة عائمة: ظلّ مرفوع بلا حدّ (تنقيح المالك 2026-12-04)
    // + تركيز الحقل بيحلّق الشريط
    const bar = screen.getByTestId('assistant-composer').firstElementChild
    expect(bar?.className).toContain('rounded-full')
    expect(bar?.className).toContain('shadow-raised')
    expect(bar?.className).not.toContain('border-border')
    // تنقيح المالك 2026-12-04: «بلا حدّ خالص» — التركيز يلوّن الشريط
    // بخلفية ناعمة بدل الحلقة
    expect(bar?.className).toContain('focus-within:bg-soft/70')

    // حالة التعطيل ظاهرة والخانة فاضية — وبتزول مع أول كتابة
    expect(send).toBeDisabled()
    expect(send.className).toContain('disabled:opacity-40')
    fireEvent.change(input, { target: { value: 'سؤال' } })
    expect(send).toBeEnabled()
  })

  it('while a reply is streaming there is no live send control — the circular stop control takes its place', async () => {
    api.sendAssistantMessage.mockImplementation(() => new Promise(() => {}))
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'سؤال حر' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    // أثناء البث: زر الإرسال غائب أصلاً (لا مسار إرسال حي)، وزر الإيقاف
    // الدائري بنفس مقاس ولغة الملّحن الجديد مكانه ومتاح للضغط
    const stop = await screen.findByRole('button', { name: /^إيقاف$/ })
    expect(stop.className).toContain('rounded-full')
    expect(stop.className).toContain('w-10')
    expect(stop).toBeEnabled()
    expect(screen.queryByRole('button', { name: /^إرسال$/ })).not.toBeInTheDocument()
  })

  it('a picker suggestion line opens the guided group step (same send flow as before)', async () => {
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: 'واجب مجموعة' }))

    expect(await screen.findByText('اختار المجموعة:')).toBeInTheDocument()
    expect(await screen.findByText('لسه مفيش مجموعات مسجلة.')).toBeInTheDocument()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })

  it('the add-student suggestion card starts the guided flow (asks for the name) instead of prefilling a template', async () => {
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /إضافة طالب/ }))

    expect(await screen.findByText('اكتب اسم الطالب')).toBeInTheDocument()
    expect((input as HTMLInputElement).value).toBe('')
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })
})

// ============================================================================
// إعادة التصميم (2026-11-30 — تجربة شات نظيفة بعمود واحد): المصفوفة
// المعلنة مطوية وراء كشف بنفس محتواها حرفياً، ردود المساعد فقاعات
// بسيطة بلا هيكل بطاقة، احتياطي القراءة العامة مصمم (لا JSON خام)،
// والاقتراح المحسوم ينكمش لسطر حالة واحد.
// ============================================================================

describe('AssistantPage — clean chat redesign (2026-11-30)', () => {
  beforeEach(() => {
    api.fetchAssistantStatus.mockResolvedValue(READY_STATUS)
    api.sendAssistantMessage.mockReset()
    api.confirmAssistantProposal.mockReset()
  })

  it('permissions matrix stays folded behind a disclosure until opened, then shows all three groups verbatim', async () => {
    api.fetchAssistantPermissions.mockResolvedValue({
      reads: [{ tool: 'unpaid_students', description: 'قراءة المتأخرات' }],
      direct: [],
      confirm: [{ tool: 'add_student', description: 'إضافة طالب جديد' }],
    })
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    const toggle = screen.getByRole('button', { name: /صلاحيات المساعد/ })
    expect(toggle).toHaveAttribute('aria-expanded', 'false')
    // المحتوى كله مخفي قبل الفتح — بما فيه فقرة التعريف المنتقلة للكشف
    expect(screen.queryByText('قراءة المتأخرات')).not.toBeInTheDocument()
    expect(screen.queryByText(/اسأل عن بيانات سنترك/)).not.toBeInTheDocument()

    fireEvent.click(toggle)

    expect(toggle).toHaveAttribute('aria-expanded', 'true')
    expect(await screen.findByText('قراءة المتأخرات')).toBeInTheDocument()
    expect(screen.getByText('يقرأ')).toBeInTheDocument()
    expect(screen.getByText('ينفّذ لوحده')).toBeInTheDocument()
    expect(screen.getByText('يحتاج تأكيدك')).toBeInTheDocument()
    expect(screen.getByText('إضافة طالب جديد')).toBeInTheDocument()
    expect(screen.getByText(/اسأل عن بيانات سنترك/)).toBeInTheDocument()
  })

  it('a collection read renders inside a simple bubble (title + total + method lines), not a Card', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
      runId: 'r-10',
      tool: 'collection_summary',
      result: { total: 10225.09, count: 42, by_method: { cash: 5000, instapay: 5225.09 } },
    })
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /تحصيل الشهر/ }))

    const title = await screen.findByText('التحصيل في الفترة')
    expect(screen.getByText(/الإجمالي:.*من 42 دفعة/)).toBeInTheDocument()
    expect(screen.getByText(/كاش:/)).toBeInTheDocument()
    expect(screen.getByText(/إنستاباي:/)).toBeInTheDocument()

    // الفقاعة سطح بظل ناعم بلا حدّ (طلب المالك: الفقاعات بلا بوردر)
    const bubble = title.closest('.rounded-2xl')
    expect(bubble).not.toBeNull()
    expect(bubble?.className).toContain('shadow-card')
    expect(bubble?.className).not.toContain('border-border')
    expect(bubble?.className).not.toContain('p-4')
  })

  it('a read reply carrying answer_text renders the shortened text instead of the structured breakdown (item 6e)', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: 'التحصيل في الفترة\nالإجمالي: 10,225 ج من 42 دفعة\n• كاش: 5,000 ج\n…و2 كمان',
      runId: 'r-14',
      tool: 'collection_summary',
      result: { total: 10225, count: 42, by_method: { cash: 5000, instapay: 5225 } },
    })
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /تحصيل الشهر/ }))

    expect(await screen.findByText(/و2 كمان/)).toBeInTheDocument()
    expect(screen.getByText(/الإجمالي: 10,225 ج من 42 دفعة/)).toBeInTheDocument()
    // النص المختصر بديل كامل: التفكيك الهيكلي (أسطر الوسائل) لا يظهر
    expect(screen.queryByText(/إنستاباي:/)).not.toBeInTheDocument()
  })

  it('every message carries its sender avatar (teacher photo/initials + assistant icon)', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
      runId: 'r-13',
      tool: 'assistant_answer',
      result: { text: 'أهلاً بيك' },
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'سلام' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(await screen.findByText('أهلاً بيك')).toBeInTheDocument()
    expect(screen.getByTestId('msg-avatar-user')).toBeInTheDocument()
    expect(screen.getByTestId('msg-avatar-assistant')).toBeInTheDocument()
  })

  it('an unknown read tool renders designed label:value lines — never raw JSON', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
      runId: 'r-11',
      tool: 'future_unknown_tool',
      result: { answer: 'قيمة مصممة', count: 3 },
    })
    const { container } = renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /المتأخرات/ }))

    expect(await screen.findByText('نتيجة القراءة')).toBeInTheDocument()
    expect(screen.getByText('answer:')).toBeInTheDocument()
    expect(screen.getByText('قيمة مصممة')).toBeInTheDocument()
    expect(screen.getByText('count:')).toBeInTheDocument()
    expect(container.querySelector('pre')).toBeNull()
    expect(screen.queryByText(/"answer"/)).not.toBeInTheDocument()
  })

  it('a confirmed proposal executes and its bubble collapses to a single status line', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'proposed',
      runId: 'r-12',
      tool: 'add_student',
      payload: { name: 'طالب جديد', group_id: 'g-1' },
      payloadHash: 'hash-1',
      expiresAt: '',
    })
    api.confirmAssistantProposal.mockResolvedValue({ tool: 'add_student', result: {} })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'أضف طالب كريم سامي في مجموعة السبت' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    // الاقتراح معلّق: فقاعة مميزة كاملة بأزرار التأكيد
    expect(await screen.findByText('إضافة طالب جديد للسنتر')).toBeInTheDocument()
    expect(screen.getByText('مجموعة السبت')).toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: /تأكيد التنفيذ/ }))

    expect(api.confirmAssistantProposal).toHaveBeenCalledWith('t-1', 'r-12', 'hash-1')
    // بعد الحسم: لا عنوان اقتراح ولا أزرار — سطر حالة واحد بس
    await waitFor(() =>
      expect(
        screen.queryByText('إجراء مقترح — مش هيتنفذ إلا بتأكيدك'),
      ).not.toBeInTheDocument(),
    )
    expect(screen.queryByRole('button', { name: /تأكيد التنفيذ/ })).not.toBeInTheDocument()
    // سطر الحالة واحد بس — فقاعة منفصلة بنفس النص كانت تكرّره
    expect(screen.getAllByText('اتنفذ بنجاح.').length).toBe(1)
  })

  it('a cancelled proposal shows the cancellation line exactly once', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'proposed',
      runId: 'r-13',
      tool: 'add_student',
      payload: { name: 'طالب جديد', group_id: 'g-1' },
      payloadHash: 'hash-2',
      expiresAt: '',
    })
    api.stopAssistantRun.mockReset()
    api.stopAssistantRun.mockResolvedValue(undefined)
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'أضف طالب كريم سامي في مجموعة السبت' } })
    fireEvent.keyDown(input, { key: 'Enter' })
    expect(await screen.findByText('إضافة طالب جديد للسنتر')).toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'إلغاء' }))
    expect(api.stopAssistantRun).toHaveBeenCalledWith('t-1', 'r-13', 'cancel')
    // عيب حي 2026-12-04: «اتلغى الاقتراح» كانت تظهر مرتين (سطر حالة
    // البطاقة + فقاعة نص منفصلة بنفس الرسالة) — مرة واحدة بس دلوقتي
    await waitFor(() =>
      expect(screen.queryByText('إجراء مقترح — مش هيتنفذ إلا بتأكيدك')).not.toBeInTheDocument(),
    )
    expect(screen.getAllByText('اتلغى الاقتراح — مفيش حاجة اتنفذت.').length).toBe(1)
  })
})

// ============================================================================
// الخطوات الموجّهة (التصميم المدمج 2026-11-30 — (ج) جوّه هيكل (أ)):
// الإجراء المحتاج مجموعة بيفتح خطوة واحدة في المحادثة — مؤشر تقدّم
// موحّد أعلى الخطوة (مقاطع + «الخطوة 2 من 2»)، سؤال واحد، والاختيارات
// أسطر نصية بسيطة عمودية. اختيار مجموعة بيحرّك الخطوة للإرسال المنمّط
// نفسه، و«إلغاء» بيرجع للاقتراحات بلا إرسال.
// ============================================================================

describe('AssistantPage — guided steps flow (2026-11-30)', () => {
  beforeEach(() => {
    api.fetchAssistantStatus.mockResolvedValue(READY_STATUS)
    api.sendAssistantMessage.mockReset()
    api.fetchAssistantGroups.mockResolvedValue([{ id: 'g-1', name: 'مجموعة السبت' }])
  })

  it('opening a group action shows one question per step with the unified progress indicator on top', async () => {
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: 'واجب مجموعة' }))

    // مؤشر التقدّم: نص الخطوة + مقطعان (منجز + حالي)
    expect(await screen.findByText('الخطوة 2 من 2')).toBeInTheDocument()
    const progress = screen.getByTestId('assistant-flow-progress')
    const segments = progress.querySelectorAll('[data-step-segment]')
    expect(segments).toHaveLength(2)
    expect(segments[0].getAttribute('data-step-segment')).toBe('done')
    expect(segments[1].getAttribute('data-step-segment')).toBe('current')

    // سؤال واحد بس، والاختيارات حبوب صغيرة بعرض محتواها زي الاقتراحات
    expect(screen.getByText('اختار المجموعة:')).toBeInTheDocument()
    const groupPill = await screen.findByRole('button', { name: 'مجموعة السبت' })
    expect(groupPill.className).toContain('rounded-full')
    expect(groupPill.className).not.toContain('w-full')

    // سؤال واحد في كل خطوة: باقي الاقتراحات مخفية لحد ما الخطوة تتحسم
    expect(screen.queryByRole('button', { name: 'المتأخرات' })).not.toBeInTheDocument()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })

  it('choosing a group advances the step into the same patterned send and closes the flow', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
      runId: 'r-20',
      tool: 'assistant_answer',
      result: { text: 'رد الواجب' },
    })
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: 'واجب مجموعة' }))
    fireEvent.click(await screen.findByRole('button', { name: 'مجموعة السبت' }))

    expect(api.sendAssistantMessage).toHaveBeenCalledWith('t-1', 'واجب مجموعة السبت', [])
    expect(await screen.findByText('رد الواجب')).toBeInTheDocument()
    // الخطوة اتقفلت — والمحادثة بدأت فالاقتراحات ما بترجعش (بيت الفراغ بس)
    expect(screen.queryByText('الخطوة 2 من 2')).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'المتأخرات' })).not.toBeInTheDocument()
  })

  it('the cancel line leaves the step without sending and brings the suggestions back', async () => {
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: 'حصص مجموعة' }))
    expect(await screen.findByText('الخطوة 2 من 2')).toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'إلغاء' }))

    expect(screen.queryByText('الخطوة 2 من 2')).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'المتأخرات' })).toBeInTheDocument()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })

  it('the generate step ends by prefilling the composer (write path stays a proposal flow)', async () => {
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: 'توليد حصص' }))
    fireEvent.click(await screen.findByRole('button', { name: 'مجموعة السبت' }))

    expect((input as HTMLInputElement).value).toBe('ولّد حصص مجموعة السبت الشهر ده')
    expect(screen.queryByText('الخطوة 2 من 2')).not.toBeInTheDocument()
    expect(api.sendAssistantMessage).not.toHaveBeenCalled()
  })
})

// ============================================================================
// الردود التفاعلية (تصحيح المالك 2026-12-03): خيارات الرد أزرار تحت
// أحدث رد نصي — ضغط زر نشط يرسل رسالته في نفس مسار المحادثة، والقدرة
// غير الجاهزة زر معطّل بشارة «قريبًا» (حالة مصممة — لا جملة عجز).
// ============================================================================

describe('AssistantPage — interactive reply options (owner 2026-12-03)', () => {
  beforeEach(() => {
    api.fetchAssistantStatus.mockResolvedValue(READY_STATUS)
    api.sendAssistantMessage.mockReset()
  })

  const GRID_REPLY = {
    kind: 'answered',
    runId: 'r-grid',
    tool: 'assistant_answer',
    result: { text: 'اختار إجراء من الأزرار دي أو اكتب طلبك زي أمثلتها' },
    options: [
      {
        id: 'unpaid_students',
        label: 'المتأخرات',
        message: 'مين عليه متأخرات؟',
        disabled: false,
        soon: false,
      },
      {
        id: 'soon_reminders',
        label: 'إرسال التذكيرات',
        message: null,
        disabled: true,
        soon: true,
      },
    ],
  }

  async function sendGrid() {
    api.sendAssistantMessage.mockResolvedValueOnce(GRID_REPLY)
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')
    fireEvent.change(input, { target: { value: 'مساعدة' } })
    fireEvent.keyDown(input, { key: 'Enter' })
    return screen.findByTestId('reply-options')
  }

  it('an answered reply renders its options as pill buttons under the bubble', async () => {
    const options = await sendGrid()

    const active = screen.getByRole('button', { name: /المتأخرات/ })
    expect(active.className).toContain('rounded-full')
    expect((active as HTMLButtonElement).disabled).toBe(false)
    expect(options.contains(active)).toBe(true)

    // القدرة غير الجاهزة: زر معطّل بشارة «قريبًا» — لا نص عجز في أي مكان
    const soon = screen.getByRole('button', { name: /إرسال التذكيرات/ })
    expect((soon as HTMLButtonElement).disabled).toBe(true)
    expect(soon.textContent).toContain('قريبًا')
    expect(document.body.textContent).not.toMatch(/مقدرش|مبيعرفش|مش فاهم/)
  })

  it('tapping an active option sends its message through the same send flow', async () => {
    await sendGrid()
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      runId: 'r-2',
      tool: 'unpaid_students',
      result: { students: [], count: 0, total_balance: 0 },
      options: [],
    })

    fireEvent.click(screen.getByRole('button', { name: /المتأخرات/ }))

    expect(await screen.findByText('مين عليه متأخرات؟')).toBeInTheDocument()
    expect(api.sendAssistantMessage).toHaveBeenCalledTimes(2)
    expect(api.sendAssistantMessage).toHaveBeenLastCalledWith(
      't-1',
      'مين عليه متأخرات؟',
      expect.anything(),
    )
    // أزرار الرد القديم بتختفي مع وصول الرد الجديد (الأحدث بس بيحمل خيارات)
    expect(screen.queryByTestId('reply-options')).not.toBeInTheDocument()
  })

  it('a reply without options renders as plain text — no option row', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      runId: 'r-plain',
      tool: 'assistant_answer',
      result: { text: 'رد بلا أزرار' },
      options: [],
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')
    fireEvent.change(input, { target: { value: 'سؤال' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(await screen.findByText('رد بلا أزرار')).toBeInTheDocument()
    expect(screen.queryByTestId('reply-options')).not.toBeInTheDocument()
  })
})

// ============================================================================
// جولة التطوير الثانية (2026-12-04): تصدير/مشاركة نتائج القراءة من
// العميل، أشرطة نسب في بطاقات النتائج، خيارات متابعة تحت نتائج
// القراءة (كانت تُسقَط صامتة)، بطاقات اقتراح الأدوات الجديدة
// (تنبيه/تذكير)، وتصريح الحزمة الجزئية عند التخطيط وعند التأكيد.
// ============================================================================

describe('AssistantPage — round 2 (export/share, bars, new proposals, partial batch)', () => {
  const writeText = vi.fn(async () => {})

  beforeEach(() => {
    api.fetchAssistantStatus.mockResolvedValue(READY_STATUS)
    api.sendAssistantMessage.mockReset()
    api.confirmAssistantProposal.mockReset()
    writeText.mockClear()
    Object.defineProperty(window.navigator, 'clipboard', {
      value: { writeText },
      configurable: true,
    })
  })

  it('a read bubble carries copy/share actions and the follow-up options render under it', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: 'المتأخرات الحالية\nالإجمالي: 900 ج — 2 طالب',
      runId: 'r-20',
      tool: 'unpaid_students',
      result: { total_balance: 900, count: 2, students: [] },
      options: [
        { id: 'remind_unpaid', label: 'ذكّرني أتابعهم', message: 'ذكّرني أتابع المتأخرين بكرة' },
      ],
    })
    renderPage()
    await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.click(screen.getByRole('button', { name: /المتأخرات/ }))

    expect(await screen.findByText(/الإجمالي: 900 ج/)).toBeInTheDocument()
    // أزرار التصدير/المشاركة داخل فقاعة النتيجة نفسها
    expect(screen.getByTestId('read-actions')).toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: /نسخ النتيجة/ }))
    await waitFor(() =>
      expect(writeText).toHaveBeenCalledWith('المتأخرات الحالية\nالإجمالي: 900 ج — 2 طالب'),
    )
    expect(await screen.findByText('اتنسخت')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /مشاركة النتيجة/ })).toBeInTheDocument()
    // خيارات المتابعة من الدالة ظاهرة تحت النتيجة (كانت تُسقَط قبل الجولة)
    expect(screen.getByTestId('reply-options')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /ذكّرني أتابعهم/ })).toBeInTheDocument()
  })

  it('a homework read renders a submission-rate percentage bar', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'answered',
      answerText: null,
      runId: 'r-21',
      tool: 'homework_summary',
      result: {
        session: { session_date: '2026-11-24' },
        attended: 10,
        submitted: 7,
        pending: 3,
        pending_students: [],
      },
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'واجب آخر حصة؟' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(await screen.findByTestId('result-bars')).toBeInTheDocument()
    expect(screen.getByText('نسبة تسليم الواجب')).toBeInTheDocument()
    expect(screen.getByText('70%')).toBeInTheDocument()
  })

  it('an alert-rule proposal card shows the condition line; a reminder card shows note and due date', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'proposed',
      runId: 'r-22',
      tool: 'create_alert_rule',
      payload: { kind: 'absence', min_absences: 3 },
      payloadHash: 'hash-rule',
      expiresAt: '',
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'لو غاب طالب أكتر من 3 مرات بلّغني' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(await screen.findByText('إنشاء قاعدة تنبيه غياب')).toBeInTheDocument()
    expect(screen.getByText('غياب طالب أكتر من 3 مرات')).toBeInTheDocument()
  })

  it('a reminder proposal card renders its own title and lines', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'proposed',
      runId: 'r-23',
      tool: 'create_reminder',
      payload: { note: 'أتابع المتأخرين', due_date: '2026-11-26' },
      payloadHash: 'hash-rem',
      expiresAt: '',
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'ذكّرني أتابع المتأخرين بكرة' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(await screen.findByText('تذكير متابعة')).toBeInTheDocument()
    expect(screen.getByText('أتابع المتأخرين')).toBeInTheDocument()
    expect(screen.getByText('2026-11-26')).toBeInTheDocument()
  })

  it('a batch proposal card declares plan-time skipped steps with their reasons', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'proposed',
      runId: 'r-24',
      tool: 'batch_actions',
      payload: {
        steps: [
          { tool: 'generate_sessions', payload: { group_id: 'g-1', month: '2026-12' } },
        ],
        skipped: [{ tool: 'add_student', reason: 'اسم الطالب مش واضح في الطلب' }],
      },
      payloadHash: 'hash-batch',
      expiresAt: '',
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'ولّد الحصص وضيف طالب' } })
    fireEvent.keyDown(input, { key: 'Enter' })

    expect(
      await screen.findByText('إجراء مجمّع — خطوات متسلسلة بتأكيد واحد'),
    ).toBeInTheDocument()
    expect(screen.getByText('هيتخطّى:')).toBeInTheDocument()
    expect(screen.getByText(/اسم الطالب مش واضح في الطلب/)).toBeInTheDocument()
  })

  it('a partially executed batch pushes a declaration bubble naming what was skipped and why', async () => {
    api.sendAssistantMessage.mockResolvedValue({
      kind: 'proposed',
      runId: 'r-25',
      tool: 'batch_actions',
      payload: {
        steps: [
          { tool: 'generate_sessions', payload: { group_id: 'g-1', month: '2026-12' } },
          { tool: 'generate_sessions', payload: { group_id: 'g-2', month: '2026-12' } },
        ],
      },
      payloadHash: 'hash-batch-2',
      expiresAt: '',
    })
    api.confirmAssistantProposal.mockResolvedValue({
      tool: 'batch_actions',
      result: {
        steps: [{ tool: 'generate_sessions', result: { created: 4 } }],
        skipped: [
          { tool: 'generate_sessions', reason: 'المجموعة ما بقتش موجودة' },
        ],
        partial: true,
      },
    })
    renderPage()
    const input = await screen.findByPlaceholderText('اكتب طلبك هنا…')

    fireEvent.change(input, { target: { value: 'ولّد حصص المجموعتين' } })
    fireEvent.keyDown(input, { key: 'Enter' })
    expect(
      await screen.findByText('إجراء مجمّع — خطوات متسلسلة بتأكيد واحد'),
    ).toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: /تأكيد التنفيذ/ }))

    // التصريح ظاهر: كم نُفّذ وكم تُخطّي وسبب التخطي — لا نجاح صامت
    expect(await screen.findByText(/اتنفذ 1 إجراء، واتخطّى 1/)).toBeInTheDocument()
    expect(screen.getByText(/المجموعة ما بقتش موجودة/)).toBeInTheDocument()
  })
})
