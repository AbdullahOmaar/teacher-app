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
