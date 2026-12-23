import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { fetchIsPlatformAdmin, fetchPlatformOverview } from './api'
import {
  deleteAnnouncement,
  fetchAdminTickets,
  fetchAnnouncementStats,
  fetchAnnouncementsAdmin,
  publishAnnouncement,
  setTicketStatus,
  type AnnouncementKind,
} from './announcements'
import { fetchEffectiveEntitlements } from './entitlements'
import { fetchAdminFeedback, setTeacherFeedbackStatus } from './feedback'
import type { FeedbackStatus } from '../../types/database'
import { fetchTicketThread, replyToTicket } from '../support/api'
import type { TicketStatus } from '../support/api'
import {
  addAllowlistEntry,
  fetchAccountOverrides,
  fetchAllowlist,
  fetchAuditLog,
  fetchPlatformIndicators,
  fetchPlatformWorkspaces,
  fetchRegistrationOpen,
  removeAllowlistEntry,
  revokeAccountOverride,
  setAccountActivated,
  setAccountOverride,
  setRegistrationOpen,
  setSubscriptionPlan,
  type PlanSlug,
} from './panel'
import { fetchMySubscription } from './subscription'
import {
  applyRoleTemplate,
  createRoleTemplate,
  fetchRoleTemplates,
  updateRoleTemplate,
  type TemplateEntitlements,
} from './templates'
import {
  ensureCurrentDevice,
  fetchAdminDevices,
  logDeviceAudit,
  revokeAdminDevice,
  trustAdminDevice,
} from './devices'
import { fetchUsageSummary } from './usage'
import {
  fetchPlatformWhatsapp,
  setPlatformWhatsappNumber,
  setWhatsappCentreSettings,
  type WhatsappCentreSettingsInput,
} from './whatsapp'
import { fetchCentreExport } from './centreExcel'
import { fetchLastBackupAt } from './systemStatus'
import {
  activateTeacher,
  extendTrial,
  fetchPlatformDashboard,
  registerTeacher,
  type ActivationChoice,
  type RegisterTeacherInput,
} from './dashboard'
import {
  fetchGlobalFeatureStates,
  fetchPlansAdmin,
  setFeatureState,
  setPlanFeatures,
  setPlanLimits,
  type FeatureStateValue,
  type PageFeatureKey,
} from './plans'
import {
  fetchPlatformAdminTeam,
  grantPlatformAdmin,
  revokePlatformAdmin,
} from './team'
import type { PlanLimits } from './subscription'

export const PLATFORM_ADMIN = 'platform-admin'

/**
 * فحص نوع المستخدم الحالي (أدمن منصة أم لا) — تستخدمه بوابة الحراسة.
 * حتى تطبيق 0055 يفشل الاستعلام (الدالة غائبة) فيبقى isError ظاهراً
 * للبوابة فتعرض الرفض — تدهور معلن ومقصود: لا دخول بلا إثبات.
 */
export function useIsPlatformAdmin(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'is-admin'],
    enabled,
    queryFn: () => fetchIsPlatformAdmin(),
  })
}

/** أرقام المنصة التجميعية — تُفعَّل بعد ثبوت صفة الأدمن فقط.
 *  ‏staleTime 5 دقائق = ‏TTL كاش الخادم (0097) — لا إعادة جلب عند
 *  إعادة التركيب قبلها. */
export function usePlatformOverview(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'overview'],
    enabled,
    queryFn: fetchPlatformOverview,
    staleTime: 5 * 60_000,
  })
}

/**
 * اشتراك مساحة العمل الحالية (مهمة 19 — 0058): قراءة فقط.
 * حتى تطبيق 0058 ترجع الدالة null فيُخفى عرض الباقة — تدهور
 * معلن ومقصود: لا باقة افتراضية مخترعة.
 */
export function useSubscription(
  teacherId: string | undefined,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'subscription', teacherId],
    enabled: enabled && Boolean(teacherId),
    queryFn: () => fetchMySubscription(teacherId as string),
  })
}

/**
 * الاستحقاقات الفعّالة لمساحة العمل (مهمة 18 — 0059): حدود الباقة ⊕
 * التجاوزات النشطة. حتى تطبيق 0059 ترجع الدالة null فيُخفى سطر
 * التجاوز — تدهور معلن ومقصود: لا تجاوز مخترع.
 */
