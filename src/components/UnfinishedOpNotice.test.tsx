import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { UnfinishedOpNotice } from './UnfinishedOpNotice'
import { markPendingOp } from '../lib/pendingOp'
import { t } from '../i18n'

// QA-3: «العملية ما تمتش» — التنبيه بيظهر مرة واحدة بعد إعادة تحميل
// الصفحة وسط عملية إرسال، ولنوع العملية الصح بس.
afterEach(() => {
  cleanup()
  sessionStorage.clear()
})

describe('UnfinishedOpNotice', () => {
  it('بيظهر بعد إعادة تحميل وسط تسجيل دفعة', () => {
    markPendingOp('payment')
    render(<UnfinishedOpNotice kind="payment" />)
    expect(screen.getByText(t('invoices.opNotFinished'))).toBeTruthy()
  })

  it('ما بيظهرش لو العملية كانت من نوع تاني', () => {
    markPendingOp('issueInvoices')
    render(<UnfinishedOpNotice kind="payment" />)
    expect(screen.queryByText(t('invoices.opNotFinished'))).toBe(null)
  })

  it('ما بيظهرش من غير علامة', () => {
    render(<UnfinishedOpNotice kind="payment" />)
    expect(screen.queryByText(t('invoices.opNotFinished'))).toBe(null)
  })
})
