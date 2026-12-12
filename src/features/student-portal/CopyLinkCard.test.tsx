import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'

const copyText = vi.fn()
vi.mock('../../lib/clipboard', () => ({ copyText: (s: string) => copyText(s) }))

import { CopyLinkCard } from './CopyLinkCard'
import { t } from '../../i18n'

// ===========================================================================
// OS-2019: حفظ رابط بوابة الطالب — زر النسخ وحالاته
// ===========================================================================
describe('CopyLinkCard', () => {
  afterEach(() => {
    cleanup()
    copyText.mockReset()
  })

  it('بينسخ الرابط اللي اتبعتله', async () => {
    copyText.mockResolvedValue(true)
    render(<CopyLinkCard href="https://x.test/student-portal?t=abc" />)
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('studentPortal.copyLink')) }))
    await Promise.resolve()
    expect(copyText.mock.calls[0][0]).toBe('https://x.test/student-portal?t=abc')
    expect(await screen.findByText(t('studentPortal.copyLinkDone'))).toBeTruthy()
  })

  it('لما الحافظة ترفض بيقولها بالكلام مش بس أيقونة', async () => {
    copyText.mockResolvedValue(false)
    render(<CopyLinkCard href="https://x.test/student-portal?t=abc" />)
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('studentPortal.copyLink')) }))
    expect(await screen.findByText(t('studentPortal.copyLinkFailed'))).toBeTruthy()
  })
})
