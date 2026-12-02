import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { QuranPage } from './QuranPage'

// ============================================================================
// صفحة «الحفظ والقرآن» النايمة (قرار مالك 2026-11-30 + تشويق مصمم
// 2026-12-02): السطح كله صفحة تشويق «قريبًا» مصممة من القاموس —
// شارة ولمحة عمّا يأتي (حفظ/تسميع/متابعة) — لا خطأ خام ولا عناصر
// تحكم ميتة (قاعدة الأسطح النايمة 2026-11-26).
// ============================================================================

afterEach(() => cleanup())

describe('QuranPage — «الحفظ والقرآن» (حالة «قريبًا» المصممة)', () => {
  it('renders the designed coming-soon state from the dictionary', () => {
    render(<QuranPage />)
    expect(screen.getByText('الحفظ والقرآن قريباً')).toBeInTheDocument()
    expect(
      screen.getByText(
        'قسم مخصص لمتابعة حفظ القرآن الكريم لطلابك — الحفظ والمراجعة والتسميع.',
      ),
    ).toBeInTheDocument()
    expect(screen.getByText(/لسه بيتبني/)).toBeInTheDocument()
  })

  it('renders the teaser: badge and the three coming features (display only)', () => {
    render(<QuranPage />)
    expect(screen.getByText('قريباً')).toBeInTheDocument()
    expect(screen.getByText('اللي جاي في القسم')).toBeInTheDocument()
    expect(screen.getByText('خطط الحفظ')).toBeInTheDocument()
    expect(screen.getByText('التسميع والتلاوة')).toBeInTheDocument()
    expect(screen.getByText('متابعة التقدّم')).toBeInTheDocument()
  })

  it('has no interactive controls — a dormant surface makes no promises', () => {
    const { container } = render(<QuranPage />)
    expect(
      container.querySelectorAll('button, a, input, select, textarea'),
    ).toHaveLength(0)
  })
})
