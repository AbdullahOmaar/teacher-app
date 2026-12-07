import type { ReactNode } from 'react'
import {
  Bell,
  Bug,
  CalendarCheck2,
  Crown,
  Info,
  KeyRound,
  MessageCircle,
  MonitorSmartphone,
  NotebookPen,
  Printer,
  SlidersHorizontal,
  Trash2,
  type LucideIcon,
} from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { OwnerOnlyCard } from '../../../components/OwnerOnlyCard'
import { useAuth } from '../../../lib/useAuth'
import { versionStampLine } from '../../../lib/buildInfo'
import { DEMO_EMAIL } from '../../auth/api'
import { EnrolLinkCard } from '../../enrol/EnrolLinkCard'
import { ProfileSettingsCard } from '../../profile/ProfileSettingsCard'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import { AssistantKeyCard } from '../AssistantKeyCard'
import { DeleteAccountCard } from '../DeleteAccountCard'
import { DeleteAccountEntry } from '../DeleteAccountEntry'
import { ErrorLogCard } from '../ErrorLogCard'
import { InstallAppCard } from '../InstallAppCard'
import { MascotSettingsCard } from '../MascotSettingsCard'
import { PrintFontCard } from '../PrintFontCard'
import { PushNotificationsCard } from '../PushNotificationsCard'
import { SubscriptionCard } from '../SubscriptionCard'
import { WhatsAppSettingsCard } from '../WhatsAppSettingsCard'
import { useManagedCentre } from '../useManagedCentre'

/**
 * صفحات البطاقات القائمة (MR-D28): كل بطاقة كانت قسماً «bare» في
 * الصفحة المجمّعة صارت صفحة مستقلة بنفس البطاقة وسلوكها حرفياً —
 * البوابات نفس شروط ظهور القسم قديماً (المالك فقط حيث كانت كذلك)،
 * وغير المالك يرى بطاقة «للمالك فقط» القياسية بدل غياب القسم.
 */
function CardPage({
  title,
  icon,
  ownerOnly = false,
  children,
}: {
  title: string
  icon: LucideIcon
  ownerOnly?: boolean
  children: ReactNode
}) {
  const { teacher, isOwnerWorkspace } = useManagedCentre()
  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />
  if (ownerOnly && !isOwnerWorkspace) {
    return (
      <OwnerOnlyCard title={t('settings.subOwnerOnlyTitle')} body={t('settings.subOwnerOnlyBody')} />
    )
  }
  return (
    <SettingsSubPage title={title} icon={icon} bare>
      {children}
    </SettingsSubPage>
  )
}

/** صفحة «باقتك الحالية»: الاشتراك (0058) + بطاقة الصفحة الشخصية (0074) — مالك فقط */
export function PlanPage() {
  return (
    <CardPage title={t('settings.sectionPlan')} icon={Crown} ownerOnly>
      <SubscriptionCard />
      <ProfileSettingsCard />
    </CardPage>
  )
}

/** صفحة واتساب (3A-300 — 0026): إعدادات واتساب الاختيارية per-teacher — مالك فقط */
export function WhatsAppPage() {
  return (
    <CardPage title={t('settings.waTitle')} icon={MessageCircle} ownerOnly>
      <WhatsAppSettingsCard />
    </CardPage>
  )
}

/** صفحة مفتاح مزوّد الذكاء BYOK (T6 — 0049) — مالك فقط */
export function AssistantKeyPage() {
  return (
    <CardPage title={t('assistant.keyTitle')} icon={KeyRound} ownerOnly>
      <AssistantKeyCard />
    </CardPage>
  )
}

/** صفحة إشعارات Push (Phase 4) — للجميع */
export function PushPage() {
  return (
    <CardPage title={t('settings.pushTitle')} icon={Bell}>
      <PushNotificationsCard />
    </CardPage>
  )
}

