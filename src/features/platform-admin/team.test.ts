import { describe, expect, it } from 'vitest'
import {
  canRevokeAdmin,
  classifyGrantError,
  classifyRevokeError,
  parsePlatformAdminTeam,
} from './team'

// ============================================================================
// فريق أدمن المنصة (0120): تحويل حمولة platform_admin_team (صف مشوّه
// يُتخطى لا يكسر القائمة)، مرآة حارس الأدمن الأخير للعرض، وتصنيف
// أخطاء المنح/السحب الخادمية لرسائل مصممة — لا خطأ خام للمستخدم.
// ============================================================================

describe('parsePlatformAdminTeam', () => {
  it('يحوّل الصفوف السليمة إلى شكل العميل', () => {
    const out = parsePlatformAdminTeam([
      {
        user_id: 'u1',
        email: 'owner@example.com',
        granted_by: null,
        granted_by_email: null,
        note: 'بذرة',
        created_at: '2026-11-26T00:00:00Z',
        is_self: true,
      },
      {
        user_id: 'u2',
        email: 'second@example.com',
        granted_by: 'u1',
        granted_by_email: 'owner@example.com',
        note: null,
        created_at: '2026-11-28T00:00:00Z',
        is_self: false,
      },
    ])
    expect(out).toHaveLength(2)
    expect(out[0]).toEqual({
      userId: 'u1',
      email: 'owner@example.com',
      grantedBy: null,
      grantedByEmail: null,
      note: 'بذرة',
      createdAt: '2026-11-26T00:00:00Z',
      isSelf: true,
    })
    expect(out[1].grantedByEmail).toBe('owner@example.com')
    expect(out[1].note).toBeNull()
    expect(out[1].isSelf).toBe(false)
  })

  it('يتخطى الصفوف المشوّهة (بلا معرّف أو بريد) ولا يكسر القائمة', () => {
    const out = parsePlatformAdminTeam([
      { email: 'no-id@example.com' },
      { user_id: 'u3' },
      { user_id: '', email: 'empty@example.com' },
      null,
      'junk',
      {
        user_id: 'u4',
        email: 'ok@example.com',
        granted_by: 42,
        granted_by_email: '',
        note: '',
        created_at: 7,
        is_self: 'yes',
      },
    ])
    expect(out).toHaveLength(1)
    expect(out[0].userId).toBe('u4')
    expect(out[0].grantedBy).toBeNull()
    expect(out[0].note).toBeNull()
    expect(out[0].createdAt).toBe('')
    expect(out[0].isSelf).toBe(false)
  })

  it('حمولة غير مصفوفة ترجع قائمة فارغة', () => {
    expect(parsePlatformAdminTeam(null)).toEqual([])
    expect(parsePlatformAdminTeam({})).toEqual([])
    expect(parsePlatformAdminTeam('x')).toEqual([])
  })
})

describe('canRevokeAdmin', () => {
  it('الأدمن الأخير لا يُسحب أبداً (عدّ 1 أو 0)', () => {
    expect(canRevokeAdmin(1)).toBe(false)
    expect(canRevokeAdmin(0)).toBe(false)
  })

  it('بوجود أدمن آخر على الأقل السحب معروض', () => {
    expect(canRevokeAdmin(2)).toBe(true)
    expect(canRevokeAdmin(5)).toBe(true)
  })
})

describe('classifyGrantError', () => {
  it('يميز «أدمن أصلاً» و«لا حساب» عن العام', () => {
    expect(
      classifyGrantError(new Error('already a platform admin')),
    ).toBe('already-admin')
    expect(classifyGrantError(new Error('user not found'))).toBe('not-found')
    expect(classifyGrantError(new Error('not authorized'))).toBe('generic')
    expect(classifyGrantError(null)).toBe('generic')
    expect(classifyGrantError({})).toBe('generic')
  })
})

describe('classifyRevokeError', () => {
  it('حارس الأخير له تصنيفه الخاص', () => {
    expect(
      classifyRevokeError(
        new Error('cannot revoke the last platform admin'),
      ),
    ).toBe('last-admin')
    expect(classifyRevokeError(new Error('not a platform admin'))).toBe(
      'generic',
    )
    expect(classifyRevokeError(null)).toBe('generic')
  })
})
