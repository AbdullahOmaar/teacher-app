import { describe, expect, it } from 'vitest'
import {
  COVER_ASPECT,
  COVER_HEIGHT,
  COVER_WIDTH,
  coverFileName,
  planCoverCrop,
} from './coverCrop'

describe('planCoverCrop — قص غلاف ١١٦٨×١٧٦', () => {
  it('صورة بالمقاس بالظبط: بلا قص وبلا تكبير', () => {
    const plan = planCoverCrop(COVER_WIDTH, COVER_HEIGHT)
    expect(plan).toMatchObject({
      cropX: 0,
      cropY: 0,
      cropWidth: COVER_WIDTH,
      cropHeight: COVER_HEIGHT,
      targetWidth: COVER_WIDTH,
      targetHeight: COVER_HEIGHT,
      upscaled: false,
    })
  })

  it('صورة أعرض من نسبة الغلاف: قص بالعرض من المنتصف وارتفاع كامل', () => {
    const plan = planCoverCrop(4000, 300)
    expect(plan.cropHeight).toBe(300)
    expect(plan.cropWidth).toBe(Math.round(300 * COVER_ASPECT))
    expect(plan.cropX).toBe(Math.floor((4000 - plan.cropWidth) / 2))
    expect(plan.cropY).toBe(0)
    expect(plan.upscaled).toBe(false)
  })

  it('صورة أطول من نسبة الغلاف: قص بالارتفاع من المنتصف وعرض كامل', () => {
    const plan = planCoverCrop(2000, 500)
    expect(plan.cropWidth).toBe(2000)
    expect(plan.cropHeight).toBe(Math.round(2000 / COVER_ASPECT))
    expect(plan.cropX).toBe(0)
    expect(plan.cropY).toBe(Math.floor((500 - plan.cropHeight) / 2))
    expect(plan.upscaled).toBe(false)
  })

  it('صورة أصغر من المقاس: بتتكبّر ويتسجّل upscale', () => {
    const plan = planCoverCrop(500, 500)
    expect(plan.cropWidth).toBe(500)
    expect(plan.upscaled).toBe(true)
    const tiny = planCoverCrop(100, 40)
    expect(tiny.cropWidth).toBe(100)
    expect(tiny.upscaled).toBe(true)
  })

  it('أبعاد غير صالحة: خطأ صريح بدل قص وهمي', () => {
    expect(() => planCoverCrop(0, 100)).toThrow()
    expect(() => planCoverCrop(100, 0)).toThrow()
    expect(() => planCoverCrop(Number.NaN, 100)).toThrow()
    expect(() => planCoverCrop(-3, -3)).toThrow()
  })

  it('مستطيل القص دايمًا داخل حدود الصورة وأعداد صحيحة', () => {
    const sizes: Array<[number, number]> = [
      [1168, 176],
      [4000, 300],
      [2000, 500],
      [500, 500],
      [100, 40],
      [1171, 179],
      [1, 1],
      [3001, 1901],
    ]
    for (const [w, h] of sizes) {
      const plan = planCoverCrop(w, h)
      for (const v of [plan.cropX, plan.cropY, plan.cropWidth, plan.cropHeight]) {
        expect(Number.isInteger(v)).toBe(true)
        expect(v).toBeGreaterThanOrEqual(0)
      }
      expect(plan.cropWidth).toBeLessThanOrEqual(w)
      expect(plan.cropHeight).toBeLessThanOrEqual(h)
      expect(plan.cropX + plan.cropWidth).toBeLessThanOrEqual(w)
      expect(plan.cropY + plan.cropHeight).toBeLessThanOrEqual(h)
      // النسبة محفوظة داخل حدود التقريب لعدد صحيح (الصور الميكروسكوبية
      // بتقع على ١ بكسل للارتفاع، ونسبتها النهائية بتتحقق على الكانفس)
      if (plan.cropHeight >= 4) {
        const ratio = plan.cropWidth / plan.cropHeight
        expect(Math.abs(ratio - COVER_ASPECT)).toBeLessThan(0.1)
      }
    }
  })
})

describe('coverFileName', () => {
  it('يبدّل الامتداد لـjpg ويحفظ الاسم', () => {
    expect(coverFileName('cover.png')).toBe('cover.jpg')
    expect(coverFileName('صورة الغلاف.jpeg')).toBe('صورة الغلاف.jpg')
    expect(coverFileName('noext')).toBe('noext.jpg')
  })
})
