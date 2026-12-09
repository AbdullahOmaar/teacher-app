import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import type { EnrolmentLinkRow } from '../../types/database'
import { EnrolLinkCard } from './EnrolLinkCard'

// ===========================================================================
// بطاقة «صفحة الحجز العامة» في الإعدادات (بند المالك 27 — 0111، وتأكيد
// المالك 2026-12-03 بعد معاينة حية): الرابط لازم يبقى ظاهراً بنصّه
// الكامل دايماً مع نسخ ومشاركة — لا يضيع بعد الإنشاء. الحالات المثبتة:
// ١) رمز محفوظ (token_plain موجود) ⇒ الرابط الكامل + نسخ + مشاركة
//    واتساب + رابط صفحة السنتر المشتق.
// ٢) صف قديم (قبل 0111 — بلا رمز محفوظ) ⇒ الرسالة الصادقة: الرابط
//    الحالي شغال وبيستقبل حجوزات، بس نصّه مش محفوظ — والتجديد مرة
//    واحدة بيخزّنه (مع تحذير إن التجديد بيوقف القديم). لا رابط وهمي.
// ٣) لا رابط أصلاً ⇒ دعوة الإنشاء.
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

vi.mock('./hooks', () => ({
  useEnrolmentLink: () => ({ data: linkState.row, isPending: false, error: null }),
  useGenerateEnrolmentLink: () => ({
    mutateAsync: vi
      .fn()
      .mockResolvedValue(`${window.location.origin}/book?t=new-token-xyz`),
    isPending: false,
  }),
  useSetEnrolmentEnabled: () => ({
    mutateAsync: vi.fn().mockResolvedValue(undefined),
    isPending: false,
  }),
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

afterEach(() => {
  cleanup()
  linkState.row = null
})

describe('EnrolLinkCard — رابط الحجز ظاهر دايماً (بند المالك 27)', () => {
  it('رمز محفوظ ⇒ الرابط الكامل بنصّه + نسخ + مشاركة + رابط السنتر', () => {
    linkState.row = row('tok-abc')
    render(<EnrolLinkCard />)
    const origin = window.location.origin
    expect(screen.getByText(`${origin}/book?t=tok-abc`)).toBeTruthy()
    expect(screen.getByText(`${origin}/centre?t=tok-abc`)).toBeTruthy()
    expect(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardCopyLink')) }),
    ).toBeTruthy()
    const share = screen.getByRole('link', {
      name: new RegExp(t('enrol.cardShareWhatsapp')),
    })
    expect(share.getAttribute('href')).toContain('wa.me')
  })

  it('صف قديم بلا رمز محفوظ ⇒ رسالة صادقة (الرابط شغال) + فعل التجديد، وبلا رابط معروض', () => {
    linkState.row = row(null)
    render(<EnrolLinkCard />)
    const note = screen.getByText(t('enrol.cardRawLinkNote'))
    expect(note.textContent).toContain('شغال زي ما هو')
    expect(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardRegenAction')) }),
    ).toBeTruthy()
    expect(screen.queryByText(/\/book\?t=/)).toBeNull()
  })

  it('لا رابط أصلاً ⇒ دعوة الإنشاء', () => {
    linkState.row = null
    render(<EnrolLinkCard />)
    expect(screen.getByText(t('enrol.cardNoLink'))).toBeTruthy()
    expect(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardCreateAction')) }),
    ).toBeTruthy()
  })

  it('التجديد من صف قديم ⇒ الرابط الجديد يظهر فوراً مع زر النسخ (D3)', async () => {
    linkState.row = row(null)
    render(<EnrolLinkCard />)
    fireEvent.click(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardRegenAction')) }),
    )
    fireEvent.click(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardRegenConfirm')) }),
    )
    const origin = window.location.origin
    await waitFor(() =>
      expect(screen.getByText(`${origin}/book?t=new-token-xyz`)).toBeTruthy(),
    )
    expect(
      screen.getByRole('button', { name: new RegExp(t('enrol.cardCopyLink')) }),
    ).toBeTruthy()
  })
})
