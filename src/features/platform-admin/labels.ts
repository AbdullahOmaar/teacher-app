import { t } from '../../i18n'
import {
  CONFIRMATION_CHANNELS,
  FEATURE_KEYS,
  LIMIT_KEYS,
  SETTING_KEYS,
  type ConfirmationChannel,
  type FeatureKey,
  type LimitKey,
  type SettingKey,
} from './entitlements'
import {
  PAGE_FEATURE_KEYS,
  type FeatureStateValue,
  type PageFeatureKey,
} from './plans'
import type { ActivationChoice } from './dashboard'

/**
 * أسماء عرض مفاتيح الباقات/الخصائص/الحدود في لوحة الأدمن — مفاتيح
 * i18n حرفية في كل فرع (لا بناء ديناميكي لأسماء المفاتيح أبداً).
 */

/**
 * الباقة الفعلية المعروضة لمساحة عمل (MR-D116 — ملاحظة مالك
 * 2026-12-04): التجريبي عندنا هو الاحترافي (Pro) مجانًا 30 يومًا،
 * فمساحة على باقة trial اسم باقتها الحقيقي «احترافي» — وكلمة
 * «تجريبي» تظهر شارةَ فترةٍ لا اسمَ باقة. أسماء الكتالوج نفسها
 * (قائمة الباقات وعدّاداتها) تبقى بـplanLabel كما هي.
 */
export function effectivePlanSlug(slug: string | null): string | null {
  return slug === 'trial' ? 'pro' : slug
}

/** اسم باقة مساحة عمل كما يراه الأدمن في قوائم المدرسين ولوحاتهم. */
export function workspacePlanLabel(slug: string | null): string {
  return planLabel(effectivePlanSlug(slug))
}

export function planLabel(slug: string | null): string {
  switch (slug) {
    case 'basic':
      return t('platformAdmin.planBasic')
    case 'pro':
      return t('platformAdmin.planPro')
    case 'pilot':
      return t('platformAdmin.planPilot')
    case 'trial':
      return t('platformAdmin.planTrial')
    case 'free':
      return t('platformAdmin.planFree')
    case 'center':
      return t('platformAdmin.planCenter')
    default:
      return t('platformAdmin.noPlan')
  }
}

/** اسم خيار باقة التفعيل (3A-956) — تجربة البرو خيار قائم بذاته */
export function activationChoiceLabel(choice: ActivationChoice): string {
  switch (choice) {
    case 'free':
      return t('platformAdmin.planFree')
    case 'pro':
      return t('platformAdmin.planPro')
    case 'center':
      return t('platformAdmin.planCenter')
    case 'pro_trial':
      return t('platformAdmin.planProTrial')
  }
}

export function featureKeyLabel(key: FeatureKey): string {
  switch (key) {
    case 'whatsapp_auto':
      return t('platformAdmin.featureWhatsappAuto')
    case 'ai_assistant':
      return t('platformAdmin.featureAiAssistant')
    case 'team_accounts':
      return t('platformAdmin.featureTeamAccounts')
    case 'online_payments':
      return t('platformAdmin.featureOnlinePayments')
    case 'personal_page':
      return t('platformAdmin.featurePersonalPage')
    case 'verification_required':
      return t('platformAdmin.featureVerificationRequired')
    case 'verification_channel_email':
      return t('platformAdmin.featureVerificationChannelEmail')
    case 'verification_channel_whatsapp':
      return t('platformAdmin.featureVerificationChannelWhatsapp')
    case 'verification_channel_sms':
      return t('platformAdmin.featureVerificationChannelSms')
    case 'confirmation_required':
      return t('platformAdmin.featureConfirmationRequired')
  }
}

