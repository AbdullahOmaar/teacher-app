import { beforeEach, describe, expect, it } from 'vitest'
import { clearPerfSamples, perfSamples, rowsOf, timed } from './perfTiming'

describe('timed — قياس زمن خفيف لنداءات RPC (OS-17)', () => {
  beforeEach(() => clearPerfSamples())

  it('يسجّل المدة وعدد الصفوف ويرجّع الناتج كما هو', async () => {
    const out = await timed('demo_rpc', async () => [1, 2, 3])
    expect(out).toEqual([1, 2, 3])
    const samples = perfSamples()
    expect(samples).toHaveLength(1)
    expect(samples[0].name).toBe('demo_rpc')
    expect(samples[0].rows).toBe(3)
    expect(samples[0].ms).toBeGreaterThanOrEqual(0)
  })

  it('الفشل يُسجَّل باسم مميّز ويُعاد رمي الخطأ نفسه', async () => {
    await expect(
      timed('boom', async () => {
        throw new Error('x')
      }),
    ).rejects.toThrow('x')
    const samples = perfSamples()
    expect(samples).toHaveLength(1)
    expect(samples[0].name).toBe('boom (failed)')
    expect(samples[0].rows).toBeNull()
  })

  it('rowsOf: مصفوفة بطولها، وكائن بعدد مفاتيحه، وغير القابل للعد null', () => {
    expect(rowsOf([1, 2])).toBe(2)
    expect(rowsOf({ a: 1, b: 2, c: 3 })).toBe(3)
    expect(rowsOf(null)).toBeNull()
    expect(rowsOf(7)).toBeNull()
  })

  it('السقف ٢٠٠ عينة يمنع التراكم بلا حد', async () => {
    for (let i = 0; i < 205; i += 1) await timed('n', async () => null)
    expect(perfSamples()).toHaveLength(200)
  })
})
