import { db } from '../../lib/supabase'
import { t } from '../../i18n'
import { isMissingRpcFunction } from '../auth/api'
import type { FeedbackKind, FeedbackStatus } from '../../types/database'

/**
 * ملاحظات المدرسين في لوحة أدمن المنصة (0156).
 *
 * قبل 0156 كان فورم «ملاحظاتك لفريق مستر» يكتب في teacher_feedback
 * (0052) بلا أي شاشة أدمن وبلا سياسة قراءة للأدمن — فكانت الملاحظات
 * تُحفظ في مكان لا يقرؤه أحد. هنا تُقرأ القائمة من RPC محروسة بـ
 * is_platform_admin، والاسم يأتي من السيرفر لأن RLS على teachers للمالك
 * وحده. غياب الدوال = المهاجرة غير مطبّقة → null فتظهر «قريباً»
 * المصممة، لا خطأ خام.
 */

export interface AdminFeedbackRow {
  id: string
  teacherId: string
  teacherName: string | null
  kind: FeedbackKind
  body: string
  status: FeedbackStatus
  createdAt: string
  updatedAt: string
}

export const FEEDBACK_STATUSES: FeedbackStatus[] = ['new', 'read', 'closed']

export const FEEDBACK_KINDS: FeedbackKind[] = [
  'suggestion',
  'problem',
  'praise',
  'other',
]

/** اسم عرض النوع — مفاتيح i18n حرفية في كل فرع */
export function feedbackKindLabel(kind: FeedbackKind): string {
  switch (kind) {
    case 'suggestion':
      return t('platformAdmin.feedbackKindSuggestion')
    case 'problem':
      return t('platformAdmin.feedbackKindProblem')
    case 'praise':
      return t('platformAdmin.feedbackKindPraise')
    default:
      return t('platformAdmin.feedbackKindOther')
  }
}

/** اسم عرض الحالة — مفاتيح i18n حرفية في كل فرع */
export function feedbackStatusLabel(status: FeedbackStatus): string {
  switch (status) {
    case 'new':
      return t('platformAdmin.feedbackStatusNew')
    case 'read':
      return t('platformAdmin.feedbackStatusRead')
    default:
      return t('platformAdmin.feedbackStatusClosed')
  }
}

function asKind(value: unknown): FeedbackKind {
  return value === 'problem' || value === 'praise' || value === 'other'
    ? value
    : 'suggestion'
}

function asStatus(value: unknown): FeedbackStatus {
  return value === 'read' || value === 'closed' ? value : 'new'
}

function asText(value: unknown): string {
  return typeof value === 'string' ? value : ''
}

export function parseAdminFeedbackRow(row: unknown): AdminFeedbackRow | null {
  const r = (row ?? {}) as Record<string, unknown>
  if (typeof r.id !== 'string' || r.id === '') return null
  return {
    id: r.id,
    teacherId: typeof r.teacher_id === 'string' ? r.teacher_id : '',
    teacherName:
      typeof r.teacher_name === 'string' ? r.teacher_name : null,
    kind: asKind(r.kind),
    body: asText(r.body),
    status: asStatus(r.status),
    createdAt: asText(r.created_at),
    updatedAt: asText(r.updated_at),
  }
}

export function parseAdminFeedback(data: unknown): AdminFeedbackRow[] {
  if (!Array.isArray(data)) return []
  const out: AdminFeedbackRow[] = []
  for (const row of data) {
    const parsed = parseAdminFeedbackRow(row)
    if (parsed) out.push(parsed)
  }
  return out
}

/** قائمة ملاحظات المدرسين للأدمن — null عند غياب الدالة (0156 غير مطبّقة) */
export async function fetchAdminFeedback(
  status: FeedbackStatus | null,
): Promise<AdminFeedbackRow[] | null> {
  const { data, error } = await db().rpc('platform_teacher_feedback', {
    p_status: status,
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseAdminFeedback(data)
}

/** تغيير حالة ملاحظة (مقروء/مغلق) — موثّق في سجل التدقيق خادمياً */
export async function setTeacherFeedbackStatus(
  id: string,
  status: FeedbackStatus,
): Promise<void> {
  const { error } = await db().rpc('platform_set_teacher_feedback_status', {
    p_id: id,
    p_status: status,
  })
  if (error) throw error
}
