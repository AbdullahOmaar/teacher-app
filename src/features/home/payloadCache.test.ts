import { describe, expect, it, vi } from 'vitest'

const h = vi.hoisted(() => ({
  rpcCalls: [] as { name: string; args: unknown }[],
  payload: {} as Record<string, unknown>,
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    rpc: (name: string, args: unknown) => {
      h.rpcCalls.push({ name, args })
      return Promise.resolve({ data: h.payload, error: null })
    },
  }),
}))

import { getHomePayload } from './api'

/**
 * OS-17: العيب الأصلي كان عشرات الطلبات المتكررة للوحة واحدة. الحمولة
 * الواحدة (home_payload، مهاجرة 0095) مع كاش الوعد ٥ ثوانٍ في getHomePayload
 * تخلي كل قراءات الشاشة تتشارك نداءً واحداً — والاختبار ده بيثبت الرقم.
 */
describe('home_payload — لوحة الرئيسية بنداء واحد (OS-17)', () => {
  it('عشر قراءات لنفس المدرس = نداء RPC واحد فقط', async () => {
    h.payload = { active_students_count: 7 }
    const results = await Promise.all([
      getHomePayload('t1', true),
      ...Array.from({ length: 9 }, () => getHomePayload('t1', false)),
    ])
    expect(h.rpcCalls).toHaveLength(1)
    expect(h.rpcCalls[0].name).toBe('home_payload')
    expect(h.rpcCalls[0].args).toEqual({
      p_teacher_id: 't1',
      p_today: expect.any(String),
    })
    expect(
      results.every(
        (p) => (p as unknown as { active_students_count: number }).active_students_count === 7,
      ),
    ).toBe(true)
  })
})