/** اسم عرض مفتاح سجل صفحة/فيتشر (0100 — خطة §3.1) */
export function pageFeatureKeyLabel(key: PageFeatureKey): string {
  switch (key) {
    case 'home':
      return t('platformAdmin.pageFeatureHome')
    case 'attendance':
      return t('platformAdmin.pageFeatureAttendance')
    case 'students':
      return t('platformAdmin.pageFeatureStudents')
    case 'groups':
      return t('platformAdmin.pageFeatureGroups')
    case 'schedule':
      return t('platformAdmin.pageFeatureSchedule')
    case 'homework':
      return t('platformAdmin.pageFeatureHomework')
    case 'grades':
      return t('platformAdmin.pageFeatureGrades')
    case 'invoices':
      return t('platformAdmin.pageFeatureInvoices')
    case 'money':
      return t('platformAdmin.pageFeatureMoney')
    case 'analytics':
      return t('platformAdmin.pageFeatureAnalytics')
    case 'at_risk':
      return t('platformAdmin.pageFeatureAtRisk')
    case 'activity_log':
      return t('platformAdmin.pageFeatureActivityLog')
    case 'ai_assistant':
      return t('platformAdmin.pageFeatureAssistant')
    case 'portal_links':
      return t('platformAdmin.pageFeaturePortalLinks')
    case 'notifications':
      return t('platformAdmin.pageFeatureNotifications')
    case 'announcements':
      return t('platformAdmin.pageFeatureAnnouncements')
    case 'personal_page':
      return t('platformAdmin.featurePersonalPage')
    case 'booking_page':
      return t('platformAdmin.pageFeatureBookingPage')
    case 'export':
      return t('platformAdmin.pageFeatureExport')
    case 'backup':
      return t('platformAdmin.pageFeatureBackup')
    case 'feedback':
      return t('platformAdmin.pageFeatureFeedback')
    case 'support':
      return t('platformAdmin.pageFeatureSupport')
    case 'team_accounts':
      return t('platformAdmin.pageFeatureTeam')
    case 'multi_centre':
      return t('platformAdmin.pageFeatureMultiCentre')
    case 'whatsapp_settings':
      return t('platformAdmin.pageFeatureWhatsappSettings')
  }
}

/** اسم عرض حالة فيتشر ثلاثية (0100) */
export function featureStateLabel(state: FeatureStateValue): string {
  switch (state) {
    case 'working':
      return t('platformAdmin.planStateWorking')
    case 'plan_locked':
      return t('platformAdmin.planStatePlanLocked')
    case 'hidden':
      return t('platformAdmin.planStateHidden')
  }
}

/** اسم عرض مفتاح إعداد (0063 — النوع 'setting') */
export function settingKeyLabel(key: SettingKey): string {
  switch (key) {
    case 'confirmation_channel':
      return t('platformAdmin.settingConfirmationChannel')
  }
}

/** اسم عرض قناة التأكيد الواحدة (تصحيح المالك 17:19) */
export function confirmationChannelLabel(channel: ConfirmationChannel): string {
  switch (channel) {
    case 'mobile':
      return t('platformAdmin.confirmationChannelMobile')
    case 'whatsapp':
      return t('platformAdmin.confirmationChannelWhatsapp')
    case 'email':
      return t('platformAdmin.confirmationChannelEmail')
  }
}

/** هل القيمة قناة تأكيد صالحة؟ */
export function isConfirmationChannelValue(
  value: string,
): value is ConfirmationChannel {
  return (CONFIRMATION_CHANNELS as readonly string[]).includes(value)
}

export function limitKeyLabel(key: LimitKey): string {
  switch (key) {
    case 'max_students':
      return t('platformAdmin.limitMaxStudents')
    case 'max_messages_month':
      return t('platformAdmin.limitMaxMessagesMonth')
    case 'max_storage_mb':
      return t('platformAdmin.limitMaxStorageMb')
    case 'max_team_members':
      return t('platformAdmin.limitMaxTeamMembers')
    case 'max_ai_messages_month':
      return t('platformAdmin.limitMaxAiMessagesMonth')
  }
}

/** اسم عرض أي مفتاح تجاوز (خاصية أو حد أو إعداد) — المجهول يرجع كما هو */
export function overrideKeyLabel(
  kind: 'feature' | 'limit' | 'setting',
  key: string,
): string {
  if (kind === 'feature') {
    if ((FEATURE_KEYS as readonly string[]).includes(key)) {
      return featureKeyLabel(key as FeatureKey)
    }
    // مفاتيح سجل الصفحات (0100) تجاوزات فردية مشروعة بنفس النوع
    if ((PAGE_FEATURE_KEYS as readonly string[]).includes(key)) {
      return pageFeatureKeyLabel(key as PageFeatureKey)
    }
    return key
  }
  if (kind === 'setting') {
    return (SETTING_KEYS as readonly string[]).includes(key)
      ? settingKeyLabel(key as SettingKey)
      : key
  }
  return (LIMIT_KEYS as readonly string[]).includes(key)
    ? limitKeyLabel(key as LimitKey)
    : key
}