export function useEffectiveEntitlements(
  teacherId: string | undefined,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'entitlements', teacherId],
    enabled: enabled && Boolean(teacherId),
    queryFn: () => fetchEffectiveEntitlements(teacherId as string),
  })
}

/**
 * ملخص استخدام مساحة العمل (مهمة 19 — 0062، الخطوة 5): عدّادات
 * الشهر الحالي مقابل الحدود الفعّالة. حتى تطبيق 0062 ترجع الدالة
 * ‏null فيُخفى عرض الاستخدام — تدهور معلن ومقصود: لا أرقام مخترعة.
 */
export function useUsageSummary(
  teacherId: string | undefined,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'usage', teacherId],
    enabled: enabled && Boolean(teacherId),
    queryFn: () => fetchUsageSummary(teacherId as string),
  })
}

/**
 * لقطة مركز كاملة لتصدير/استيراد Excel الأدمن (0117): الجلب عند
 * الطلب فقط (enabled يتحكم فيه القسم) لأن النداء نفسه موثّق في
 * سجل التدقيق — فتح المدير للكتلة صراحة هو ما يطلق الجلب. حتى
 * تطبيق 0117 ترجع الدالة null فيعرض القسم حالة «قريباً».
 */
export function useCentreExport(
  teacherId: string | undefined,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'centre-export', teacherId],
    enabled: enabled && Boolean(teacherId),
    queryFn: () => fetchCentreExport(teacherId as string),
  })
}

// ---------------------------------------------------------------------------
// لوحة الأدمن الكاملة (مهمة 17 — 0061، الخطوة 7): مؤشرات + مساحات عمل
// + قائمة سماح + تجاوزات حساب. كل استعلام يرجع null قبل تطبيق
// مهاجراته فتعرض الأقسام حالة «قريباً» المصممة — لا خطأ خام أبداً.
// ---------------------------------------------------------------------------

/** مؤشرات المنصة (0061) — تُفعَّل بعد ثبوت صفة الأدمن فقط.
 *  ‏staleTime 5 دقائق = ‏TTL كاش الخادم (0097). */
export function usePlatformIndicators(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'indicators'],
    enabled,
    queryFn: fetchPlatformIndicators,
    staleTime: 5 * 60_000,
  })
}

/** قائمة مساحات العمل (0061) */
export function usePlatformWorkspaces(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'workspaces'],
    enabled,
    queryFn: fetchPlatformWorkspaces,
  })
}

/** صفوف قائمة السماح (سياسات أدمن 0057) */
export function useAllowlist(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'allowlist'],
    enabled,
    queryFn: fetchAllowlist,
  })
}

/** قيمة قفل التسجيل الحالية — عرض فقط (0057) */
export function useRegistrationOpen(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'registration-open'],
    enabled,
    queryFn: fetchRegistrationOpen,
  })
}

/**
 * لحظة آخر نسخة ليلية ناجحة (3A-933) — null حتى تُفعَّل آلية النسخ
 * مع إعداد البرودكشن فتختم مفتاح last_backup_at في platform_settings
 * عبر platform_set_backup_stamp (‏0116 — service_role فقط).
 */
export function useLastBackupAt(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'last-backup-at'],
    enabled,
    queryFn: fetchLastBackupAt,
  })
}

/** تجاوزات حساب بعينه (قراءة أدمن 0059) — تُفعَّل عند اختيار الحساب */
export function useAccountOverrides(
  teacherId: string | undefined,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'overrides', teacherId],
    enabled: enabled && Boolean(teacherId),
    queryFn: () => fetchAccountOverrides(teacherId as string),
  })
}

/** إبطال كل كاش اللوحة بعد أي فعل إدارة (الوحدة مغلقة على نفسها) */
export function useInvalidatePanel() {
  const queryClient = useQueryClient()
  return () => {
    void queryClient.invalidateQueries({ queryKey: [PLATFORM_ADMIN] })
  }
}

/** تفعيل/إيقاف حساب (0061) */
export function useSetAccountActivated() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      teacherId: string
      activated: boolean
      reason: string
    }) => setAccountActivated(input.teacherId, input.activated, input.reason),
    onSuccess: invalidate,
  })
}

/** تعيين باقة اشتراك (0061) */
export function useSetSubscriptionPlan() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      teacherId: string
      planSlug: PlanSlug
      trialEndsAt: string | null
    }) => setSubscriptionPlan(input.teacherId, input.planSlug, input.trialEndsAt),
    onSuccess: invalidate,
  })
}

