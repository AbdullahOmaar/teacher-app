import { Outlet, useLocation, useNavigate } from 'react-router-dom'
import { useState, type ReactNode } from 'react'
import {
  Bell,
  ChevronRight,
  Home,
  Languages,
  LayoutGrid,
  Lock,
  Moon,
  ReceiptText,
  Sun,
  Users,
  type LucideIcon,
} from 'lucide-react'
import { useFeatureStates } from '../../lib/features/states'
import {
  featureKeyForNavKey,
  featureKeyForPath,
} from '../../lib/features/registry'
import { FeatureGate } from '../../lib/features/FeatureGate'
import { useTheme } from '../../hooks/useTheme'
import { useLocale } from '../../hooks/useLocale'
import { LANGUAGE_SWITCH_VISIBLE } from '../../lib/languageSwitch'
import { useResumeRecovery } from '../../lib/resumeRecovery'
import { prefetchRoute } from '../../lib/routePrefetch'
import { safeImageUrl } from '../../lib/imageUrl'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../lib/defaultAvatar'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { useHomeAlerts } from '../../features/home/hooks'
import { useNewFeatures } from '../../features/newFeatures/hooks'
import { Onboarding } from '../../features/auth/Onboarding'
import { AccountDeletedScreen } from '../../features/auth/AccountDeletedScreen'
import { useAccountDeletedAt } from '../../hooks/useAccountDeleted'
import { AttendanceSyncBridge } from '../../features/attendance/SyncBridge'
import { AdminBarButton } from '../../features/platform-admin/AdminBarButton'
import { OfflineStrip } from './OfflineStrip'
import { ActivationNotice } from './ActivationNotice'
import { SideNav } from './SideNav'
import { canViewMoneyNav } from './navModel'
import { InstallButton } from '../InstallButton'
import { LoadingState } from '../ui/states'
import { t } from '../../i18n'
import { Logo } from '../brand/Logo'

/** عناوين الشاشات (من جدول titles في المرجع + شاشات المراحل اللاحقة:
    التحليلات والواجبات وسجل النشاط — عناوينها بنفس صياغة قائمة «المزيد»
    وعناوينها الداخلية حرفياً) */
export const TITLES: Record<string, string> = {
  home: t('shell.title.home'),
  att: t('shell.title.att'),
  students: t('shell.title.students'),
  student: t('shell.title.student'),
  invoices: t('common.invoices'),
  invoice: t('shell.title.invoice'),
  profile: t('shell.title.profile'),
  more: t('shell.title.more'),
  schedule: t('shell.title.schedule'),
  groups: t('shell.title.groups'),
  grades: t('shell.title.grades'),
  assess: t('shell.title.assess'),
  money: t('shell.title.money'),
  notifications: t('shell.title.notifications'),
  export: t('shell.title.export'),
  backup: t('shell.title.backup'),
  settings: t('shell.title.settings'),
  portal: t('shell.title.portal'),
  atrisk: t('shell.title.atrisk'),
  analytics: t('shell.title.analytics'),
  homework: t('shell.title.homework'),
  quran: t('shell.title.quran'),
  assistant: t('assistant.title'),
  activity: t('shell.title.activity'),
  feedback: t('feedback.pageTitle'),
  // (عناوين الشريط العلوي — 2026-12-18): المسارات دي كانت بتسقط على
  // الافتراضي «الرئيسية» فكانت صفحة الإعلانات والدعم والصفحة الشخصية
  // بتقول «الرئيسية» في الشريط. التسميات من نفس مفاتيح التنقّل القائمة
  // حرفياً (settings.more*/profile.*ManageTitle) — لا نصوص جديدة.
  announcements: t('settings.moreAnnouncements'),
  support: t('settings.moreSupport'),
  portalLinks: t('settings.morePortal'),
  profilePage: t('profile.manageTitle'),
  profilePosts: t('profile.postsManageTitle'),
  profileContent: t('profile.contentManageTitle'),
  profileRatings: t('profile.ratingsManageTitle'),
  // شاشات أدمن المنصة الفرعية: كانت بتقع على اسم التطبيق («مستر»)
  // لأن مفيش لها عنوان ولا فرع في resolveRoute.
  adminPlans: t('platformAdmin.plansTitle'),
  adminTeachers: t('platformAdmin.navTeachers'),
  adminAudit: t('platformAdmin.auditTitle'),
  adminSections: t('platformAdmin.sectionsTabsLabel'),
}

