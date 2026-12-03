import { cleanup, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import type { EnrolmentLinkRow } from '../../types/database'
import { GroupBookingLinkCard } from './GroupBookingLinkCard'

// ===========================================================================
// بطاقة «رابط حجز المجموعة» (بند المالك 29 فوق قاعدة بند 27 — 0111):
// رابط المجموعة (= رمز السنتر + ‎?g=‎) ظاهر بنصّه دايماً مع نسخ ومشاركة
// متى كان الرمز محفوظاً. وبلاغ المالك 2026-12-03 من معاينة حية ثبّت
// حالتين: ١) الصفوف القديمة (بلا رمز محفوظ) تعرض الرسالة الصادقة
// (الرابط الحالي شغال) لا رابطاً وهمياً؛ ٢) زر «فتح إعدادات صفحة
// الحجز» كان لازقاً في اللي فوقه وبلا أيقونة — لازم مسافة علوية
// وأيقونة زي باقي الأزرار، في حالتي «لا رابط» و«رابط قديم» معاً.
// ===========================================================================

const linkState = vi.hoisted(() => ({
  row: null as EnrolmentLinkRow | null,
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: { display_name: 'مدرس تجريبي' },
    role: 'owner',
    permissions: {},
    ownTeacher: null,
    ownTeachers: [],
    memberships: [],
  }),
}))

vi.mock('../enrol/hooks', () => ({
  useEnrolmentLink: () => ({ data: linkState.row, isPending: false, error: null }),
}))

vi.mock('../settings/hooks', () => ({
  useTeacherSettings: () => ({ data: { brand_name: 'سنتر النور' }, isPending: false }),
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => vi.fn(),
}))

function row(tokenPlain: string | null): EnrolmentLinkRow {
  return {
    teacher_id: 't-1',
    token_plain: tokenPlain,
    enabled: true,
    last_used_at: null,
    created_at: '2026-11-25T01:10:33Z',
    updated_at: '2026-12-01T06:19:06Z',
  }
}

function renderCard(archived = false) {
  return render(
    <MemoryRouter>
      <GroupBookingLinkCard groupId="g-1" groupName="مجموعة السبت" archived={archived} />
    </MemoryRouter>,
  )
}

function settingsLink() {
  return screen.getByRole('link', {
    name: new RegExp(t('enrol.groupLinkOpenSettings')),
  })
}

afterEach(() => {
  cleanup()
  linkState.row = null
})

describe('GroupBookingLinkCard — رابط المجموعة ظاهر دايماً (بندا المالك 27+29)', () => {
  it('رمز محفوظ ⇒ رابط المجموعة الكامل بنصّه + نسخ + مشاركة واتساب', () => {
    linkState.row = row('tok-abc')
    renderCard()
    const origin = window.location.origin
    expect(screen.getByText(`${origin}/book?t=tok-abc&g=g-1`)).toBeTruthy()
    expect(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardCopyLink')) }),
    ).toBeTruthy()
    const share = screen.getByRole('link', {
      name: new RegExp(t('enrol.cardShareWhatsapp')),
    })
    expect(share.getAttribute('href')).toContain('wa.me')
  })

  it('صف قديم بلا رمز محفوظ ⇒ الرسالة الصادقة + زر إعدادات بمسافة وأيقونة', () => {
    linkState.row = row(null)
    renderCard()
    expect(screen.getByText(t('enrol.cardRawLinkNote'))).toBeTruthy()
    expect(screen.queryByText(/\/book\?t=/)).toBeNull()
    const link = settingsLink()
    expect(link.getAttribute('href')).toBe('/settings/booking-link')
    expect(link.className).toContain('mt-3')
    expect(link.querySelector('svg')).not.toBeNull()
  })

  it('لا رابط سنتر أصلاً ⇒ شرح + زر إعدادات بمسافة وأيقونة', () => {
    linkState.row = null
    renderCard()
    expect(screen.getByText(t('enrol.groupLinkNoLink'))).toBeTruthy()
    const link = settingsLink()
    expect(link.className).toContain('mt-3')
    expect(link.querySelector('svg')).not.toBeNull()
  })

  it('مجموعة مؤرشفة ⇒ لا بطاقة', () => {
    linkState.row = row('tok-abc')
    const { container } = renderCard(true)
    expect(container.textContent).toBe('')
  })
})
