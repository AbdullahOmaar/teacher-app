import { describe, expect, it } from 'vitest'
import { isSafeImageUrl, safeImageUrl } from './imageUrl'

// روابط الصور المُدخلة من المدرّس (MR-D52): http/https فقط، بلا مخططات
// خطرة ولا روابط نسبية — فلا يُحفظ رابط غير آمن ولا يُعرض أبداً.
describe('isSafeImageUrl', () => {
  it('يقبل رابط https كاملاً بنطاق حقيقي', () => {
    expect(isSafeImageUrl('https://example.com/avatar.png')).toBe(true)
    expect(isSafeImageUrl('https://cdn.example.com/a/b.jpg?x=1#y')).toBe(true)
  })

  it('يقبل رابط http كاملاً (نفس قاعدة الروابط الخارجية القائمة)', () => {
    expect(isSafeImageUrl('http://example.com/avatar.png')).toBe(true)
  })

  it('يقبل المخطط بأحرف كبيرة ويقلّم الفراغات الطرفية', () => {
    expect(isSafeImageUrl('HTTPS://EXAMPLE.COM/a.png')).toBe(true)
    expect(isSafeImageUrl('  https://example.com/a.png  ')).toBe(true)
  })

  it('يرفض مخطط javascript: (عيب MR-D52)', () => {
    expect(isSafeImageUrl('javascript:alert(1)')).toBe(false)
    expect(isSafeImageUrl('JaVaScRiPt:alert(1)')).toBe(false)
    expect(isSafeImageUrl('javascript:alert(1) ')).toBe(false)
  })

  it('يرفض مخططات data: وvbscript: وfile:', () => {
    expect(isSafeImageUrl('data:image/png;base64,AAAA')).toBe(false)
    expect(isSafeImageUrl('vbscript:msgbox(1)')).toBe(false)
    expect(isSafeImageUrl('file:///etc/passwd')).toBe(false)
  })

  it('يرفض الروابط النسبية ونسبية-المخطط', () => {
    expect(isSafeImageUrl('/avatars/a.png')).toBe(false)
    expect(isSafeImageUrl('avatars/a.png')).toBe(false)
    expect(isSafeImageUrl('//example.com/a.png')).toBe(false)
  })

  it('يرفض القيم الفارغة والغائبة والمضيف بلا نقطة', () => {
    expect(isSafeImageUrl('')).toBe(false)
    expect(isSafeImageUrl('   ')).toBe(false)
    expect(isSafeImageUrl(null)).toBe(false)
    expect(isSafeImageUrl(undefined)).toBe(false)
    expect(isSafeImageUrl(123)).toBe(false)
    expect(isSafeImageUrl('https://localhost/x')).toBe(false)
    expect(isSafeImageUrl('https://example')).toBe(false)
  })

  it('يرفض الروابط الطويلة جداً أو ذات الفراغات الداخلية', () => {
    expect(isSafeImageUrl(`https://example.com/${'a'.repeat(1000)}`)).toBe(false)
    expect(isSafeImageUrl('https://exa mple.com/a.png')).toBe(false)
    expect(isSafeImageUrl('ftp://example.com/a.png')).toBe(false)
  })
})

describe('safeImageUrl', () => {
  it('يرجع الرابط المقلّم عندما يكون آمناً', () => {
    expect(safeImageUrl('  https://example.com/a.png ')).toBe('https://example.com/a.png')
  })

  it('يرجع null لأي قيمة غير آمنة أو غائبة', () => {
    expect(safeImageUrl('javascript:alert(1)')).toBeNull()
    expect(safeImageUrl('data:image/png;base64,AAAA')).toBeNull()
    expect(safeImageUrl('')).toBeNull()
    expect(safeImageUrl(null)).toBeNull()
    expect(safeImageUrl(undefined)).toBeNull()
  })
})