type TabKey = 'home' | 'students' | 'invoices' | 'more'

const TABS: { key: TabKey; path: string; icon: LucideIcon; label: string }[] = [
  { key: 'home', path: '/', icon: Home, label: t('shell.nav.home') },
  { key: 'students', path: '/students', icon: Users, label: t('shell.nav.students') },
  { key: 'invoices', path: '/invoices', icon: ReceiptText, label: t('common.invoices') },
  { key: 'more', path: '/more', icon: LayoutGrid, label: t('shell.nav.more') },
]

/** تحديد الشاشة والتبويب النشط من المسار — ربط الشاشات الفرعية بتبويباتها كما في المرجع (§6.4) */
export function resolveRoute(pathname: string): { screen: string; tab: TabKey } {
  if (pathname === '/') return { screen: 'home', tab: 'home' }
  if (pathname.startsWith('/attendance') || pathname.startsWith('/notifications'))
    return { screen: pathname.startsWith('/notifications') ? 'notifications' : 'att', tab: 'home' }
  if (pathname.startsWith('/students/')) return { screen: 'student', tab: 'students' }
  if (pathname.startsWith('/students')) return { screen: 'students', tab: 'students' }
  if (pathname.startsWith('/invoices/')) return { screen: 'invoice', tab: 'invoices' }
  if (pathname.startsWith('/invoices')) return { screen: 'invoices', tab: 'invoices' }
  if (pathname.startsWith('/schedule')) return { screen: 'schedule', tab: 'more' }
  if (pathname.startsWith('/groups')) return { screen: 'groups', tab: 'more' }
  if (pathname.startsWith('/assessments/')) return { screen: 'assess', tab: 'more' }
  if (pathname.startsWith('/grades')) return { screen: 'grades', tab: 'more' }
  if (pathname.startsWith('/money')) return { screen: 'money', tab: 'more' }
  if (pathname.startsWith('/analytics')) return { screen: 'analytics', tab: 'more' }
  if (pathname.startsWith('/homework')) return { screen: 'homework', tab: 'more' }
  if (pathname.startsWith('/quran')) return { screen: 'quran', tab: 'more' }
  if (pathname.startsWith('/assistant')) return { screen: 'assistant', tab: 'more' }
  if (pathname.startsWith('/feedback')) return { screen: 'feedback', tab: 'more' }
  if (pathname.startsWith('/activity-log')) return { screen: 'activity', tab: 'more' }
  if (pathname.startsWith('/export')) return { screen: 'export', tab: 'more' }
  if (pathname.startsWith('/backup')) return { screen: 'backup', tab: 'more' }
  if (pathname.startsWith('/admin/plans')) return { screen: 'adminPlans', tab: 'more' }
  if (pathname.startsWith('/admin/teachers')) return { screen: 'adminTeachers', tab: 'more' }
  if (pathname.startsWith('/admin/audit')) return { screen: 'adminAudit', tab: 'more' }
  if (pathname.startsWith('/admin/sections')) return { screen: 'adminSections', tab: 'more' }
  if (pathname.startsWith('/settings')) return { screen: 'settings', tab: 'more' }
  if (pathname.startsWith('/portal-links')) return { screen: 'portalLinks', tab: 'more' }
  if (pathname.startsWith('/portal')) return { screen: 'portal', tab: 'more' }
  if (pathname.startsWith('/at-risk')) return { screen: 'atrisk', tab: 'home' }
  if (pathname === '/profile') return { screen: 'profile', tab: 'more' }
  if (pathname.startsWith('/more')) return { screen: 'more', tab: 'more' }
  // شاشات «المزيد» اللي كان ليها عنوان بس مش مسار معروف (2026-12-18)
  if (pathname.startsWith('/announcements')) return { screen: 'announcements', tab: 'more' }
  if (pathname.startsWith('/support')) return { screen: 'support', tab: 'more' }
  if (pathname.startsWith('/profile-page/posts')) return { screen: 'profilePosts', tab: 'more' }
  if (pathname.startsWith('/profile-page/content')) return { screen: 'profileContent', tab: 'more' }
  if (pathname.startsWith('/profile-page/ratings')) return { screen: 'profileRatings', tab: 'more' }
  if (pathname.startsWith('/profile-page')) return { screen: 'profilePage', tab: 'more' }
  // مسار غير معروف (صفحة 404 داخل القشرة): كان بيرجع «الرئيسية» فيعرض
  // عنوان شاشة غلط؛ الأصح اسم التطبيق (TITLES[screen] ?? shell.appName).
  return { screen: 'unknown', tab: 'more' }
}

