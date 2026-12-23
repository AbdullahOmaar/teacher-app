/**
 * قص غلاف الصفحة الشخصية إلى المقاس الإلزامي ١١٦٨×١٧٦ (بند المالك:
 * «قص إجباري ١١٦٨×١٧٦»). القواعد:
 * - نسبة الأبعاد ثابتة: 1168/176 ≈ 6.6363
 * - القص من المنتصف دائماً، ولا يتعدّى حدود الصورة أبداً
 * - صورة أصغر من المقاس تُكبَّر لأقرب مقاس يحقّق النسبة، ويُعلَم الناتج
 *   بـ upscaled=true حتى يُسجَّل في السجل
 * - صورة بلا أبعاد صالحة = خطأ صريح، لا رفع لصورة هتبان مقطوعة
 */

export const COVER_WIDTH = 1168
export const COVER_HEIGHT = 176

/** نسبة الغلاف الإلزامية */
export const COVER_ASPECT = COVER_WIDTH / COVER_HEIGHT

export interface CoverCropPlan {
  /** أبعاد المصدر الأصلية */
  sourceWidth: number
  sourceHeight: number
  /** مستطيل القص داخل المصدر (أعداد صحيحة داخل الحدود) */
  cropX: number
  cropY: number
  cropWidth: number
  cropHeight: number
  /** مقاس الخروج الثابت */
  targetWidth: number
  targetHeight: number
  /** القص أصغر من المقاس المستهدف فاتكبّر */
  upscaled: boolean
}

function isPositiveInt(n: number): boolean {
  return Number.isFinite(n) && n > 0
}

/**
 * حساب مستطيل القص: أوسع مستطيل ممكن بنسبة الغلاف، في المنتصف.
 * القيم أعداد صحيحة ونتأكد إن cropX+width و cropY+height جوّه الصورة.
 */
export function planCoverCrop(sourceWidth: number, sourceHeight: number): CoverCropPlan {
  if (!isPositiveInt(sourceWidth) || !isPositiveInt(sourceHeight)) {
    throw new Error('cover-crop: invalid source size')
  }
  const sourceAspect = sourceWidth / sourceHeight
  let cropWidth: number
  let cropHeight: number
  if (sourceAspect > COVER_ASPECT) {
    // أعرض من اللازم: نأخذ بارتفاع المصدر كامل وعرض محسوب
    cropHeight = sourceHeight
    cropWidth = Math.max(1, Math.round(sourceHeight * COVER_ASPECT))
    if (cropWidth > sourceWidth) cropWidth = sourceWidth
  } else {
    // أطول من اللازم (أو مطابق): نأخذ بالعرض كامل وارتفاع محسوب
    cropWidth = sourceWidth
    cropHeight = Math.max(1, Math.round(sourceWidth / COVER_ASPECT))
    if (cropHeight > sourceHeight) cropHeight = sourceHeight
  }
  const cropX = Math.max(0, Math.floor((sourceWidth - cropWidth) / 2))
  const cropY = Math.max(0, Math.floor((sourceHeight - cropHeight) / 2))
  return {
    sourceWidth,
    sourceHeight,
    cropX,
    cropY,
    cropWidth,
    cropHeight,
    targetWidth: COVER_WIDTH,
    targetHeight: COVER_HEIGHT,
    upscaled: cropWidth < COVER_WIDTH,
  }
}

export interface CoverCropResult {
  /** الغلاف بعد القص — دائماً ١١٦٨×١٧٦ */
  blob: Blob
  plan: CoverCropPlan
}

type Drawable = HTMLImageElement | ImageBitmap

interface Decoded {
  source: Drawable
  width: number
  height: number
}

/** فك ترميز الصورة — createImageBitmap أولاً ثم <img> كبديل */
async function decodeImage(file: Blob): Promise<Decoded> {
  if (typeof createImageBitmap === 'function') {
    try {
      const bitmap = await createImageBitmap(file)
      return { source: bitmap, width: bitmap.width, height: bitmap.height }
    } catch {
      // نكمّل بالمسار البديل
    }
  }
  const url = URL.createObjectURL(file)
  try {
    const img = new Image()
    const loaded = new Promise<void>((resolve, reject) => {
      img.onload = () => resolve()
      img.onerror = () => reject(new Error('cover-crop: decode failed'))
    })
    img.src = url
    await loaded
    const width = img.naturalWidth || img.width
    const height = img.naturalHeight || img.height
    return { source: img, width, height }
  } finally {
    URL.revokeObjectURL(url)
  }
}

function encodeJpeg(canvas: HTMLCanvasElement): Promise<Blob> {
  return new Promise<Blob>((resolve, reject) => {
    if (typeof canvas.toBlob !== 'function') {
      reject(new Error('cover-crop: canvas.toBlob unavailable'))
      return
    }
    canvas.toBlob(
      (blob) => {
        if (blob) resolve(blob)
        else reject(new Error('cover-crop: encode failed'))
      },
      'image/jpeg',
      0.92,
    )
  })
}

/**
 * يقص الغلاف إلى ١١٦٨×١٧٦ بالضبط. أي فشل (فك ترميز، canvas، ترميز) يرمي
 * خطأ — المستدعي يحوّله لرسالة واضحة للمستخدم ولا يرفع صورة مقطوعة.
 */
export async function cropCoverImage(file: Blob): Promise<CoverCropResult> {
  const decoded = await decodeImage(file)
  try {
    const plan = planCoverCrop(decoded.width, decoded.height)
    const canvas = document.createElement('canvas')
    canvas.width = COVER_WIDTH
    canvas.height = COVER_HEIGHT
    const ctx = canvas.getContext('2d')
    if (!ctx) throw new Error('cover-crop: no 2d context')
    ctx.imageSmoothingEnabled = true
    ctx.imageSmoothingQuality = 'high'
    // خلفية بيضاء: PNG شفاف لو اتحوّل لـJPEG ميبقاش أسود
    ctx.fillStyle = '#ffffff'
    ctx.fillRect(0, 0, COVER_WIDTH, COVER_HEIGHT)
    ctx.drawImage(
      decoded.source,
      plan.cropX,
      plan.cropY,
      plan.cropWidth,
      plan.cropHeight,
      0,
      0,
      COVER_WIDTH,
      COVER_HEIGHT,
    )
    const blob = await encodeJpeg(canvas)
    return { blob, plan }
  } finally {
    const closable = decoded.source as ImageBitmap
    if (typeof closable.close === 'function') closable.close()
  }
}

/** اسم ملف الغلاف بعد القص — نفس الاسم بامتداد jpg */
export function coverFileName(originalName: string): string {
  const base = originalName.replace(/\.[^./\\]+$/, '')
  return `${base || 'cover'}.jpg`
}
