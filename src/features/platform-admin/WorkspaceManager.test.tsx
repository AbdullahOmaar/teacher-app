import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { WorkspaceManager } from './WorkspaceManager'
import { ActivateTeacherControl } from './ActivateTeacherControl'
import type { PlatformWorkspace } from './panel'

// ============================================================================
// بوابات أفعال صفحة المدرسين (3A-949 — الدفعة 1 + نموذج التفعيل
// 3A-956): مدير مساحة العمل يعرض الفعل المناسب لحالة الحساب فقط —
// التفعيل (باعتماد + اختيار باقة) لغير المفعّل، الإيقاف للمفعّل،
// وتمديد التجربة للحسابات ذات الطابع التجريبي فقط.
// ============================================================================

const activateMutate = vi.hoisted(() => vi.fn())

afterEach(() => {
  cleanup()
})

function mutationStub(mutate: ReturnType<typeof vi.fn> = vi.fn()) {
  return { mutate, isPending: false, isError: false, reset: vi.fn() }
}
function queryStub(data: unknown = null) {
  return { data, isPending: false, isError: false, refetch: vi.fn() }
}

vi.mock('./hooks', () => ({
  useAccountOverrides: () => queryStub([]),
  useApplyRoleTemplate: () => mutationStub(),
  useEffectiveEntitlements: () => queryStub(null),
  useExtendTrial: () => mutationStub(),
  useRevokeAccountOverride: () => mutationStub(),
  useRoleTemplates: () => queryStub([]),
  useSetAccountActivated: () => mutationStub(),
  useSetAccountOverride: () => mutationStub(),
  useSetSubscriptionPlan: () => mutationStub(),
  useActivateTeacher: () => mutationStub(activateMutate),
}))

function workspace(partial: Partial<PlatformWorkspace>): PlatformWorkspace {
  return {
    teacherId: 't-1',
    displayName: 'مدرس تجريبي',
    handle: null,
    ownerEmail: 'a@b.co',
    createdAt: '2026-11-01T00:00:00Z',
    accountActivated: true,
    planSlug: 'pro',
    subscriptionStatus: 'active',
    trialEndsAt: null,
    studentsCount: 3,
    lastActivityAt: null,
    ...partial,
  }
}

describe('WorkspaceManager — بوابات الأفعال حسب حالة الحساب', () => {
  it('حساب غير مفعّل: زر التفعيل ظاهر وزر الإيقاف غائب', () => {
    render(<WorkspaceManager workspace={workspace({ accountActivated: false, planSlug: 'trial', subscriptionStatus: 'trial' })} />)
    expect(screen.getByRole('button', { name: 'تفعيل الحساب' })).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'إيقاف الحساب' })).toBeNull()
  })

  it('حساب مفعّل بلا طابع تجريبي: الإيقاف ظاهر وكتلة التمديد غائبة', () => {
    render(<WorkspaceManager workspace={workspace({})} />)
    expect(screen.getByRole('button', { name: 'إيقاف الحساب' })).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'تمديد التجربة' })).toBeNull()
  })

  it('حساب تجريبي: زر تمديد التجربة ظاهر', () => {
    render(
      <WorkspaceManager
        workspace={workspace({
          planSlug: 'trial',
          subscriptionStatus: 'trial',
          trialEndsAt: '2026-12-15T00:00:00Z',
        })}
      />,
    )
    expect(screen.getByRole('button', { name: 'تمديد التجربة' })).toBeTruthy()
  })
})

describe('WorkspaceManager — التجاوزات: مفاتيح سجل الصفحات (0100)', () => {
  it('قائمة مفاتيح الخصائص تضم مفاتيح الصفحات بجانب القدرات القائمة', () => {
    render(<WorkspaceManager workspace={workspace({})} />)
    const select = screen.getByLabelText('المفتاح') as HTMLSelectElement
    const values = Array.from(select.options).map((o) => o.value)
    // قدرات قائمة (0059)
    expect(values).toContain('whatsapp_auto')
    expect(values).toContain('personal_page')
    // مفاتيح سجل الصفحات (0100 — خطة §3.1)
    expect(values).toContain('ai_assistant')
    expect(values).toContain('home')
    expect(values).toContain('whatsapp_settings')
    // مفتاح الصفحة الشخصية موجود مرة واحدة (قدرة قائمة لا تُضاعف)
    expect(values.filter((v) => v === 'personal_page')).toHaveLength(1)
  })
})

describe('ActivateTeacherControl — التفعيل اعتماد + باقة (3A-956)', () => {
  it('الزر يفتح مختار الباقة بالأربعة خيارات، والتأكيد يرسل الخيار', () => {
    activateMutate.mockClear()
    render(<ActivateTeacherControl teacherId="t-9" />)
    fireEvent.click(screen.getByRole('button', { name: 'تفعيل الحساب' }))
    const select = screen.getByLabelText('باقة التفعيل') as HTMLSelectElement
    const options = Array.from(select.options).map((o) => o.value)
    expect(options).toEqual(['free', 'pro', 'center', 'pro_trial'])
    // الافتراضي: تجربة برو 30 يوماً
    expect(select.value).toBe('pro_trial')
    fireEvent.change(select, { target: { value: 'center' } })
    fireEvent.click(screen.getByRole('button', { name: 'تأكيد' }))
    expect(activateMutate).toHaveBeenCalledWith(
      { teacherId: 't-9', choice: 'center', reason: '' },
      expect.anything(),
    )
  })
})
