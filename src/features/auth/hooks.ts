import { useEffect, useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { INVALIDATION_SETS, invalidatePrefixes, useInvalidatePrefixes } from '../../lib/invalidate'
import {
  cancelTeamInvite,
  createCentre,
  fetchTeamDirectory,
  fetchTeamMembers,
  googleProviderEnabled,
  phoneProviderEnabled,
  inviteAssistant,
  inviteAssistantByEmail,
  reactivateTeamMember,
  removeTeamMember,
  suspendTeamMember,
  updateMemberPermissions,
  updateOwnTeacherProfile,
} from './api'

export const TEAM_KEY = 'team'

/** حالات بوابة الدخول بجوجل كما تراها الواجهة */
export type GoogleGateState = 'checking' | 'enabled' | 'unavailable'

/**
 * بوابة الدخول بجوجل للواجهة (إصلاح العيب الحي 2026-11-28): تستهلك
 * فحص الإعداد المخزّن من api — «جارٍ الفحص» حتى يحسم، ثم «متاح»
 * أو «غير متاح». الزر يبقى معطّلاً ما لم تُثبت الإتاحة من إعداد
 * المشروع نفسه، فلا ينطلق أي تحويل نحو صفحة خطأ خام أبداً.
 */
export function useGoogleProviderGate(): GoogleGateState {
  const [state, setState] = useState<GoogleGateState>('checking')
  useEffect(() => {
    let cancelled = false
    void googleProviderEnabled().then((enabled) => {
      if (!cancelled) setState(enabled ? 'enabled' : 'unavailable')
    })
    return () => {
      cancelled = true
    }
  }, [])
  return state
}

/** حالات بوابة الدخول بالهاتف (SMS) كما تراها الواجهة */
export type PhoneGateState = 'checking' | 'enabled' | 'unavailable'

/**
 * بوابة مصادقة الهاتف للواجهة (بند المالك 10 — نمط بوابة جوجل):
 * تستهلك فحص الإعداد المخزّن من api — «جارٍ الفحص» حتى يحسم،
 * ثم «متاح» أو «غير متاح». عند «غير متاح» يعرض مكوّن الهاتف
 * الحالة المصممة (errPhoneSignInNotEnabled) بدل النموذج، فلا
 * يصل المستخدم لخطأ خام من مشروع لم يُفعَّل فيه المزوّد بعد.
 */
export function usePhoneProviderGate(): PhoneGateState {
  const [state, setState] = useState<PhoneGateState>('checking')
  useEffect(() => {
    let cancelled = false
    void phoneProviderEnabled().then((enabled) => {
      if (!cancelled) setState(enabled ? 'enabled' : 'unavailable')
    })
    return () => {
      cancelled = true
    }
  }, [])
  return state
}


export function useTeamMembers(teacherId: string | undefined, enabled: boolean) {
  return useQuery({
    queryKey: [TEAM_KEY, 'members', teacherId],
    enabled: Boolean(teacherId) && enabled,
    queryFn: () => fetchTeamMembers(teacherId!),
  })
}

export function useTeamDirectory(teacherId: string | undefined, enabled: boolean) {
  return useQuery({
    queryKey: [TEAM_KEY, 'directory', teacherId],
    enabled: Boolean(teacherId) && enabled,
    queryFn: () => fetchTeamDirectory(teacherId!),
  })
}

function useInvalidateTeam() {
  return useInvalidatePrefixes(INVALIDATION_SETS.authTeam)
}

export function useInviteAssistant(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: ({
      assistantUserId,
      permissions,
    }: {
      assistantUserId: string
      permissions: Record<string, boolean>
    }) => inviteAssistant(teacherId, assistantUserId, permissions),
    onSuccess: invalidate,
  })
}

export function useInviteAssistantByEmail(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: ({
      email,
      permissions,
    }: {
      email: string
      permissions: Record<string, boolean>
    }) => inviteAssistantByEmail(teacherId, email, permissions),
    onSuccess: invalidate,
  })
}

export function useCancelTeamInvite(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: (inviteId: string) => cancelTeamInvite(teacherId, inviteId),
    onSuccess: invalidate,
  })
}

export function useUpdateMemberPermissions(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: ({
      memberId,
      permissions,
    }: {
      memberId: string
      permissions: Record<string, boolean>
    }) => updateMemberPermissions(teacherId, memberId, permissions),
    onSuccess: invalidate,
  })
}

export function useRemoveTeamMember(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: (memberId: string) => removeTeamMember(teacherId, memberId),
    onSuccess: invalidate,
  })
}

/** إيقاف عضو فعّال (T21 — 3A-896): الوصول يُقطع خادمياً فوراً. */
export function useSuspendTeamMember(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: (memberId: string) => suspendTeamMember(teacherId, memberId),
    onSuccess: invalidate,
  })
}

/** إعادة تفعيل عضو موقوف (T21 — 3A-896). */
export function useReactivateTeamMember(teacherId: string) {
  const invalidate = useInvalidateTeam()
  return useMutation({
    mutationFn: (memberId: string) => reactivateTeamMember(teacherId, memberId),
    onSuccess: invalidate,
  })
}

export function useUpdateOwnProfile(teacherId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (input: { display_name: string; phone: string | null; avatar_url?: string | null }) =>
      updateOwnTeacherProfile(teacherId, input),
    onSuccess: () => {
      void invalidatePrefixes(qc, INVALIDATION_SETS.currentTeacher)
    },
  })
}

/** إنشاء سنتر إضافي (0016) — نجاحه يبطل حلّ الهوية ليلتقط السنتر الجديد */
export function useCreateCentre(userId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (displayName: string) => createCentre(userId, displayName),
    onSuccess: () => {
      void invalidatePrefixes(qc, INVALIDATION_SETS.currentTeacher)
    },
  })
}
