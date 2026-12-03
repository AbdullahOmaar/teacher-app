import { db } from '../../lib/supabase'
import { isMissingRpcFunction } from '../auth/api'

// ---------------------------------------------------------------------------
// فريق أدمن المنصة (0120 — فجوة الجرد #6): منح/سحب صفة الأدمن من
// اللوحة عبر RPCs موثّقة، بدل إدراج service role / SQL اليدوي وحده.
// • القائمة من platform_admin_team() وحدها: الجدول بلا أي سياسة
//   عميل (0055) فلا قراءة مباشرة له من المتصفح إطلاقاً، والبريد
//   يُحلّ داخل الدالة لا في العميل.
// • كل نداء يتحمّل غياب 0120 قبل تطبيقها (يرجع null → الصفحة تعرض
//   «قريباً» المصممة)؛ أي خطأ آخر يصعد كحالة خطأ مصممة — لا خطأ خام.
// • حارس الأدمن الأخير خادمي (العدّ ≤ 1 ⇒ رفض دائم، ويشمل سحب
//   الأخير لنفسه)؛ دالة canRevokeAdmin هنا مرآة عرض فقط حتى لا
//   تعرض الواجهة زراً محكوماً بالرفض — الحسم للخادم دائماً.
// ---------------------------------------------------------------------------

/** عضو فريق الأدمن كما يرجع من platform_admin_team() */
export interface PlatformAdminMember {
  userId: string
  email: string
  grantedBy: string | null
  grantedByEmail: string | null
  note: string | null
  createdAt: string
  isSelf: boolean
}

function asText(value: unknown): string | null {
  return typeof value === 'string' && value !== '' ? value : null
}

/**
 * تحويل حمولة platform_admin_team الخام (مصفوفة jsonb) إلى شكل
 * العميل — صف بلا user_id أو بريد يُتخطى، وأي قيمة مشوّهة تسقط
 * لقيمة آمنة بدل كسر القائمة كلها.
 */
export function parsePlatformAdminTeam(data: unknown): PlatformAdminMember[] {
  if (!Array.isArray(data)) return []
  const out: PlatformAdminMember[] = []
  for (const item of data) {
    if (typeof item !== 'object' || item === null) continue
    const row = item as Record<string, unknown>
    if (typeof row.user_id !== 'string' || row.user_id === '') continue
    if (typeof row.email !== 'string' || row.email === '') continue
    out.push({
      userId: row.user_id,
      email: row.email,
      grantedBy: asText(row.granted_by),
      grantedByEmail: asText(row.granted_by_email),
      note: asText(row.note),
      createdAt: typeof row.created_at === 'string' ? row.created_at : '',
      isSelf: row.is_self === true,
    })
  }
  return out
}

/**
 * هل يمكن سحب هذا العضو؟ مرآة عرض لحارس الخادم: العدّ الكلي ≤ 1
 * ⇒ لا سحب لأحد (الأخير لا يُسحب أبداً — ومنه سحب النفس عندما تكون
 * الأخير). الخادم يعيد الفحص داخل المعاملة فلا سباق يكسر الحارس.
 */
export function canRevokeAdmin(totalAdmins: number): boolean {
  return totalAdmins > 1
}

/** تصنيف خطأ المنح لرسالة مصممة — أي خطأ آخر يبقى عاماً */
export type GrantAdminErrorKind = 'not-found' | 'already-admin' | 'generic'

export function classifyGrantError(error: {
  message?: string
} | null): GrantAdminErrorKind {
  const message = error?.message ?? ''
  if (message.includes('already a platform admin')) return 'already-admin'
  if (message.includes('user not found')) return 'not-found'
  return 'generic'
}

/** تصنيف خطأ السحب لرسالة مصممة — حارس الأخير له رسالته الخاصة */
export type RevokeAdminErrorKind = 'last-admin' | 'generic'

export function classifyRevokeError(error: {
  message?: string
} | null): RevokeAdminErrorKind {
  const message = error?.message ?? ''
  if (message.includes('cannot revoke the last platform admin')) {
    return 'last-admin'
  }
  return 'generic'
}

/** قائمة فريق الأدمن — null عند غياب 0120 (صفحة «قريباً») */
export async function fetchPlatformAdminTeam(): Promise<
  PlatformAdminMember[] | null
> {
  const { data, error } = await db().rpc('platform_admin_team')
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parsePlatformAdminTeam(data)
}

/**
 * منح صفة أدمن لحساب قائم (بالبريد أو المعرّف) — موثّق خادمياً
 * بسطر admin_granted. يرجع معرّف الحساب الممنوح؛ الأخطاء تصعد
 * خاماً للتصنيف في الواجهة (classifyGrantError) — لا ابتلاع هنا.
 */
export async function grantPlatformAdmin(input: {
  emailOrUserId: string
  note: string
}): Promise<string> {
  const { data, error } = await db().rpc('platform_admin_grant', {
    p_email_or_user_id: input.emailOrUserId.trim(),
    p_note: input.note.trim() === '' ? null : input.note.trim(),
  })
  if (error) throw error
  return data as string
}

/**
 * سحب صفة أدمن — موثّق خادمياً بسطر admin_revoked، وحارس الأخير
 * يرفض خادمياً قبل أي حذف. الأخطاء تصعد للتصنيف في الواجهة.
 */
export async function revokePlatformAdmin(userId: string): Promise<string> {
  const { data, error } = await db().rpc('platform_admin_revoke', {
    p_user_id: userId,
  })
  if (error) throw error
  return data as string
}
