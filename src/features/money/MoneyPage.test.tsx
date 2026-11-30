import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { monthStartStr, todayStr } from '../home/api'
import { periodLabel } from '../invoices/api'
import { MoneyPage } from './MoneyPage'

// ============================================================================
// فهرس المال (قاعدة الإعدادات MR-D28 مطبّقة على المال — أمر المالك
// 2026-11-30): الاختبار يثبّت أن ‎/money صار فهرس تنقّل فقط —
// مجموعتان وثلاثة صفوف أقسام بقيم حقيقية — بلا أي محتوى قسم inline
// وبلا عناصر قابلة للتوسّع، وأن الضغط على كل صف ينقل لمسار قسمه،
// وأن غير المالك يرى بطاقة القفل وحدها بلا أي صف.
// ============================================================================

const access = vi.hoisted(() => ({ role: 'owner' as 'owner' | 'assistant' }))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    teacher: null,
    role: access.role,
    permissions: {},
  }),
}))

vi.mock('../../lib/routePrefetch', () => ({
  prefetchRoute: () => undefined,
  prefetchRoutesIdle: () => () => undefined,
}))

function renderIndex() {
  return render(
    <MemoryRouter initialEntries={['/money']}>
      <Routes>
        <Route path="/money" element={<MoneyPage />} />
        <Route path="/money/month" element={<div>وجهة الشهر</div>} />
        <Route path="/money/day" element={<div>وجهة اليوم</div>} />
        <Route path="/money/ledger" element={<div>وجهة الدفتر</div>} />
      </Routes>
    </MemoryRouter>,
  )
}

describe('MoneyPage — فهرس المال', () => {
  beforeEach(() => {
    access.role = 'owner'
  })
  afterEach(() => cleanup())

  it('يعرض مجموعتي الفهرس وصفوف الأقسام الثلاثة', () => {
    renderIndex()
    expect(screen.getByText('الشهر')).toBeTruthy()
    expect(screen.getByText('اليوم والسنتر')).toBeTruthy()
    expect(screen.getByText('الأرباح والمصروفات الشهرية')).toBeTruthy()
    expect(screen.getByText('الإغلاق اليومي وتدقيق اليوم')).toBeTruthy()
    expect(screen.getByText('دفتر السنتر — المشتريات والمبيعات')).toBeTruthy()
  })

  it('يعرض اسم الشهر الحالي قيمةً في صف الشهر', () => {
    renderIndex()
    const expected = periodLabel(monthStartStr(todayStr()))
    expect(screen.getByText(expected)).toBeTruthy()
  })

  it('لا يعرض أي محتوى قسم inline ولا عناصر قابلة للتوسع', () => {
    const { container } = renderIndex()
    // عنوان قسم الإغلاق اليومي كان يظهر inline في الصفحة المجمّعة
    expect(screen.queryByText('الإغلاق اليومي للخزنة')).toBeNull()
    expect(screen.queryByRole('tablist')).toBeNull()
    expect(container.querySelector('[aria-expanded]')).toBeNull()
  })

  it('الضغط على صف الشهر ينقل إلى /money/month', () => {
    renderIndex()
    fireEvent.click(screen.getByRole('button', { name: /الأرباح والمصروفات الشهرية/ }))
    expect(screen.getByText('وجهة الشهر')).toBeTruthy()
  })

  it('الضغط على صف اليوم ينقل إلى /money/day', () => {
    renderIndex()
    fireEvent.click(screen.getByRole('button', { name: /الإغلاق اليومي وتدقيق اليوم/ }))
    expect(screen.getByText('وجهة اليوم')).toBeTruthy()
  })

  it('الضغط على صف الدفتر ينقل إلى /money/ledger', () => {
    renderIndex()
    fireEvent.click(screen.getByRole('button', { name: /دفتر السنتر/ }))
    expect(screen.getByText('وجهة الدفتر')).toBeTruthy()
  })

  it('غير المالك: بطاقة القفل فقط بلا أي صف تنقّل', () => {
    access.role = 'assistant'
    renderIndex()
    expect(screen.getByText('المصروفات والأرباح للمالك فقط')).toBeTruthy()
    expect(screen.queryByText('الأرباح والمصروفات الشهرية')).toBeNull()
    expect(screen.queryByText('الشهر')).toBeNull()
  })
})
