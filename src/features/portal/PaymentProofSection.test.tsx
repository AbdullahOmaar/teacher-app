import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

// ===========================================================================
// OS-2018: قسم «إثبات دفع» — المبلغ المستحق يظهر ويتملى تلقائيًا
// الهوكس متستبدلة (الشبكة مش جزء من الاختبار) — اللي بيتأكد هنا هو
// الخانة والقيم اللي ولي الأمر بيشوفها.
// ===========================================================================
const proofsState: { data: unknown[] } = { data: [] }

vi.mock('./hooks', async () => {
  const actual = await vi.importActual<typeof import('./hooks')>('./hooks')
  return {
    ...actual,
    usePortalProofs: () => ({ data: proofsState.data, isPending: false }),
    useSubmitPortalProof: () => ({ mutate: () => undefined, isPending: false, isError: false }),
  }
})

vi.mock('../../components/ui/toast', () => ({ useToast: () => () => undefined }))

import { PaymentProofSection } from './PortalPage'
import { t } from '../../i18n'
import { formatMoney } from '../../lib/format'

function renderSection(balance: number) {
  render(<PaymentProofSection studentId="s1" rawToken="tok" balance={balance} />)
  const input = document.querySelector('input[inputmode="decimal"]') as HTMLInputElement | null
  return { input }
}

describe('PaymentProofSection — المستحق في خانة المبلغ', () => {
  beforeEach(() => {
    proofsState.data = []
  })
  afterEach(() => {
    cleanup()
  })

  it('الخانة بتتملى بالمستحق من غير ما ولي الأمر يكتبه', () => {
    const { input } = renderSection(400)
    expect(input?.value).toBe('400')
  })

  it('سطر المستحق ظاهر في نفس البطاقة', () => {
    renderSection(400)
    // السطر كامل مع المبلغ المنسّق (النص جوه span جنب أيقونة، فالمطابقة على textContent)
    const expected = t('portal.pageProofDueLine', { amount: formatMoney(400) })
    const hit = screen.getByText(
      (_, el) => el?.tagName === 'SPAN' && (el.textContent ?? '').trim() === expected,
    )
    expect(hit).toBeTruthy()
  })

  it('لما مفيش مستحق: الخانة فاضية وسطر «مفيش مبلغ مستحق» ظاهر', () => {
    const { input } = renderSection(0)
    expect(input?.value).toBe('')
    expect(screen.getByText(t('portal.pageProofNoDueLine'))).toBeTruthy()
  })

  it('سبب رفض آخر إثبات بيظهر فوق النموذج مش في السجل بس', () => {
    proofsState.data = [
      { id: 'p1', amount: 100, method: 'vodafone_cash', status: 'rejected', rejection_reason: 'المبلغ مش مطابق للقطة', created_at: '2026-12-10T10:00:00Z' },
    ]
    renderSection(400)
    expect(
      screen.getByText(t('portal.pageProofLastRejected', { reason: 'المبلغ مش مطابق للقطة' })),
    ).toBeTruthy()
  })
})