/** إعداد تجاوز فردي (0059؛ 0066 تضيف النوع 'setting') */
export function useSetAccountOverride() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      teacherId: string
      kind: 'feature' | 'limit' | 'setting'
      key: string
      value: boolean | number | string | null
      reason: string
      expiresAt: string | null
    }) => setAccountOverride(input),
    onSuccess: invalidate,
  })
}

/** إلغاء تجاوز فردي (0059) */
export function useRevokeAccountOverride() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (overrideId: string) => revokeAccountOverride(overrideId),
    onSuccess: invalidate,
  })
}

/** إضافة صف لقائمة السماح (0057) */
export function useAddAllowlistEntry() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: { email: string; phone: string; note: string }) =>
      addAllowlistEntry(input),
    onSuccess: invalidate,
  })
}

/** حذف صف من قائمة السماح (0066 — RPC موثّق) */
export function useRemoveAllowlistEntry() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (id: string) => removeAllowlistEntry(id),
    onSuccess: invalidate,
  })
}

// ---------------------------------------------------------------------------
// قوالب الأدوار الجاهزة (مهمة 18 — 0063): قراءة مباشرة من الجدول
// (سياسة أدمن) + أفعال RPC. غياب الجدول قبل 0063 يرجع null فتعرض
// الأقسام «قريباً» — لا خطأ خام أبداً.
// ---------------------------------------------------------------------------

/** قوالب الأدوار (0063) */
export function useRoleTemplates(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'role-templates'],
    enabled,
    queryFn: fetchRoleTemplates,
  })
}

/** إنشاء قالب دور (0063) */
export function useCreateRoleTemplate() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      slug: string
      name: string
      description: string
      entitlements: TemplateEntitlements
    }) => createRoleTemplate(input),
    onSuccess: invalidate,
  })
}

/** تعديل قالب دور (0063) — استبدال كامل + تفعيل/تعطيل */
export function useUpdateRoleTemplate() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      templateId: string
      name: string
      description: string
      entitlements: TemplateEntitlements
      isActive: boolean
    }) => updateRoleTemplate(input),
    onSuccess: invalidate,
  })
}

/** تطبيق قالب على حساب (0063) — يكتب تجاوزاً لكل إدخال فيه */
export function useApplyRoleTemplate() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      templateId: string
      teacherId: string
      reason: string
      expiresAt: string | null
    }) => applyRoleTemplate(input),
    onSuccess: invalidate,
  })
}

// ---------------------------------------------------------------------------
// تنبيهات الأجهزة الجديدة (مهمة 23 — 0068): تسجيل الجهاز الحالي عند
// دخول اللوحة + قائمة الأجهزة + توثيق/إلغاء. غياب 0068 يرجع null
// فتعرض الأقسام «قريباً» — لا خطأ خام أبداً.
// ---------------------------------------------------------------------------

/** تسجيل الجهاز الحالي عند دخول /admin (مرة لكل دخول) */
export function useRegisterCurrentDevice() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: ensureCurrentDevice,
    onSuccess: invalidate,
  })
}

/** أجهزة الأدمن الحالي — null قبل تطبيق 0068 */
export function useAdminDevices(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'devices'],
    enabled,
    queryFn: fetchAdminDevices,
  })
}

/** توثيق جهاز + تدقيق best-effort */
export function useTrustAdminDevice() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: async (deviceId: string) => {
      const ok = await trustAdminDevice(deviceId)
      if (!ok) throw new Error('device trust failed')
      await logDeviceAudit('device_trusted', { device_id: deviceId })
      return ok
    },
    onSuccess: invalidate,
  })
}
/** إعلانات المنصة للأدمن (0065) — null حتى تطبيق المهاجرة (قسم «قريباً») */
export function useAnnouncementsAdmin(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'announcements'],
    enabled,
    queryFn: fetchAnnouncementsAdmin,
  })
}

/** عدّادات قراءة الإعلانات (0118) — null حتى التطبيق فيُخفى سطر العدّاد فقط */
export function useAnnouncementStats(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'announcement-stats'],
    enabled,
    queryFn: fetchAnnouncementStats,
  })
}

