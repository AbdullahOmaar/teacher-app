import { describe, expect, it } from 'vitest'
import { isPdfUrl, linkPreviewParts } from './contentMedia'

// مساعدات المحتوى الغني (بند مالك 2026-12-01 15:31): كشف الـPDF
// ومعاينة الروابط العامة لأجسام الكروت.

describe('isPdfUrl', () => {
  it('روابط PDF مباشرة وباستعلامات وبأحرف كبيرة', () => {
    expect(isPdfUrl('https://example.com/book.pdf')).toBe(true)
    expect(isPdfUrl('https://example.com/BOOK.PDF')).toBe(true)
    expect(isPdfUrl('https://cdn.example.com/f.pdf?token=abc')).toBe(true)
    expect(
      isPdfUrl('https://qkwdyqocazwhojpyifbv.supabase.co/storage/v1/object/public/teacher-content/t/books/b.pdf'),
    ).toBe(true)
  })

  it('غير الـPDF والفاسد', () => {
    expect(isPdfUrl('https://example.com/course')).toBe(false)
    expect(isPdfUrl('https://example.com/pdf-guide')).toBe(false)
    expect(isPdfUrl('https://www.youtube.com/watch?v=dQw4w9WgXcQ')).toBe(false)
    expect(isPdfUrl('مش رابط')).toBe(false)
    expect(isPdfUrl('')).toBe(false)
    expect(isPdfUrl(null)).toBe(false)
  })
})

describe('linkPreviewParts', () => {
  it('النطاق من غير www + أيقونة من الأصل', () => {
    expect(linkPreviewParts('https://www.example.com/course')).toEqual({
      host: 'example.com',
      faviconUrl: 'https://www.example.com/favicon.ico',
    })
    expect(linkPreviewParts('https://drive.google.com/file/1'))?.toEqual({
      host: 'drive.google.com',
      faviconUrl: 'https://drive.google.com/favicon.ico',
    })
  })

  it('غير الويب والفاسد يرجع null', () => {
    expect(linkPreviewParts('javascript:alert(1)')).toBeNull()
    expect(linkPreviewParts('مش رابط')).toBeNull()
    expect(linkPreviewParts(null)).toBeNull()
  })
})
