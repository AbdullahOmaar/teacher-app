import { describe, expect, it } from 'vitest'
import {
  RESERVED_HANDLES,
  emailLocalPart,
  isAvailableReason,
  isReservedHandle,
  isValidHandle,
  normalizeHandleInput,
  sanitizeHandleInput,
  slugifyHandleBase,
  suggestHandles,
} from './handle'

describe('isValidHandle — صيغة الاسم (مرآة قيد 0085)', () => {
  it('يقبل أسماء لاتينية بأرقام وشرطة سفلية ونقطة', () => {
    expect(isValidHandle('ahmed.math')).toBe(true)
    expect(isValidHandle('mr_ahmed2')).toBe(true)
    expect(isValidHandle('a1b')).toBe(true)
  })

  it('يرفض القصير والطويل', () => {
    expect(isValidHandle('ab')).toBe(false)
    expect(isValidHandle('a'.repeat(31))).toBe(false)
    expect(isValidHandle('a'.repeat(30))).toBe(true)
  })

  it('يرفض البداية/النهاية بنقطة أو شرطة سفلية', () => {
    expect(isValidHandle('.ahmed')).toBe(false)
    expect(isValidHandle('ahmed.')).toBe(false)
    expect(isValidHandle('_ahmed')).toBe(false)
    expect(isValidHandle('ahmed_')).toBe(false)
  })

  it('يرفض النقطتين المتتاليتين والحروف الكبيرة والشرطة والمسافات', () => {
    expect(isValidHandle('ah..med')).toBe(false)
    expect(isValidHandle('Ahmed')).toBe(false)
    expect(isValidHandle('ah-med')).toBe(false)
    expect(isValidHandle('ah med')).toBe(false)
    expect(isValidHandle('أحمد')).toBe(false)
  })
})

describe('normalizeHandleInput', () => {
  it('يقصّ ويحوّل لصغير', () => {
    expect(normalizeHandleInput('  Ahmed.Math ')).toBe('ahmed.math')
  })
})

describe('sanitizeHandleInput — تنقية حية أثناء الكتابة', () => {
  it('ينزع الشرطات والمسافات والحروف العربية ويبقي المسموح', () => {
    expect(sanitizeHandleInput('Ah-Med Math!')).toBe('ahmedmath')
    expect(sanitizeHandleInput('أحمد.math_2')).toBe('.math_2')
  })
})

describe('slugifyHandleBase — مرآة handle_slugify الخادمية', () => {
  it('يحوّل المسافات والرموز لشرطات سفلية ويضغط التكرارات', () => {
    expect(slugifyHandleBase('Ahmed Math!! 2024')).toBe('ahmed_math_2024')
    expect(slugifyHandleBase('a...b__c')).toBe('a.b_c')
  })

  it('يقصّ الأطراف من النقاط والشرطات', () => {
    expect(slugifyHandleBase('..ahmed..')).toBe('ahmed')
    expect(slugifyHandleBase('__ahmed__')).toBe('ahmed')
  })

  it('الاسم العربي الخالص يصير فارغاً (السقوط للبريد/الافتراضي)', () => {
    expect(slugifyHandleBase('أحمد محمد')).toBe('')
  })

  it('يحترم سقف 30 حرفاً بقصّ طرفي نظيف', () => {
    const out = slugifyHandleBase('a'.repeat(40))
    expect(out).toHaveLength(30)
    const dotted = slugifyHandleBase(`${'a'.repeat(29)}.bcdef`)
    expect(dotted.length).toBeLessThanOrEqual(30)
    expect(dotted.endsWith('.')).toBe(false)
  })
})

describe('suggestHandles — اقتراحات من البريد والاسم', () => {
  it('يبدأ بالجزء المحلي من البريد ثم لواحقه', () => {
    const out = suggestHandles('أحمد', 'ahmed.math@school.com')
    expect(out[0]).toBe('ahmed.math')
    expect(out).toContain('ahmed.math2')
  })

  it('يسقط للاسم اللاتيني عند غياب بريد صالح', () => {
    const out = suggestHandles('Sara Adel', '')
    expect(out[0]).toBe('sara_adel')
  })

  it('لا يقترح كلمة محجوزة أبداً — يقترح لاحقتها الرقمية', () => {
    const out = suggestHandles('', 'admin@school.com')
    expect(out).not.toContain('admin')
    expect(out[0]).toBe('admin2')
    expect(out.every((h) => !RESERVED_HANDLES.has(h))).toBe(true)
  })

  it('بلا أي مصدر: افتراضي غير محجوز (teacher محجوزة فيُقترح teacher2)', () => {
    const out = suggestHandles('أحمد', '')
    expect(out.length).toBeGreaterThan(0)
    expect(out.every((h) => isValidHandle(h) && !isReservedHandle(h))).toBe(true)
  })

  it('بلا تكرار وبحد أقصى 4', () => {
    const out = suggestHandles('omar', 'omar@x.com')
    expect(new Set(out).size).toBe(out.length)
    expect(out.length).toBeLessThanOrEqual(4)
  })
})

describe('emailLocalPart + isReservedHandle + isAvailableReason', () => {
  it('يستخرج الجزء المحلي', () => {
    expect(emailLocalPart('a.b@c.d')).toBe('a.b')
    expect(emailLocalPart('')).toBe('')
  })

  it('يكشف المحجوز بلا حساسية بعد التطبيع', () => {
    expect(isReservedHandle('admin')).toBe(true)
    expect(isReservedHandle('mister')).toBe(true)
    expect(isReservedHandle('ahmed')).toBe(false)
  })

  it('أسباب الإتاحة القابلة للأخذ: ok وown_current وown_released فقط', () => {
    expect(isAvailableReason('ok')).toBe(true)
    expect(isAvailableReason('own_current')).toBe(true)
    expect(isAvailableReason('own_released')).toBe(true)
    expect(isAvailableReason('taken')).toBe(false)
    expect(isAvailableReason('reserved')).toBe(false)
    expect(isAvailableReason('invalid')).toBe(false)
  })
})
