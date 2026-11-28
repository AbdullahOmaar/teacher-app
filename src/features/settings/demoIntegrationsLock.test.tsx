import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AssistantKeyCard } from './AssistantKeyCard'
import { WhatsAppSettingsCard } from './WhatsAppSettingsCard'

// قفل التكاملات على حساب الديمو المشترك (0081 — MR-D11): بطاقتا
// «واتساب» و«مفتاح مزوّد الذكاء» في الإعدادات قراءة فقط على الديمو —
// كل الحقول والأزرار معطّلة مع ملاحظة مهذبة، والمدرس الحقيقي بلا أي
// تغيير. القفل الخادمي نفسه يُفحص حياً في قسم 0081 من authz_tests.

const authState = { email: 'demo@teacher-app.com' }

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({ user: { id: 'user-1', email: authState.email } }),
}))
vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 'teacher-1',
    role: 'owner',
    teacher: { phone: '01012345678' },
  }),
}))

const mutationStub = () => ({ mutateAsync: vi.fn(), isPending: false })
vi.mock('./hooks', () => ({
  useWhatsappConfig: () => ({ data: undefined, status: 'success' }),
  useWhatsappTemplates: () => ({ data: [], status: 'success' }),
  useWhatsappMessageLog: () => ({ data: [], status: 'success' }),
  useSendWhatsappTest: () => mutationStub(),
  useSetWhatsappToken: () => mutationStub(),
  useUpsertWhatsappConfig: () => mutationStub(),
  useUpsertWhatsappTemplate: () => mutationStub(),
  useSendWhatsappMessage: () => mutationStub(),
  useRequestPhoneLink: () => mutationStub(),
  useConfirmPhoneLink: () => mutationStub(),
}))
vi.mock('../auth/hooks', () => ({
  useUpdateOwnProfile: () => mutationStub(),
}))
vi.mock('../assistant/apiAssistant', () => ({
  PROVIDER_DEFAULT_MODELS: {
    openai: 'gpt-4o-mini',
    anthropic: 'claude-haiku-4-5',
    gemini: 'gemini-3.1-flash-lite',
    openai_compatible: null,
  },
  fetchProviderKeyStatus: async () => ({
    is_set: false,
    provider: null,
    model: null,
    updated_at: null,
  }),
  saveProviderKey: vi.fn(async () => {}),
  deleteProviderKey: vi.fn(async () => {}),
}))

function renderWithClient(ui: React.ReactElement) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(<QueryClientProvider client={qc}>{ui}</QueryClientProvider>)
}

describe('قفل التكاملات على الديمو (0081)', () => {
  beforeEach(() => {
    authState.email = 'demo@teacher-app.com'
  })
  afterEach(() => cleanup())

  it('بطاقة واتساب: كل الحقول والأزرار معطّلة على الديمو مع الملاحظة', async () => {
    renderWithClient(<WhatsAppSettingsCard />)
    expect(await screen.findByText(/الحساب التجريبي مشترك/)).toBeTruthy()
    // معرّفا phone_number_id وwaba_id يشتركان نفس الـ placeholder
    const idInputs = screen.getAllByPlaceholderText('123456789012345')
    expect(idInputs.length).toBe(2)
    for (const input of idInputs) expect(input).toBeDisabled()
    expect(screen.getByPlaceholderText('EAA…')).toBeDisabled()
    const buttons = screen.getAllByRole('button')
    expect(buttons.length).toBeGreaterThan(0)
    for (const b of buttons) expect(b).toBeDisabled()
  })

  it('بطاقة واتساب: المدرس الحقيقي بلا قفل ولا ملاحظة', async () => {
    authState.email = 'owner@example.com'
    renderWithClient(<WhatsAppSettingsCard />)
    expect(screen.queryByText(/الحساب التجريبي مشترك/)).toBeNull()
    const idInputs = screen.getAllByPlaceholderText('123456789012345')
    expect(idInputs.length).toBe(2)
    for (const input of idInputs) expect(input).not.toBeDisabled()
    expect(screen.getByPlaceholderText('EAA…')).not.toBeDisabled()
  })

  it('بطاقة مفتاح الذكاء: الحقول والزر معطّلة على الديمو مع الملاحظة', async () => {
    renderWithClient(<AssistantKeyCard />)
    expect(await screen.findByText(/الحساب التجريبي مشترك/)).toBeTruthy()
    const keyInput = await screen.findByPlaceholderText('sk-…')
    expect(keyInput).toBeDisabled()
    fireEvent.change(keyInput, { target: { value: 'sk-test-key' } })
    const saveBtn = screen.getByRole('button', { name: /حفظ/ })
    expect(saveBtn).toBeDisabled()
  })

  it('بطاقة مفتاح الذكاء: المدرس الحقيقي يحفظ كالمعتاد', async () => {
    authState.email = 'owner@example.com'
    renderWithClient(<AssistantKeyCard />)
    expect(screen.queryByText(/الحساب التجريبي مشترك/)).toBeNull()
    const keyInput = await screen.findByPlaceholderText('sk-…')
    expect(keyInput).not.toBeDisabled()
    fireEvent.change(keyInput, { target: { value: 'sk-test-key' } })
    expect(screen.getByRole('button', { name: /حفظ/ })).not.toBeDisabled()
  })
})
