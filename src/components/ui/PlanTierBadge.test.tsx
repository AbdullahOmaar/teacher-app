import { cleanup, render } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { PlanTierBadge } from './PlanTierBadge'

// ===========================================================================
// شارة دوفي المصغّرة (تجربة مالك 2026-11-30): تُرسم لسنتر (جولد)
// وبرو فقط — المجاني وغياب مصدر الباقة = لا شارة إطلاقاً.
// ===========================================================================

afterEach(() => {
  cleanup()
})

describe('PlanTierBadge — شارة دوفي للباقات', () => {
  it('باقة سنتر ← شارة الجولد بجانب الاسم', () => {
    const { container } = render(<PlanTierBadge planSlug="center" />)
    const img = container.querySelector('img')
    expect(img).not.toBeNull()
    expect(img!.getAttribute('src')).toContain('doffy-gold-badge')
    expect(img!.getAttribute('width')).toBeNull()
    expect(img!.style.width).toBe('20px')
    expect(img!.style.height).toBe('20px')
  })

  it('باقة برو ← شارة البرو', () => {
    const { container } = render(<PlanTierBadge planSlug="pro" />)
    const img = container.querySelector('img')
    expect(img).not.toBeNull()
    expect(img!.getAttribute('src')).toContain('doffy-pro-badge')
  })

  it('باقة مجانية ← لا شارة', () => {
    const { container } = render(<PlanTierBadge planSlug="free" />)
    expect(container.querySelector('img')).toBeNull()
  })

  it('بلا مصدر باقة (null) ← لا شارة', () => {
    const { container } = render(<PlanTierBadge planSlug={null} />)
    expect(container.querySelector('img')).toBeNull()
  })
})
