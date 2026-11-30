import { beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import {
  profileImageStoragePath,
  removeUploadedProfileImage,
  uploadProfileImage,
  validateProfileImageFile,
} from './api'
import { updateOwnAvatarUrl } from '../auth/api'

// ============================================================================
// رفع صورتَي الملف (أمر المالك 2026-11-30 «بلاش اللينكات»): نفس قيود
// الشعار (JPG/PNG/WebP + ‏2MB) برسائل مصممة، الرفع على bucket
// ‏brand-logos القائم بمسار «<teacher_id>/<kind>.<ext>»، استبدال بامتداد
// مختلف ينظّف القديم، والروابط الخارجية القديمة لا تُمس أبداً (توافق
// خلفي). وحفظ الأفاتار الفوري بنفس حارس MR-D52.
// ============================================================================

const PUBLIC_BASE = 'https://proj.example/storage/v1/object/public/brand-logos'

const h = vi.hoisted(() => ({
  uploadCalls: [] as { bucket: string; path: string; contentType?: string }[],
  removeCalls: [] as string[][],
  updateCalls: [] as { table: string; patch: unknown }[],
  uploadError: null as { message: string } | null,
  updateError: null as { message: string; code?: string } | null,
}))

vi.mock('../../lib/supabase', () => ({
  isSupabaseConfigured: true,
  supabase: null,
  authSettingsTarget: () => null,
  db: () => ({
    storage: {
      from: (bucket: string) => ({
        upload: (path: string, _file: File, opts?: { contentType?: string }) => {
          h.uploadCalls.push({ bucket, path, contentType: opts?.contentType })
          return Promise.resolve({ data: {}, error: h.uploadError })
        },
        remove: (paths: string[]) => {
          h.removeCalls.push(paths)
          return Promise.resolve({ data: [], error: null })
        },
        getPublicUrl: (path: string) => ({
          data: { publicUrl: `${PUBLIC_BASE}/${path}` },
        }),
      }),
    },
    from: (table: string) => ({
      update: (patch: unknown) => {
        h.updateCalls.push({ table, patch })
        return { eq: () => Promise.resolve({ error: h.updateError }) }
      },
    }),
  }),
}))

function pngFile(name = 'photo.png'): File {
  return new File(['x'], name, { type: 'image/png' })
}

beforeEach(() => {
  h.uploadCalls = []
  h.removeCalls = []
  h.updateCalls = []
  h.uploadError = null
  h.updateError = null
})

describe('validateProfileImageFile — نفس قيود الشعار', () => {
  it('يقبل JPG/PNG/WebP حتى 2 ميجا بالضبط', () => {
    expect(validateProfileImageFile({ type: 'image/jpeg', size: 10 })).toBeNull()
    expect(validateProfileImageFile({ type: 'image/png', size: 2 * 1024 * 1024 })).toBeNull()
    expect(validateProfileImageFile({ type: 'image/webp', size: 100 })).toBeNull()
  })

  it('يرفض صيغاً أخرى برسالة الصيغة المصممة', () => {
    expect(validateProfileImageFile({ type: 'image/gif', size: 10 })).toBe(
      t('profile.imgFormatInvalid'),
    )
    expect(validateProfileImageFile({ type: 'application/pdf', size: 10 })).toBe(
      t('profile.imgFormatInvalid'),
    )
  })

  it('يرفض الأكبر من 2 ميجا برسالة الحجم المصممة', () => {
    expect(validateProfileImageFile({ type: 'image/png', size: 2 * 1024 * 1024 + 1 })).toBe(
      t('profile.imgTooLarge'),
    )
  })
})

describe('profileImageStoragePath', () => {
  it('يستخرج المسار من رابطنا العام', () => {
    expect(profileImageStoragePath(`${PUBLIC_BASE}/t-1/avatar.jpg`)).toBe('t-1/avatar.jpg')
    expect(profileImageStoragePath(`${PUBLIC_BASE}/t-1/cover.webp?v=3`)).toBe('t-1/cover.webp')
  })

  it('رابط خارجي قديم ← null (لا حذف من التخزين أبداً)', () => {
    expect(profileImageStoragePath('https://example.com/old.jpg')).toBeNull()
    expect(profileImageStoragePath(null)).toBeNull()
    expect(profileImageStoragePath('')).toBeNull()
  })
})

describe('uploadProfileImage', () => {
  it('يرفع على brand-logos بمسار المدرّس/النوع ويعيد الرابط العام', async () => {
    const url = await uploadProfileImage('t-1', 'avatar', pngFile(), null)
    expect(h.uploadCalls).toEqual([
      { bucket: 'brand-logos', path: 't-1/avatar.png', contentType: 'image/png' },
    ])
    expect(url).toBe(`${PUBLIC_BASE}/t-1/avatar.png`)
    expect(h.removeCalls).toEqual([])
  })

  it('استبدال الغلاف بامتداد مختلف يحذف الملف القديم عندنا', async () => {
    const webp = new File(['x'], 'c.webp', { type: 'image/webp' })
    const url = await uploadProfileImage('t-1', 'cover', webp, `${PUBLIC_BASE}/t-1/cover.jpg`)
    expect(url).toBe(`${PUBLIC_BASE}/t-1/cover.webp`)
    expect(h.removeCalls).toEqual([['t-1/cover.jpg']])
  })

  it('نفس الامتداد أو رابط خارجي قديم ← لا حذف', async () => {
    await uploadProfileImage('t-1', 'avatar', pngFile(), `${PUBLIC_BASE}/t-1/avatar.png`)
    await uploadProfileImage('t-1', 'avatar', pngFile(), 'https://example.com/old.png')
    expect(h.removeCalls).toEqual([])
  })

  it('صيغة مرفوضة ← رسالة مصممة قبل أي نداء تخزين', async () => {
    const gif = new File(['x'], 'a.gif', { type: 'image/gif' })
    await expect(uploadProfileImage('t-1', 'avatar', gif, null)).rejects.toThrow(
      t('profile.imgFormatInvalid'),
    )
    expect(h.uploadCalls).toEqual([])
  })

  it('فشل التخزين ← رسالة الرفع المصممة (لا خطأ خام)', async () => {
    h.uploadError = { message: 'raw storage boom' }
    await expect(uploadProfileImage('t-1', 'avatar', pngFile(), null)).rejects.toThrow(
      t('profile.imgUploadFailed'),
    )
  })
})

describe('removeUploadedProfileImage', () => {
  it('يحذف ملفنا فقط — والرابط الخارجي لا يُمس', async () => {
    await removeUploadedProfileImage(`${PUBLIC_BASE}/t-1/avatar.png`)
    await removeUploadedProfileImage('https://example.com/old.png')
    await removeUploadedProfileImage(null)
    expect(h.removeCalls).toEqual([['t-1/avatar.png']])
  })
})

describe('updateOwnAvatarUrl — الحفظ الفوري بحارس MR-D52', () => {
  it('يحفظ الرابط الآمن في teachers.avatar_url', async () => {
    await updateOwnAvatarUrl('t-1', `${PUBLIC_BASE}/t-1/avatar.png`)
    expect(h.updateCalls).toEqual([
      { table: 'teachers', patch: { avatar_url: `${PUBLIC_BASE}/t-1/avatar.png` } },
    ])
  })

  it('الإزالة (null) مسموحة وتحفظ null', async () => {
    await updateOwnAvatarUrl('t-1', null)
    expect(h.updateCalls).toEqual([{ table: 'teachers', patch: { avatar_url: null } }])
  })

  it('رابط غير آمن يُرفض برسالة مصممة قبل أي كتابة', async () => {
    await expect(updateOwnAvatarUrl('t-1', 'javascript:alert(1)')).rejects.toThrow(
      t('profile.errUrlInvalid'),
    )
    expect(h.updateCalls).toEqual([])
  })
})
