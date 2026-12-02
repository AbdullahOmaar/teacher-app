import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQueryClient } from '@tanstack/react-query'
import {
  Bell,
  CalendarCheck2,
  ChevronLeft,
  Crown,
  Download,
  Eye,
  FolderCog,
  Handshake,
  HardDriveDownload,
  History,
  Info,
  KeyRound,
  LifeBuoy,
  MessageCircle,
  MonitorSmartphone,
  NotebookPen,
  Palette,
  Printer,
  ShieldCheck,
  SlidersHorizontal,
  Upload,
  type LucideIcon,
} from 'lucide-react'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../lib/defaultAvatar'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { invalidatePrefixes } from '../../lib/invalidate'
import { LoadingState } from '../../components/ui/states'
import { useAuth } from '../../lib/useAuth'
import { useTheme } from '../../hooks/useTheme'
import { safeImageUrl } from '../../lib/imageUrl'
import { prefetchRoute, prefetchRoutesIdle } from '../../lib/routePrefetch'
import { t } from '../../i18n'
import { THEME_MODES } from './api'
import { EmailConfirmCard } from './EmailConfirmCard'
import { useTeacherSettings } from './hooks'
import { useIsPlatformAdmin } from '../platform-admin/hooks'
import { useFeatureStates } from '../../lib/features/states'
import {
  PROVIDER_KEY_SETTINGS_VISIBLE,
  WHATSAPP_SETTINGS_VISIBLE,
} from '../../lib/v1Hidden'
import { PlanBadge } from '../../lib/features/PlanBadge'
import type { PageFeatureKey } from '../../lib/features/registry'
import { useFeedbackUnreadCount } from '../feedback/hooks'
import { useManagedCentre } from './useManagedCentre'
import { useDbThemeSync } from './pages/payload'

interface IndexRow {
  path: string
  label: string
  icon: LucideIcon
  value?: string
  /** تلميح تحت العنوان بسطر كامل بدل قيمة بجانبه (صف السناتر — أمر مالك 3A-953) */
  hint?: string
  danger?: boolean
  /** شارة عدّاد (بند «الدعم والملاحظات» المدمج — عدّاد غير المقروء
   * للمالك، نفس شارة «المزيد» القديمة حرفياً) */
  badge?: number
  /** مفتاح فيتشر السجل (0100) — صفّها يخضع لحالة الفيتشر المحسومة */
  feature?: PageFeatureKey
  /** الفيتشر مقفولة بباقة: الصف يبقى ظاهراً بشارة الباقة التي تفتحها */
  locked?: boolean
  lockedPlan?: string | null
}

interface IndexGroup {
  title: string
  rows: IndexRow[]
}

/**
 * فهرس الإعدادات (حكم المالك 2026-11-28 — MR-D28): كل قسم إعدادات
 * صفحة مستقلة بمسارها؛ الفهرس هنا بطاقة بروفايل + مجموعات روابط
 * تنقّل فقط — بلا أي توسّع inline (الأكورديون القديم أُلغي).
 * شروط ظهور الصفوف هي نفس شروط ظهور الأقسام في الصفحة المجمّعة
 * قديماً حرفياً، وقيم الصفوف (المظهر الحالي/السنتر النشط) قيم
 * حقيقية مقروءة من بيانات التطبيق كما هي الآن.
 * استثناء واحد بأمر مالك مباشر (2026-11-28 — 3A-950): مجموعة
 * «لوحة أدمن المنصة» في أول الفهرس بصفّ «إدارة المنصة» ← ‎/admin‎ —
 * لا تُرسم إلا لمن ثبتت صفة أدمن المنصة عنده بنفس فحص بوابة
 * ‎/admin‎ نفسه (useIsPlatformAdmin ← my_platform_admin)؛ أثناء
 * الفحص أو عند النفي/الفشل لا أثر لها في الواجهة إطلاقاً.
 */
