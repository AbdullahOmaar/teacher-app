import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it } from 'vitest'
import { QuranPage } from './QuranPage'

// ============================================================================
// صفحة «الحفظ والقرآن» — جولة تعريفية بملء الشاشة (طلب المالك 2026-12-21:
// «تابات بيفيجيت بينهم… اعمل نفس الصورة بالظبط»): ثلاث تابات = التلات
// كروت القديمة، «تخطي» و«يلا نبدأ/التالي» وسهم رجوع ونقاط تقدّم،
// والنصوص كلها من القاموس. (الاختبار القديم كان يثبّت «سطح نايم بلا
// عناصر تحكم» — أُلغي بقرار المالك ده.)
// ============================================================================

afterEach(() => cleanup())

const renderPage = () =>
  render(
    <MemoryRouter>
      <QuranPage />
    </MemoryRouter>,
  )

describe('QuranPage — «الحفظ والقرآن» جولة تعريفية', () => {
  it('starts on the first tab with its title, body and badge', () => {
    renderPage()
    expect(screen.getByText('خطط الحفظ')).toBeInTheDocument()
    expect(
      screen.getByText(
        'مقدار حفظ محدد لكل طالب أو مجموعة، متقسّم على الحصص بخطة واضحة من غير ورق ولا جداول برّه التطبيق.',
      ),
    ).toBeInTheDocument()
    expect(screen.getByText('قريباً')).toBeInTheDocument()
    // اسم القسم موجود في التوب بار بتاع القشرة — مش مكرر جوه الصفحة
    expect(screen.queryByText('الحفظ والقرآن')).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'يلا نبدأ' })).toBeInTheDocument()
  })

  it('walks the three tabs forward and back', () => {
    renderPage()
    fireEvent.click(screen.getByRole('button', { name: 'يلا نبدأ' }))
    expect(screen.getByText('التسميع والتلاوة')).toBeInTheDocument()
    expect(screen.queryByText('خطط الحفظ')).not.toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'التالي' }))
    expect(screen.getByText('متابعة التقدّم')).toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'رجوع' }))
    expect(screen.getByText('التسميع والتلاوة')).toBeInTheDocument()
  })

  it('skip jumps to the last tab and dots jump directly', () => {
    renderPage()
    fireEvent.click(screen.getByRole('button', { name: 'تخطي' }))
    expect(screen.getByText('متابعة التقدّم')).toBeInTheDocument()
    // «تخطي» يختفي في آخر تاب
    expect(screen.queryByRole('button', { name: 'تخطي' })).not.toBeInTheDocument()

    fireEvent.click(screen.getByRole('button', { name: 'خطوة 1' }))
    expect(screen.getByText('خطط الحفظ')).toBeInTheDocument()
  })
})
