import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, describe, expect, it } from 'vitest'
import { AdminLayout } from './AdminLayout'

// ============================================================================
// زر «رجوع للتطبيق» في ترويسة منطقة الأدمن (طلب مالك 2026-12-03):
// المالك كان بيفتح /admin وميلاقيش طريق خروج واضح. الزر جزء من هيكل
// الأدمن نفسه — ظاهر على كل صفحاته، هدفه الرئيسية «/» بتنقّل عادي
// (بلا خروج من الحساب ولا تغيير جلسة)، وغائب بره منطقة الأدمن لأنه
// لا يُركَّب إلا داخل AdminLayout.
// ============================================================================

afterEach(() => {
  cleanup()
})

function renderAdmin(initialPath: string) {
  return render(
    <MemoryRouter initialEntries={[initialPath]}>
      <Routes>
        <Route path="/" element={<div>APP HOME</div>} />
        <Route path="/admin" element={<AdminLayout />}>
          <Route index element={<div>DASHBOARD PAGE</div>} />
          <Route path="teachers" element={<div>TEACHERS PAGE</div>} />
        </Route>
      </Routes>
    </MemoryRouter>,
  )
}

describe('AdminLayout — زر رجوع للتطبيق', () => {
  it('ظاهر في ترويسة الأدمن بالتسمية، وهدفه الرئيسية، والنقر يرجّع للتطبيق', () => {
    renderAdmin('/admin')
    const link = screen.getByRole('link', { name: 'رجوع للتطبيق' })
    expect(link.getAttribute('href')).toBe('/')
    fireEvent.click(link)
    expect(screen.getByText('APP HOME')).toBeTruthy()
  })

  it('ظاهر على الصفحات الفرعية كمان (جزء من الهيكل مش من صفحة واحدة)', () => {
    renderAdmin('/admin/teachers')
    expect(screen.getByText('TEACHERS PAGE')).toBeTruthy()
    const link = screen.getByRole('link', { name: 'رجوع للتطبيق' })
    expect(link.getAttribute('href')).toBe('/')
  })
})
