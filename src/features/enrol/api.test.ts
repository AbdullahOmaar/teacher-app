import { describe, expect, it, vi } from 'vitest'
import {
  buildCentreLink,
  buildEnrolLink,
  buildGroupEnrolLink,
  generateEnrolmentLink,
} from './api'

describe('buildEnrolLink / buildCentreLink (مهمة 12 — ج10-4)', () => {
  it('يبني رابط الحجز بترميز الرمز', () => {
    expect(buildEnrolLink('https://app.example', 'tok en/1')).toBe(
      'https://app.example/book?t=tok%20en%2F1',
    )
  })

  it('يشتق رابط صفحة السنتر من رابط الحجز بنفس الرمز', () => {
    expect(buildCentreLink('https://app.example/book?t=abc123')).toBe(
      'https://app.example/centre?t=abc123',
    )
  })

  it('يحافظ على بقية الاستعلام كما هو', () => {
    expect(buildCentreLink('https://app.example/book?t=x&utm=fb')).toBe(
      'https://app.example/centre?t=x&utm=fb',
    )
  })

  it('يرفض رابطاً ليس رابط حجز', () => {
    expect(buildCentreLink('https://app.example/portal?t=abc')).toBeNull()
    expect(buildCentreLink('https://app.example/bookish?t=abc')).toBeNull()
  })

  it('يرفض نصاً ليس رابطاً', () => {
    expect(buildCentreLink('مش رابط')).toBeNull()
    expect(buildCentreLink('')).toBeNull()
  })

  it('يبني رابط مجموعة مخصصاً بنفس الرمز + معرّف المجموعة (بند المالك 29)', () => {
    expect(buildGroupEnrolLink('https://app.example', 'tok123', 'grp-9')).toBe(
      'https://app.example/book?t=tok123&g=grp-9',
    )
  })
})

// ===========================================================================
// توليد/تجديد رابط الحجز (0111 — بند المالك 27، تأكيد المالك 2026-12-03):
// الكتابة الوحيدة لإنشاء الرابط لازم تحفظ الرمز الخام في ‏token_plain
// جنب بصمته، عشان الرابط يفضل ظاهراً وقابلاً للنسخ/المشاركة في أي وقت
// من الإعدادات وبطاقة المجموعة — لا «ظهر مرة واحدة وضاع».
// ===========================================================================

const upsertCapture = vi.hoisted(() => ({
  rows: [] as { row: unknown; opts: unknown }[],
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    from: () => ({
      upsert: (row: unknown, opts: unknown) => {
        upsertCapture.rows.push({ row, opts })
        return Promise.resolve({ error: null })
      },
    }),
  }),
}))

vi.mock('../portal/api', () => ({
  generateRawToken: () => 'raw-token-for-test',
  sha256Hex: async (s: string) => `sha256:${s}`,
}))

describe('generateEnrolmentLink — الإنشاء يحفظ الرمز الخام للعرض الدائم (0111)', () => {
  it('الـupsert يحمل token_plain الخام + بصمته، والمُرجَع هو الرابط الكامل', async () => {
    upsertCapture.rows.length = 0
    const url = await generateEnrolmentLink('teacher-1')
    expect(url).toBe(buildEnrolLink(window.location.origin, 'raw-token-for-test'))
    expect(upsertCapture.rows).toHaveLength(1)
    const { row, opts } = upsertCapture.rows[0] as {
      row: Record<string, unknown>
      opts: Record<string, unknown>
    }
    expect(row.teacher_id).toBe('teacher-1')
    expect(row.token_plain).toBe('raw-token-for-test')
    expect(row.token_hash).toBe('sha256:raw-token-for-test')
    expect(row.enabled).toBe(true)
    expect(opts).toEqual({ onConflict: 'teacher_id' })
  })
})