const TAB_ROOTS = new Set(['home', 'students', 'invoices', 'more'])

/**
 * قشرة التطبيق: تُركَّب كعنصر مسار (Outlet) للشاشات الداخلية، أو
 * بمحتوى صريح عبر children — بوابة 404 (NotFoundGate) تلفّ صفحتها
 * بالقشرة هكذا لأنها تعيش عند المسار العلوي `*` خارج شجرة المسارات
 * المتداخلة (إصلاح 3A-331). غياب children يعني سلوك Outlet الأصلي.
 */
export function AppShell({ children }: { children?: ReactNode }) {
  const location = useLocation()
  const navigate = useNavigate()
  const { toggle } = useTheme()
  const { toggle: toggleLanguage } = useLocale()
  const teacher = useCurrentTeacher()
  // حارس الرجوع من الخلفية (MR-D70): فحص مسار التقديم بعد إخفاء
  // طويل + إعادة تحميل محروسة واحدة عند فشله — انظر lib/resumeRecovery
  useResumeRecovery()
  // حذف ناعم (0075 — F1): شاشة الحذف المصممة تحل محل المحتوى كله
  // متى كان الحساب معلّماً محذوفاً — فوق أي حالة حلّ هوية أخرى.
  const deletedAt = useAccountDeletedAt()
  const { screen, tab } = resolveRoute(location.pathname)
  // حارس مسار الفيتشر (0100): مفتاح الفيتشر الحارس للمسار الحالي من
  // سجل الفيتشرز — null لمسار بلا حارس (المزيد/الإعدادات الأساسية…)
  const routeFeature = featureKeyForPath(location.pathname)
  const isRoot = TAB_ROOTS.has(screen)
  // طبقة الديسكتوب (3A-930): فوق 1024px تتسع كل الشاشات لحاوية
  // 1200px واحدة (كانت الطلاب/الفواتير فقط عند 1180px بنمط
  // List-Detail §5، فوُحّد الرقم حتى لا تقفز الحاوية بين الشاشات)،
  // وتحت نقطة الكسر يبقى سقف 640px كما هو حرفياً
  //
  // OS-2021: الاتساع بقى يبدأ من 768px بدل 1024. نافذة المتصفح نص
  // الشاشة على لابتوب 1491 ≈ 740px كانت بتقف عند 640px وتسيب فراغ
  // كبير على الجانبين. الشريط الجانبي بيفضل عند lg (1024) لأنه بياخد
  // 264px، ولو ظهر عند 768 كان المحتوى هينزل لـ~476px — أضيق من
  // 640 الحالية. فبين 768 و1023: نفس قشرة الموبايل (تبويبات تحت)
  // بس بعرض المحتوى الكامل.
  const containerCls = 'max-w-[640px] md:max-w-[1200px]'
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  // حالات الفيتشرز المحسومة (0100): نفس استعلام الاستحقاقات القائم —
  // قبل حلّها (أو قبل 0100) كل شيء «شغالة» فلا يتغيّر أي عنصر تنقّل.
  const feat = useFeatureStates(teacherId, isOwner)
  // شارة التنبيهات: نفس استعلام وكاش بطاقة تنبيهات الرئيسية وشاشة
  // الإشعارات (useHomeAlerts → fetchAlerts بنفس مفتاح [HOME,'alerts',…])
  // — لا مصدر موازٍ، فالعدد هنا يطابق الشاشتين دائماً.
  const alertsQ = useHomeAlerts(teacherId, isOwner)
  // شارة الجرس (MR-D46 — قرار مالك 2026-11-28، يحكم 3A-312 ملحق أ):
  // الشارة تعدّ عناصر التنبيهات غير الصامتة (متأخرات + درجات منخفضة +
  // كل تنبيه غير صامت آخر) — نفس عدّ عناصر صفحة الإشعارات على
  // البيانات نفسها، لا عدد أنواعها. التنبيهات الصامتة (معلومة
  // النسخ الاحتياطي P3 — W4/R-8) لا ترفع الشارة أبداً: فهي تظهر
  // في ملخص الصفحة لكنها لا تُعدّ هنا، فعند وجودها تكون الشارة
  // أقل من ملخص الصفحة بواحد بالتصميم.
  const alertsCount = alertsQ.data
    ? alertsQ.data.filter((a) => !a.silent).length
    : 0
  // نقطة نظام «جديد» على تبويب «المزيد» (المهمة 24): كل الخصائص
  // المسجلة مداخلها تحت «المزيد»، فوجود أي خاصية غير مشاهَدة يرفع
  // نقطة على التبويب حتى تُفتح وتُختم من صفحتها.
  const { unseen: unseenFeaturesList } = useNewFeatures(teacherId)
  const hasUnseenFeatures = unseenFeaturesList.length > 0
  const isDark =
    typeof document !== 'undefined' && document.documentElement.dataset.theme === 'dark'
  // MR-D52: رابط أفاتار غير آمن لا يُعرض أبداً — يسقط على null فيتولّى
  // البديل مكانه، هنا وفي SideNav الذي يتلقّى نفس القيمة. البديل
  // (قرار مالك 2026-12-02 — MR-D79): الصورة الافتراضية المصمّمة
  // (DEFAULT_TEACHER_AVATAR_SRC) بدل حرف الاسم.
  const avatarUrl =
    teacher.status === 'ready'
      ? safeImageUrl(teacher.teacher?.avatar_url)
      : null
  // إكمال MR-D79: رابط سليم الشكل لكن مكسور التحميل (مخزّن ميت) يسقط
  // هو الآخر على الصورة الافتراضية — حالة الكسر مربوطة بالمصدر نفسه
  // فمصدر جديد يُعاد تجربته تلقائياً. SideNav يطبّق القاعدة نفسها
  // بحالته المستقلة على القيمة نفسها.
  const [failedAvatarSrc, setFailedAvatarSrc] = useState<string | null>(null)
  const visibleAvatarUrl =
    avatarUrl && avatarUrl !== failedAvatarSrc ? avatarUrl : null

  return (
    <div className="min-h-screen bg-bg text-text">
      {/* مزامنة الحضور أوفلاين تعمل طوال الجلسة (إقلاع + عودة اتصال) */}
      <AttendanceSyncBridge />
      {/* الشريط الجانبي للديسكتوب (3A-930): ≥1024px فقط (hidden تحتها)،
          وبقية القشرة تنزاح بجانبه بحشوة بداية منطقية */}
      <SideNav
        teacherId={teacherId}
        alertsCount={alertsCount}
        displayName={teacher.status === 'ready' ? teacher.teacher?.display_name : null}
        avatarUrl={avatarUrl}
        featureStates={feat.states}
        unlockPlans={feat.unlockPlans}
        hideMoney={!canViewMoneyNav(teacher.status === 'ready' ? teacher.role : null, teacher.status === 'ready' ? teacher.permissions : null)}
      />
      <div className="lg:ps-[264px]">
      {/* الشريط العلوي — لاصق، أزراره أهداف لمس ≥48px (بحث §5) */}
      <header className="sticky top-0 z-20 bg-card border-b border-border shadow-[0_10px_24px_-18px_rgba(15,23,42,0.45)]">
        <div className={`mx-auto ${containerCls} px-2 flex items-center gap-1`}>
          {!isRoot ? (
            <button
              onClick={() => navigate(-1)}
              className="w-12 h-12 shrink-0 flex items-center justify-center cursor-pointer bg-transparent border-0 text-text"
              aria-label={t('shell.back')}
            >
              <ChevronRight size={24} />
            </button>
          ) : null}
          <div className="ps-2">
            <Logo size={26} />
          </div>
          <div className="type-section flex-1">{TITLES[screen] ?? t('shell.appName')}</div>
          {isRoot && (
            <>
              <button
                onClick={() => navigate('/notifications')}
                onPointerDown={() => prefetchRoute('/notifications')}
                className="relative w-12 h-12 shrink-0 flex items-center justify-center cursor-pointer bg-transparent border-0 text-text"
                aria-label={t('shell.notifications')}
              >
                <Bell size={24} />
                {alertsCount > 0 && (
                  <span className="absolute top-1 end-1 min-w-[20px] h-5 px-1 rounded-full bg-bad text-on-status type-badge flex items-center justify-center">
                    {alertsCount > 99 ? '99+' : alertsCount}
                  </span>
                )}
              </button>
              {/* زر إدارة المنصة (3A-949): يرسم نفسه لأدمن المنصة فقط
                  بنفس استعلام البوابة، وغائب تماماً لغيرهم */}
              <AdminBarButton />
              {/* تبديل اللغة (MR-D65): بجانب تبديل المظهر والحساب —
                  مكانه الطبيعي في مجموعة الشريط العلوي نفسها.
                  قرار مالك 2026-12-01: ظاهر في الديمو/التطوير فقط
                  ومخفي من بناء الإنتاج (LANGUAGE_SWITCH_VISIBLE) */}
              {LANGUAGE_SWITCH_VISIBLE && (
                <button
                  onClick={toggleLanguage}
                  className="w-12 h-12 shrink-0 flex items-center justify-center cursor-pointer bg-transparent border-0 text-text"
                  aria-label={t('shell.toggleLanguage')}
                >
                  <Languages size={24} />
                </button>
              )}
              <button
                onClick={toggle}
                className="w-12 h-12 shrink-0 flex items-center justify-center cursor-pointer bg-transparent border-0 text-text"
                aria-label={t('shell.toggleTheme')}
              >
                {isDark ? <Sun size={24} /> : <Moon size={24} />}
              </button>
              <button
                onClick={() => navigate('/profile')}
                onPointerDown={() => prefetchRoute('/profile')}
                className="w-12 h-12 shrink-0 flex items-center justify-center cursor-pointer bg-transparent border-0"
                aria-label={t('shell.profile')}
              >
                <span className="w-9 h-9 rounded-full flex items-center justify-center overflow-hidden">
                  {visibleAvatarUrl ? (
                    <img
                      src={visibleAvatarUrl}
                      alt=""
                      className="w-full h-full object-cover"
                      onError={() => setFailedAvatarSrc(visibleAvatarUrl)}
                    />
                  ) : (
                    <img src={DEFAULT_TEACHER_AVATAR_SRC} alt="" className="w-full h-full object-cover" />
                  )}
                </span>
              </button>
            </>
          )}
        </div>
      </header>

      {/* شريط الأوفلاين العام (خطة الهوية P-9) — كل الشاشات عدا
          الحضور (شريط مزامنتها الوظيفي يغطيها ودُفّي مدمج فيه) */}
      {/* شريط الأوفلاين العام يظهر في كل الشاشات بما فيها الحضور
          (3A-384): شريط حالة المزامنة داخل الحضور صار لحالة الفشل فقط
          تنفيذاً لطلب المالك إخفاء كلام الحفظ/المزامنة، فلا ازدواج.
          وفي الحضور هو essential: مؤشر الأوفلاين الوحيد هناك، فيظهر
          ولو أُوقف دُفّي (بأيقونة بديلة — شرط المراجعة B2) */}
      <OfflineStrip containerCls={containerCls} essential={screen === 'att'} />

      {/* شريط التفعيل (MR-D122): حساب جديد قبل اعتماد الإدارة — يثبّت
          سبب الكتابة المقفولة وخطوة الدعم بدل توست عابر واحد */}
      <ActivationNotice containerCls={containerCls} />

      {/* المحتوى — حاوية 640px وحشوة سفلية تترك مكاناً للشريط السفلي (64px + safe-area)
          وللزر العائم «تثبيت التطبيق» (٤٨ + هامش) حتى لا يغطّي آخر زرار أساسي؛
          على الديسكتوب (3A-930) الحاوية 1200px ولا شريط سفلي فحشوة عادية */}
      <main className={`mx-auto ${containerCls} px-4 pt-[14px] pb-[calc(144px+env(safe-area-inset-bottom,0px))] lg:pb-10`}>
        {/* انتقال تنقّل خفيف (3A-312 — بند ٤): غلاف بمفتاح المسار يعيد
            تشغيل route-in (عتامة فقط — انظر index.css لسبب غياب
            الـ transform) عند كل تنقّل؛ ليس حاوية السكرول ولا يلمس
            آلة السحب-للتحديث داخل الصفحات */}
        <div key={location.pathname} className="route-in">
          {deletedAt ? (
            <AccountDeletedScreen deletedAt={deletedAt} />
          ) : teacher.status === 'loading' ? (
            <LoadingState />
          ) : teacher.status === 'no-teacher' ? (
            <Onboarding />
          ) : children ? (
            // محتوى صريح (بوابة 404) — لا حارس فيتشر عليه: مساره لم
            // يطابق أي مسار مسجّل أصلاً فلا فيتشر تحرسه
            children
          ) : routeFeature ? (
            <FeatureGate feature={routeFeature}>
              <Outlet />
            </FeatureGate>
          ) : (
            <Outlet />
          )}
        </div>

      </main>

      {/* زر تثبيت PWA الذكي (3A-317): يظهر عند قابلية التثبيت فقط،
          ويختفي مع التنقّل إن لم يُضغط — انظر InstallButton */}
      <InstallButton />

      {/* الشريط السفلي — أيقونة + نص دائماً، pill خلف النشط بأيقونة ممتلئة،
          منطقة لمس 64px مع safe-area (بحث §5). على الديسكتوب (3A-930)
          يختفي تماماً: التنقّل كله للشريط الجانبي */}
      <nav className="lg:hidden fixed bottom-0 inset-x-0 z-20 bg-card border-t border-border shadow-[0_-10px_24px_-18px_rgba(15,23,42,0.45)] pb-[env(safe-area-inset-bottom,0px)]">
        <div className={`mx-auto ${containerCls} flex`}>
          {TABS.map((item) => {
            const active = tab === item.key
            const Icon = item.icon
            // حالة الفيتشر للتبويب (0100): المخفي يغيب من الشريط،
            // والمقفول بباقة يحمل شارة قفل مصغّرة فوق أيقونته —
            // و«المزيد» ليست فيتشر فتبقى دائماً.
            const fkey = featureKeyForNavKey(item.key)
            const fstate = fkey ? feat.states[fkey] : 'working'
            if (fstate === 'hidden') return null
            return (
              <button
                key={item.key}
                onClick={() => navigate(item.path)}
                onPointerDown={() => prefetchRoute(item.path)}
                aria-current={active ? 'page' : undefined}
                className={`flex-1 min-h-[64px] py-1.5 flex flex-col items-center justify-center gap-1 border-0 bg-transparent cursor-pointer type-badge ${
                  active ? 'text-primary' : 'text-muted'
                }`}
              >
                <span
                  className={`relative flex items-center justify-center rounded-full px-4 py-1 ${
                    active ? 'bg-soft' : ''
                  }`}
                >
                  <Icon size={24} fill={active ? 'currentColor' : 'none'} />
                  {fstate === 'plan_locked' && (
                    <span className="absolute -top-1 end-1 w-4 h-4 rounded-full bg-warn/15 text-warn-text flex items-center justify-center">
                      <Lock size={10} />
                    </span>
                  )}
                  {item.key === 'more' && hasUnseenFeatures && (
                    <span className="absolute top-0.5 end-2 w-2.5 h-2.5 rounded-full bg-primary" />
                  )}
                </span>
                {item.label}
              </button>
            )
          })}
        </div>
      </nav>
      </div>
    </div>
  )
}