/** نشر إعلان جديد (0065) — موثّق في سجل التدقيق خادمياً */
export function usePublishAnnouncement() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      title: string
      body: string
      kind: AnnouncementKind
      scheduledAt: string | null
    }) => publishAnnouncement(input),
    onSuccess: invalidate,
  })
}

/** إلغاء جهاز + تدقيق best-effort */
export function useRevokeAdminDevice() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: async (deviceId: string) => {
      const ok = await revokeAdminDevice(deviceId)
      if (!ok) throw new Error('device revoke failed')
      await logDeviceAudit('device_revoked', { device_id: deviceId })
      return ok
    },
    onSuccess: invalidate,
  })
}
/** قسم واتساب المنصة (0119) — null حتى تطبيق المهاجرة (قسم «قريباً») */
export function usePlatformWhatsapp(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'whatsapp'],
    enabled,
    queryFn: fetchPlatformWhatsapp,
  })
}

/** تسجيل/تبديل/مسح رقم المنصة (0119) — موثّق في سجل التدقيق خادمياً */
export function useSetPlatformWhatsappNumber() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      displayNumber: string | null
      phoneNumberId: string | null
      wabaId: string | null
      channelEnabled: boolean
    }) => setPlatformWhatsappNumber(input),
    onSuccess: invalidate,
  })
}

/** ضبط قناة/سقف سنتر (0119) — موثّق في سجل التدقيق خادمياً */
export function useSetWhatsappCentreSettings() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: WhatsappCentreSettingsInput) =>
      setWhatsappCentreSettings(input),
    onSuccess: invalidate,
  })
}

/** حذف إعلان منشور (0065) */
export function useDeleteAnnouncement() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (id: string) => deleteAnnouncement(id),
    onSuccess: invalidate,
  })
}

/** تذاكر الدعم للأدمن (0065) — بمرشّح حالة اختياري */
export function useAdminTickets(status: TicketStatus | null, enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'tickets', status ?? 'all'],
    enabled,
    queryFn: () => fetchAdminTickets(status),
  })
}

/** تغيير حالة تذكرة (0065) — إغلاق/إعادة فتح، موثّق خادمياً */
export function useSetTicketStatus() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: { ticketId: string; status: TicketStatus }) =>
      setTicketStatus(input.ticketId, input.status),
    onSuccess: invalidate,
  })
}

/** ملاحظات المدرسين للأدمن (0156) — بمرشّح حالة اختياري */
export function useAdminFeedback(
  status: FeedbackStatus | null,
  enabled: boolean,
) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'teacher-feedback', status ?? 'all'],
    enabled,
    queryFn: () => fetchAdminFeedback(status),
  })
}

/** تغيير حالة ملاحظة مدرس (0156) — موثّق خادمياً في سجل التدقيق */
export function useSetTeacherFeedbackStatus() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: { id: string; status: FeedbackStatus }) =>
      setTeacherFeedbackStatus(input.id, input.status),
    onSuccess: invalidate,
  })
}

/** خيط تذكرة للرد عليها من اللوحة (0065) — مشترك مع طرف المدرس */
export function useAdminTicketThread(ticketId: string | undefined, enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'ticket-thread', ticketId],
    enabled: enabled && Boolean(ticketId),
    queryFn: () => fetchTicketThread(ticketId!),
  })
}

/** الرد على تذكرة من اللوحة (0065) — الدور والحالة يُشتقان خادمياً */
export function useAdminReplyToTicket() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: { ticketId: string; body: string }) =>
      replyToTicket(input.ticketId, input.body),
    onSuccess: invalidate,
  })
}

/** قلب قفل التسجيل (0066 — RPC موثّق) */
export function useSetRegistrationOpen() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (open: boolean) => setRegistrationOpen(open),
    onSuccess: invalidate,
  })
}

/** صفحة من سجل التدقيق (0066) — مرشّحا الحساب/الفعل اختياريان */
export function useAuditLog(
  input: {
    limit: number
    offset: number
    teacherId?: string | null
    action?: string | null
  },
  enabled: boolean,
) {
  return useQuery({
    queryKey: [
      PLATFORM_ADMIN,
      'audit-log',
      input.limit,
      input.offset,
      input.teacherId ?? null,
      input.action ?? null,
    ],
    enabled,
    queryFn: () => fetchAuditLog(input),
  })
}

