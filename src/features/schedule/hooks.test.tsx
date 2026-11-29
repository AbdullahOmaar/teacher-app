import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { renderHook, waitFor } from '@testing-library/react'
import type { ReactNode } from 'react'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { GroupRow } from '../../types/database'
import { ensureSessionsGenerated } from './api'
import { useGeneration } from './hooks'

/**
 * تقوية إعادة محاولة التوليد (MR-D57): ردّ واحد مقطوع في المنتصف
 * (IncompleteRead) كان يستنفد المحاولة الوحيدة (retry: 1) فيعلّق
 * سلسلة (مجموعات ← توليد ← حصص اليوم) كلها — قراءة اليوم معطّلة حتى
 * نجاح التوليد فلا تستقر قائمة الحصص أبداً (فشل e2e 04-attendance).
 * العقد الجديد: 3 محاولات — فشلان عابران ثم نجاح = نجاح نهائي،
 * وفشل دائم = خطأ بعد 4 نداءات (1 + 3) لا تعليق صامت.
 */

vi.mock('./api', () => ({
  addHolidayDates: vi.fn(),
  createExtraSession: vi.fn(),
  deleteHoliday: vi.fn(),
  ensureSessionsGenerated: vi.fn(),
  fetchHolidays: vi.fn(),
  fetchSessionsInRange: vi.fn(),
  moveSession: vi.fn(),
  setSessionStatus: vi.fn(),
}))

const ensureMock = vi.mocked(ensureSessionsGenerated)
const groups = [{ id: 'g1' }] as unknown as GroupRow[]
const MONTHS = ['2026-11-01']

function freshClient(): QueryClient {
  return new QueryClient({
    defaultOptions: { queries: { retryDelay: 0 } },
  })
}

function renderGeneration(qc: QueryClient) {
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={qc}>{children}</QueryClientProvider>
  )
  return renderHook(() => useGeneration('teacher-1', groups, MONTHS), { wrapper })
}

describe('useGeneration — إعادة محاولة التوليد (MR-D57)', () => {
  beforeEach(() => {
    ensureMock.mockReset()
  })

  it('ينجح من أول محاولة عندما ينجح التوليد فوراً', async () => {
    ensureMock.mockResolvedValue(undefined)
    const { result } = renderGeneration(freshClient())

    await waitFor(() => expect(result.current.isSuccess).toBe(true))
    expect(ensureMock.mock.calls.length).toBe(1)
  })

  it('يستعيد بعد فشلين عابرين وينجح في المحاولة الثالثة', async () => {
    ensureMock
      .mockRejectedValueOnce(new Error('IncompleteRead'))
      .mockRejectedValueOnce(new Error('IncompleteRead'))
      .mockResolvedValue(undefined)
    const { result } = renderGeneration(freshClient())

    await waitFor(() => expect(result.current.isSuccess).toBe(true))
    expect(ensureMock.mock.calls.length).toBe(3)
  })

  it('يستقر على الخطأ بعد استنفاد المحاولات عند فشل دائم (4 نداءات)', async () => {
    ensureMock.mockRejectedValue(new Error('IncompleteRead'))
    const { result } = renderGeneration(freshClient())

    await waitFor(() => expect(result.current.isError).toBe(true))
    expect(ensureMock.mock.calls.length).toBe(4)
  })
})