/** صفحة الماسكوت دُفّي (0028) — مالك فقط */
export function MascotPage() {
  return (
    <CardPage title={t('settings.sectionMascot')} icon={NotebookPen} ownerOnly>
      <MascotSettingsCard />
    </CardPage>
  )
}

/** صفحة تثبيت التطبيق (PWA — خطوة 11) — للجميع */
export function InstallPage() {
  return (
    <CardPage title={t('settings.installTitle')} icon={MonitorSmartphone}>
      <InstallAppCard />
    </CardPage>
  )
}

/** صفحة سجل أخطاء التطبيق الداخلي (مهمة 11 — 0053 / فجوة 21) — مالك فقط */
export function ErrorsPage() {
  return (
    <CardPage title={t('settings.sectionErrors')} icon={Bug} ownerOnly>
      <ErrorLogCard />
    </CardPage>
  )
}

/** صفحة الحجز العامة (Phase 5 — خطوة 2): بطاقة رابط الحجز — مالك فقط */
export function BookingLinkPage() {
  return (
    <CardPage title={t('settings.sectionEnrol')} icon={CalendarCheck2} ownerOnly>
      <EnrolLinkCard />
    </CardPage>
  )
}

/** صفحة خط طباعة المستندات (مهمة 12 — ج16-1 / 0054) — مالك فقط */
export function PrintFontPage() {
  return (
    <CardPage title={t('settings.sectionPrintFont')} icon={Printer} ownerOnly>
      <PrintFontCard />
    </CardPage>
  )
}

/**
 * صفحة «حول التطبيق» (قاعدة المالك 2026-11-25، امتداد 3A-312):
 * الاسم + سطر ختم الإصدار ووقت النشر الموحّد من بيانات البناء عبر
 * lib/buildInfo — تحديث الرقم في package.json يحدّث العرض تلقائياً.
 */
export function AboutPage() {
  const { teacher } = useManagedCentre()
  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />
  return (
    <SettingsSubPage title={t('settings.sectionAbout')} icon={Info}>
      <div className="flex flex-col gap-1">
        <span className="font-bold text-[15px]">{t('shell.appName')}</span>
        {import.meta.env.VITE_HIDE_BUILD_STAMP !== '1' && <span className="text-muted text-[13.5px]">{versionStampLine()}</span>}
      </div>
    </SettingsSubPage>
  )
}

/**
 * شاشة «إعدادات متقدمة» (طلب مالك 2026-12-04): شاشة فرعية هادية من
 * الصفحة الشخصية — جوّاها «منطقة الخطر» وبس اللي فيها مدخل حذف
 * الحساب، فالفعل المدمّر ما يظهرش مكشوف في أي صفحة رئيسية.
 * صفحة الحذف وتدفقها وتأكيداتها زي ما هي حرفياً.
 */
export function AdvancedPage() {
  return (
    <CardPage title={t('settings.advancedTitle')} icon={SlidersHorizontal} ownerOnly>
      <div className="border-t border-border pt-5">
        <h2 className="type-section mt-0 mb-3 text-bad-text">{t('settings.dangerZoneTitle')}</h2>
        <DeleteAccountEntry />
      </div>
    </CardPage>
  )
}

/**
 * صفحة «حذف الحساب» (فجوة 32 — مهمة Phase 2 رقم 3): مالك فقط، ومخفية
 * عن الحساب التجريبي العام (حارس الخادم في 0046 هو الضمان الحقيقي).
 */
export function DeleteAccountPage() {
  const { user } = useAuth()
  return (
    <CardPage title={t('settings.deleteAccountTitle')} icon={Trash2} ownerOnly>
      {user?.email !== DEMO_EMAIL ? (
        <DeleteAccountCard />
      ) : (
        <OwnerOnlyCard
          title={t('settings.subOwnerOnlyTitle')}
          body={t('settings.subOwnerOnlyBody')}
        />
      )}
    </CardPage>
  )
}