export function SettingsPage() {
  const { user, signOut } = useAuth()
  const navigate = useNavigate()
  const qc = useQueryClient()
  const theme = useTheme()
  const {
    teacher,
    ownTeacher,
    ownTeachers,
    memberships,
    managedCentre,
    managedCentreId,
    isOwnerWorkspace,
  } = useManagedCentre()
  const settingsQ = useTeacherSettings(managedCentreId || undefined, Boolean(managedCentre))
  // فحص أدمن المنصة (3A-950): نفس خطاف بوابة /admin حرفياً — يعيد
  // استخدام نفس استعلام الكاش (PLATFORM_ADMIN/is-admin) فلا نداء
  // RPC إضافي. لا يُرسم صف الدخول إلا عند data === true؛ أثناء
  // التحميل (data غائبة) أو النفي أو فشل الفحص يبقى غائباً تماماً.
  const adminQ = useIsPlatformAdmin(Boolean(user))
  const isPlatformAdmin = adminQ.data === true
  const [signingOut, setSigningOut] = useState(false)

  // عدّاد ملاحظات غير المقروءة للمالك (مهمة 11 — 0052): شارة صفّ
  // «الدعم والملاحظات» المدمج — حتى تطبيق 0052 يفشل الاستعلام
  // بصمت (data بلا قيمة) فلا تظهر شارة؛ للمساعد لا شارة أصلاً
  // (القراءة RLS مالك فقط)
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const unreadQ = useFeedbackUnreadCount(teacherId)
  const unread = unreadQ.data ?? 0
  // حالات الفيتشرز (0100): صفوف الفهرس المرتبطة بمفاتيح السجل —
  // المخفي يغيب من الفهرس والمقفول بباقة يبقى بشارته. نفس استعلام
  // الاستحقاقات القائم؛ قبل حلّها كل شيء «شغالة» كما هو اليوم.
  const feat = useFeatureStates(teacherId, isOwnerWorkspace)

  // مزامنة الثيم من القاعدة عند زيارة الإعدادات (3A-384) — بقيت هنا
  // كما كانت في الصفحة المجمّعة حتى لا يتغيّر توقيت المزامنة.
  useDbThemeSync(settingsQ.data?.theme)

  const handleSignOut = async () => {
    setSigningOut(true)
    await signOut()
    qc.clear()
    navigate('/login', { replace: true })
  }

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const themeValue = THEME_MODES.find((m) => m.code === theme.mode)?.label
  const activeCentreName = teacher.teacher?.display_name?.trim() || undefined

  const groups: IndexGroup[] = [
    // مجموعة المنصة (3A-950): موجودة في المصفوفة فقط عند ثبوت صفة
    // الأدمن — لغير الأدمن لا تدخل المصفوفة أصلاً فلا تُرسم بأي شكل.
    ...(isPlatformAdmin
      ? [
          {
            title: t('platformAdmin.pageTitle'),
            rows: [
              { path: '/admin', label: t('settings.platformAdminEntry'), icon: ShieldCheck },
            ],
          },
        ]
      : []),
    {
      title: t('settings.groupAccountTeam'),
      rows: [
        ...(ownTeacher && isOwnerWorkspace
          ? [{ path: '/settings/plan', label: t('settings.sectionPlan'), icon: Crown }]
          : []),
        ...(ownTeachers.length > 0 || memberships.length > 0
          ? [
              {
                path: '/settings/centres', feature: 'multi_centre' as const,
                label: t('settings.sectionCentres'),
                icon: FolderCog,
                hint: activeCentreName,
              },
            ]
          : []),
        ...(ownTeacher && isOwnerWorkspace
          ? [{ path: '/settings/team', label: t('settings.sectionTeam'), icon: Handshake, feature: 'team_accounts' as const }]
          : []),
      ],
    },
    {
      title: t('settings.groupAppAppearance'),
      rows: [
        ...(managedCentre
          ? [
              {
                path: '/settings/app',
                label: t('settings.sectionApp'),
                icon: SlidersHorizontal,
                value: themeValue,
              },
              { path: '/settings/brand', label: t('settings.sectionBrand'), icon: Palette },
            ]
          : []),
        ...(isOwnerWorkspace
          ? [
              { path: '/settings/mascot', label: t('settings.sectionMascot'), icon: NotebookPen },
              { path: '/settings/print-font', label: t('settings.sectionPrintFont'), icon: Printer },
            ]
          : []),
        { path: '/settings/install', label: t('settings.installTitle'), icon: MonitorSmartphone },
      ],
    },
    {
      title: t('settings.sectionIntegrations'),
      rows: [
        { path: '/settings/push', label: t('settings.pushTitle'), icon: Bell },
        ...(isOwnerWorkspace
          ? [
              // بندا مالك 2026-12-01 (30/31): صفّا واتساب وBYOK
              // مخفيان من المدرّس في v1 — انظر lib/v1Hidden.
              ...(WHATSAPP_SETTINGS_VISIBLE
                ? [{ path: '/settings/whatsapp', label: t('settings.waTitle'), icon: MessageCircle, feature: 'whatsapp_settings' as const }]
                : []),
              ...(PROVIDER_KEY_SETTINGS_VISIBLE
                ? [{ path: '/settings/assistant-key', label: t('assistant.keyTitle'), icon: KeyRound }]
                : []),
              { path: '/settings/booking-link', label: t('settings.sectionEnrol'), icon: CalendarCheck2, feature: 'booking_page' as const },
            ]
          : []),
      ],
    },
    {
      title: t('settings.groupDataSupport'),
      rows: [
        // بنود البيانات والدعم المنتقلة من «المزيد» (3A-955 — خطة
        // معتمدة) — بترتيب بند المالك 2026-12-01 رقم 33: عمليات
        // البيانات معاً أولاً (الاستيراد ثم التصدير والاستيراد ثم
        // النسخ الاحتياطي ثم سجل النشاط)، وبعدها الدعم والمعلومات
        // (الدعم والملاحظات — 3A-949 بند 4: صف واحد يفتح صفحة الدعم
        // وفيها قناة الملاحظات، بشارة غير المقروء للمالك — ثم حول
        // التطبيق). و«سجل أخطاء التطبيق» خرج من الفهرس كلياً: مخفي
        // من المدرّس في v1 (بند 33 — lib/v1Hidden) والأخطاء تُبلَّغ
        // للمنصة تلقائياً من غير ما المستخدم يشوفها.
        { path: '/students?import=1', label: t('settings.moreImportStudents'), icon: Upload, feature: 'students' as const },
        { path: '/export', label: t('settings.moreExport'), icon: Download, feature: 'export' as const },
        { path: '/backup', label: t('settings.backup'), icon: HardDriveDownload, feature: 'backup' as const },
        { path: '/activity-log', label: t('settings.moreActivity'), icon: History, feature: 'activity_log' as const },
        {
          path: '/support',
          feature: 'support' as const,
          label: t('settings.supportFeedback'),
          icon: LifeBuoy,
          badge: unread > 0 ? unread : undefined,
        },
        { path: '/settings/about', label: t('settings.sectionAbout'), icon: Info },
      ],
    },
  ].filter((g) => g.rows.length > 0)

  // تطبيق حالات الفيتشرز على الصفوف المرتبطة بالسجل (0100):
  // المخفي يُحذف من الفهرس والمقفول بباقة يُوسم بشارته — ومجموعة
  // فرغت كل صفوفها تختفي معها
  const visibleGroups = groups
    .map((g) => ({
      ...g,
      rows: g.rows.flatMap((row) => {
        if (!row.feature) return [row]
        const state = feat.states[row.feature]
        if (state === 'hidden') return []
        if (state === 'plan_locked') {
          return [
            {
              ...row,
              locked: true,
              lockedPlan: feat.unlockPlans[row.feature] ?? null,
            },
          ]
        }
        return [row]
      }),
    }))
    .filter((g) => g.rows.length > 0)

  return (
    // السحب للتحديث (إصلاح عيب مالك 2026-12-03): الفهرس لم يكن
    // ملفوفاً بآلية السحب أصلاً — الإفلات يعيد جلب قراءات الفهرس
    // نفسها (إعدادات المدرس، فحص الأدمن، عدّاد الملاحظات، الهوية).
    <PullToRefresh
      onRefresh={() =>
        invalidatePrefixes(qc, ['settings', 'platform-admin', 'feedback', 'current-teacher'])
      }
    >
      <SettingsIndex
        groups={visibleGroups}
        profile={
          managedCentre
            ? {
                name: managedCentre.display_name,
                email: user?.email ?? '',
                // MR-D52: رابط أفاتار غير آمن يسقط على null فتتولّى الصورة
                // الافتراضية المصمّمة مكانه في بطاقة البروفايل (MR-D79).
                avatarUrl: safeImageUrl(managedCentre.avatar_url),
              }
            : null
        }
        signingOut={signingOut}
        onSignOut={handleSignOut}
        onNavigate={(path) => navigate(path)}
      />
    </PullToRefresh>
  )
}

