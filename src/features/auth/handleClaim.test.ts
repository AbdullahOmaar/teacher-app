import { describe, expect, it, vi } from 'vitest'
import { claimFirstAvailableHandle } from './api'

// MR-D121: اسم مستخدم مضمون لكل تسجيل — يتخطى المأخوذ، ويجرّب التالي
// عند أي رفض/سباق، ثم لاحقة عشوائية، ولا يعيد اسمين متطابقين أبداً
// (التفرد النهائي خادمي بفهرس teachers_handle_uq في 0085).
describe('claimFirstAvailableHandle — ضمان اسم فريد', () => {
  it('يأخذ أول مرشّح متاح ويتخطى المأخوذ', async () => {
    const taken = new Set(['ahmd_mhmd', 'ahmd_mhmd2'])
    const claimed = await claimFirstAvailableHandle(
      ['ahmd_mhmd', 'ahmd_mhmd2', 'ahmd_mhmd3'],
      async (c) => !taken.has(c),
      async (c) => c,
      () => 'teacher_zzzz',
    )
    expect(claimed).toBe('ahmd_mhmd3')
  })

  it('ينتقل للمرشّح التالي عند تصادم لحظي في الادعاء', async () => {
    const claim = vi.fn(async (c: string) => {
      if (c === 'ahmd_mhmd') throw new Error('handle_taken')
      return c
    })
    const claimed = await claimFirstAvailableHandle(
      ['ahmd_mhmd', 'ahmd_mhmd2'],
      async () => true,
      claim,
      () => 'teacher_zzzz',
    )
    expect(claimed).toBe('ahmd_mhmd2')
    expect(claim).toHaveBeenCalledTimes(2)
  })

  it('يسقط للاحتياطي العشوائي ثم null لو فشل كل شيء', async () => {
    const claim = vi.fn(async () => {
      throw new Error('account_not_activated')
    })
    const randomCandidate = vi.fn(() => 'teacher_abcd')
    const claimed = await claimFirstAvailableHandle(
      ['ahmd_mhmd'],
      async () => true,
      claim,
      randomCandidate,
    )
    expect(claimed).toBeNull()
    expect(randomCandidate).toHaveBeenCalledTimes(3)
  })

  it('يستخدم الاحتياطي العشوائي حين تكون كل المرشّحات غير متاحة', async () => {
    const claimed = await claimFirstAvailableHandle(
      ['ahmd_mhmd', 'ahmd_mhmd2'],
      async () => false,
      async (c) => c,
      () => 'teacher_q7x2',
    )
    expect(claimed).toBe('teacher_q7x2')
  })
})
