import { cleanup, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { ProfileSection } from './ProfileSection'
import type { TeacherRow } from '../../../types/database'

// ============================================================================
// اسم المستخدم في «ملف المدرس» (MR-D121 + قرار سند النهائي):
// 1) حساب غير مفعّل: الحقل مقفول + سطر واحد يوضّح إن الاسم بيتولّد
//    تلقائياً بعد التفعيل (لأن بوابة 0091 ترفض set_teacher_handle).
// 2) حساب مفعّل بلا اسم (فشل التوليد التلقائي): الحقل مفتوح وسطر خطأ
//    واضح — لا فشل صامت.
// ============================================================================

const h = vi.hoisted(() => ({
  known: true,
  activated: false,
  setTeacherHandle: vi.fn(async () => 'new_name'),
  checkHandleAvailability: vi.fn(async () => ({ available: true, reason: 'available' })),
}))

vi.mock('../../../hooks/useActivationGate', () => ({
  useActivationGate: () => ({ known: h.known, activated: h.activated, guard: () => true }),
}))

vi.mock('../../auth/api', () => ({
  setTeacherHandle: h.setTeacherHandle,
  checkHandleAvailability: h.checkHandleAvailability,
}))

const centre = {
  id: 'c-1',
  display_name: 'مدرس تجريبي',
  avatar_url: null,
  phone: '01000000000',
  handle: null,
  owner_user_id: 'u-1',
  account_activated: false,
  created_at: '2026-12-01T00:00:00Z',
  updated_at: '2026-12-01T00:00:00Z',
} as unknown as TeacherRow

function renderSection(overrides: { centre?: TeacherRow } = {}) {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <ProfileSection
        managedCentre={overrides.centre ?? centre}
        profileMsg={null}
        profileName={null}
        profilePhone={null}
        profileAvatar={null}
        setProfileName={() => {}}
        setProfilePhone={() => {}}
        setProfileAvatar={() => {}}
        handleProfileSave={() => {}}
        updateProfile={{ isPending: false } as never}
      />
    </QueryClientProvider>,
  )
}

const usernameField = () =>
  screen.getByLabelText('اسم المستخدم (بالإنجليزية)') as HTMLInputElement

describe('ProfileSection — اسم المستخدم قبل/بعد التفعيل (MR-D121)', () => {
  afterEach(() => {
    cleanup()
    h.known = true
    h.activated = false
  })

  it('حساب غير مفعّل: الحقل مقفول وسطر «بيتولّد تلقائياً بعد التفعيل» ظاهر', () => {
    renderSection()
    expect(usernameField().disabled).toBe(true)
    expect(screen.getByText(/بيتولّد تلقائياً أول ما يتفعّل حسابك/)).toBeTruthy()
    // مفيش سطر «فشل التوليد» قبل التفعيل — ده متوقع مش خطأ
    expect(screen.queryByText(/متولّدش اسم المستخدم/)).toBeNull()
  })

  it('حساب مفعّل بلا اسم (فشل التوليد): الحقل مفتوح وسطر خطأ واضح', () => {
    h.activated = true
    renderSection()
    expect(usernameField().disabled).toBe(false)
    expect(screen.getByText(/متولّدش اسم المستخدم تلقائياً/)).toBeTruthy()
    expect(screen.queryByText(/بيتولّد تلقائياً أول ما يتفعّل حسابك/)).toBeNull()
  })

  it('حساب مفعّل باسم موجود: لا قفل ولا سطر خطأ، والاسم معروض', () => {
    h.activated = true
    renderSection({ centre: { ...centre, handle: 'mr_test' } as unknown as TeacherRow })
    expect(usernameField().disabled).toBe(false)
    expect(usernameField().value).toBe('mr_test')
    expect(screen.queryByText(/متولّدش اسم المستخدم/)).toBeNull()
    expect(screen.queryByText(/بيتولّد تلقائياً أول ما يتفعّل حسابك/)).toBeNull()
  })
})