function SettingsIndex({
  groups,
  profile,
  signingOut,
  onSignOut,
  onNavigate,
}: {
  groups: IndexGroup[]
  profile: { name: string; email: string; avatarUrl: string | null } | null
  signingOut: boolean
  onSignOut: () => void
  onNavigate: (path: string) => void
}) {
  // تسخين حزم وجهات الفهرس عند الخمول (نمط قائمة «المزيد» — 3A-312)
  // مفاتيح سجل الجلب المسبق بلا باراميترات (مسار الحزمة فقط)
  const paths = groups.flatMap((g) => g.rows.map((r) => r.path.split('?')[0]))
  const pathsKey = paths.join('|')
  useEffect(() => prefetchRoutesIdle(pathsKey.split('|')), [pathsKey])
  // إكمال MR-D79: رابط سليم الشكل لكن مكسور التحميل يسقط على الصورة
  // الافتراضية هو الآخر — حالة الكسر مربوطة بالمصدر نفسه فمصدر
  // جديد يُعاد تجربته تلقائياً (نفس قاعدة القشرة).
  const [failedAvatarSrc, setFailedAvatarSrc] = useState<string | null>(null)
  const profileAvatarUrl =
    profile?.avatarUrl && profile.avatarUrl !== failedAvatarSrc
      ? profile.avatarUrl
      : null

  return (
    <div>
      {/* تأكيد البريد (3A-904): بطاقة ذاتية الإخفاء — لا تُرسم أصلاً
          إلا والبريد غير مؤكَّد، وهي مسار إكمال التحقق المطلوب */}
      <EmailConfirmCard />

      {/* بطاقة البروفايل: الصورة والاسم والبريد الحقيقيون، والضغط
          يفتح صفحة البروفايل نفسها (عرض — 3A-953)، والتعديل من
          داخلها بزر «تعديل» */}
      {profile && (
        <button
          type="button"
          onClick={() => onNavigate('/settings/profile')}
          onPointerDown={() => prefetchRoute('/settings/profile')}
          className="w-full flex items-center gap-3 bg-card border border-border rounded-2xl shadow-card p-4 mb-5 cursor-pointer text-start"
        >
          {/* أفاتار بطاقة البروفايل (إكمال MR-D79): الصورة الافتراضية
              المصمّمة عند الغياب/الكسر بدل حرف الاسم — نفس قاعدة القشرة */}
          {profileAvatarUrl ? (
            <img
              src={profileAvatarUrl}
              alt=""
              className="w-14 h-14 rounded-full object-cover shrink-0"
              onError={() => setFailedAvatarSrc(profileAvatarUrl)}
            />
          ) : (
            <img
              src={DEFAULT_TEACHER_AVATAR_SRC}
              alt=""
              className="w-14 h-14 rounded-full object-cover shrink-0"
            />
          )}
          <span className="flex-1 min-w-0">
            <span className="block font-bold text-[16px] truncate">{profile.name}</span>
            <span className="block text-muted text-[13px] truncate" dir="ltr" style={{ textAlign: 'start' }}>
              {profile.email}
            </span>
            <span className="mt-1 inline-flex items-center gap-1 text-primary text-[13.5px] font-semibold">
              <Eye size={15} />
              {t('settings.viewProfile')}
            </span>
          </span>
          <ChevronLeft size={20} className="text-muted shrink-0" />
        </button>
      )}

      {/* المجموعات: عنوان صغير خافت فوق بطاقة بيضاء مجمّعة، وكل صف
          أيقونة + اسم + قيمة حالية إن وُجدت + سهم تنقّل */}
      {groups.map((group) => (
        <div key={group.title} className="mb-5">
          <h2 className="text-[13px] font-bold text-muted px-1 mt-0 mb-2">{group.title}</h2>
          <Card className="p-0 overflow-hidden">
            {group.rows.map((row, i) => {
              const Icon = row.icon
              return (
                <button
                  key={row.path}
                  type="button"
                  onClick={() => onNavigate(row.path)}
                  onPointerDown={() => prefetchRoute(row.path.split('?')[0])}
                  className={`w-full flex items-center gap-3 px-4 min-h-[60px] bg-transparent border-0 cursor-pointer text-start hover:bg-soft active:bg-soft ${
                    i < group.rows.length - 1 ? 'border-b border-border' : ''
                  }`}
                >
                  <span
                    className={`w-10 h-10 rounded-xl flex items-center justify-center shrink-0 ${
                      row.danger ? 'bg-bad/10 text-bad-text' : 'bg-soft text-primary'
                    }`}
                  >
                    <Icon size={22} />
                  </span>
                  {row.hint ? (
                    <span className="flex-1 min-w-0">
                      <span
                        className={`block font-semibold text-[15px] truncate ${
                          row.danger ? 'text-bad-text' : ''
                        }`}
                      >
                        {row.label}
                      </span>
                      <span className="block text-muted text-[13px] truncate">{row.hint}</span>
                    </span>
                  ) : (
                    <span
                      className={`flex-1 font-semibold text-[15px] ${row.danger ? 'text-bad-text' : ''}`}
                    >
                      {row.label}
                    </span>
                  )}
                  {row.value && (
                    <span className="text-muted text-[13.5px] shrink-0">{row.value}</span>
                  )}
                  {row.badge !== undefined && row.badge > 0 ? (
                    <span className="shrink-0 text-[12.5px] font-extrabold bg-warn/15 text-warn-text rounded-full px-2 py-0.5">
                      {row.badge}
                    </span>
                  ) : null}
                  {row.locked ? <PlanBadge plan={row.lockedPlan} /> : null}
                  <ChevronLeft size={20} className="text-muted shrink-0" />
                </button>
              )
            })}
          </Card>
        </div>
      ))}

      {/* تسجيل الخروج */}
      <Card className="rise-in">
        <Button full variant="danger" onClick={onSignOut} disabled={signingOut}>
          {signingOut ? t('settings.signingOut') : t('settings.signOut')}
        </Button>
      </Card>
    </div>
  )
}