// ---------------------------------------------------------------------------
// لوحة القيادة + تمديد التجربة (0090 — الدفعة 1 من توسيع الأدمن):
// التجميعات ترجع null قبل تطبيق المهاجرة فتعرض الصفحة «قريباً»
// المصممة؛ والتمديد فعل موثّق خادمياً بسطر trial_extended.
// ---------------------------------------------------------------------------

/** تجميعات لوحة القيادة (0090) — null قبل تطبيق المهاجرة */
export function usePlatformDashboard(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'dashboard'],
    enabled,
    queryFn: fetchPlatformDashboard,
  })
}

/** تمديد فترة تجربة حساب (0090) */
export function useExtendTrial() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: { teacherId: string; days: number; reason: string }) =>
      extendTrial(input.teacherId, input.days, input.reason),
    onSuccess: invalidate,
  })
}

/** تفعيل حساب باعتماد + تعيين باقة (3A-956 — فعل واحد موثّق) */
export function useActivateTeacher() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      teacherId: string
      choice: ActivationChoice
      reason: string
    }) => activateTeacher(input.teacherId, input.choice, input.reason),
    onSuccess: invalidate,
  })
}

/** تسجيل مدرس جديد من اللوحة (دالة حدّية — الحساب مولود مفعّلاً) */
export function useRegisterTeacher() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: RegisterTeacherInput) => registerTeacher(input),
    onSuccess: invalidate,
  })
}

// ---------------------------------------------------------------------------
// كتالوج الخطط وحالات الفيتشرز (0100 — مسار ب): تعريفات الخطط
// وحالاتها العالمية تُقرأ null قبل تطبيق المهاجرة فتعرض الصفحة
// «قريباً» المصممة؛ والأفعال الثلاثة عبر RPCs موثّقة بسطور تدقيقها
// (plan_features_set / feature_state_set) — بلا مسار كتابة ثانٍ.
// ---------------------------------------------------------------------------

/** تعريفات الخطط + مشتركو كل خطة — null قبل تطبيق 0100 */
export function usePlans(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'plans'],
    enabled,
    queryFn: fetchPlansAdmin,
  })
}

/** صفوف الحالات العالمية الصريحة — null قبل تطبيق 0100 */
export function useFeatureStatesAdmin(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'feature-states'],
    enabled,
    queryFn: fetchGlobalFeatureStates,
  })
}

/** استبدال حالات فيتشرز خطة كاملة (0100) */
export function useSetPlanFeatures() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      planSlug: string
      features: Partial<Record<PageFeatureKey, FeatureStateValue>>
      reason: string
    }) => setPlanFeatures(input),
    onSuccess: invalidate,
  })
}

/** استبدال حدود خطة كاملة (0100) */
export function useSetPlanLimits() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      planSlug: string
      limits: PlanLimits
      reason: string
    }) => setPlanLimits(input),
    onSuccess: invalidate,
  })
}

/** ضبط حالة عالمية لفيتشر واحد (0100) — الحفظ الجماعي حلقة نداءات */
export function useSetFeatureState() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: {
      featureKey: PageFeatureKey
      state: FeatureStateValue
      reason: string
    }) => setFeatureState(input),
    onSuccess: invalidate,
  })
}

// ---------------------------------------------------------------------------
// فريق أدمن المنصة (0120 — فجوة الجرد #6): القائمة ترجع null قبل
// تطبيق المهاجرة فتعرض الصفحة «قريباً» المصممة؛ والمنح/السحب عبر
// RPCs موثّقة بسطور admin_granted / admin_revoked — بلا مسار ثانٍ.
// ---------------------------------------------------------------------------

/** فريق أدمن المنصة — null قبل تطبيق 0120 */
export function usePlatformAdminTeam(enabled: boolean) {
  return useQuery({
    queryKey: [PLATFORM_ADMIN, 'admin-team'],
    enabled,
    queryFn: fetchPlatformAdminTeam,
  })
}

/** منح صفة أدمن منصة لحساب قائم (0120) */
export function useGrantPlatformAdmin() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (input: { emailOrUserId: string; note: string }) =>
      grantPlatformAdmin(input),
    onSuccess: invalidate,
  })
}

/** سحب صفة أدمن منصة (0120) — حارس الأخير يرفض خادمياً */
export function useRevokePlatformAdmin() {
  const invalidate = useInvalidatePanel()
  return useMutation({
    mutationFn: (userId: string) => revokePlatformAdmin(userId),
    onSuccess: invalidate,
  })
}
