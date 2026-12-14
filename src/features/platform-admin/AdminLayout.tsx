import { useState } from 'react'
import { Link, NavLink, Outlet } from 'react-router-dom'
import {
  FileText,
  Folder,
  Info,
  Layers,
  LayoutGrid,
  LogOut,
  ShieldCheck,
  Users,
  UsersRound,
  X,
  type LucideIcon, DatabaseBackup } from 'lucide-react'
import { t, type I18nKey } from '../../i18n'
import { Button } from '../../components/ui/Button'
import { Sheet } from '../../components/ui/Sheet'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { dismissAdminIntro, isAdminIntroDismissed } from './adminIntro'

/**
 * هيكل منطقة أدمن المنصة (3A-949 — الدفعة 1 من توسيع الأدمن):
 * /admin لم تعد صفحة واحدة مكدّسة — هي منطقة بصفحات مستقلة وتنقّل
 * ثابت: لوحة القيادة / المدرسون / الخطط / التدقيق / الأقسام / الفريق.
 *
 * التصميم أ (اعتمده المالك 2026-12-12): بار ثابت 52px (شعار + عنوان +
 * زر معلومات + «رجوع للتطبيق» نصاً بلا خلفية) يليه صف تبويبات ثابت
 * 56px — الستة ظاهرين مرة واحدة على 390px، أيقونة فوق اسم 9.5px،
 * والنشط كبسولة بلون --soft. شرح اللوحة خرج من الترويسة: كارت «أول
 * زيارة» قابل للإغلاق في المحتوى + نفس النص دائماً من ⓘ كـ bottom
 * sheet. الهوية والألوان والخط من توكنز الثيم نفسها، والمساحة فوق
 * المحتوى 108px (52+56) بدل 254px.
 *
 * الهيكل يُركَّب داخل RequirePlatformAdmin فقط — البوابة فوقه،
 * وكل RPC خلفه بحارسه الخادمي.
 */
const NAV_ITEMS: {
  to: string
  end: boolean
  icon: LucideIcon
  labelKey: I18nKey
}[] = [
  { to: '/admin', end: true, icon: LayoutGrid, labelKey: 'platformAdmin.tab.dashboard' },
  { to: '/admin/teachers', end: false, icon: Users, labelKey: 'platformAdmin.tab.teachers' },
  { to: '/admin/plans', end: false, icon: Layers, labelKey: 'platformAdmin.tab.plans' },
  { to: '/admin/audit', end: false, icon: FileText, labelKey: 'platformAdmin.tab.audit' },
  { to: '/admin/sections', end: false, icon: Folder, labelKey: 'platformAdmin.tab.sections' },
  { to: '/admin/team', end: false, icon: UsersRound, labelKey: 'platformAdmin.tab.team' },
  { to: '/admin/backups', end: false, icon: DatabaseBackup, labelKey: 'platformAdmin.tab.backups' },
]

/** حاوية العرض الموحدة: 640px على الموبايل و1200px على الديسكتوب (نفس قشرة التطبيق) */
const CONTAINER = 'mx-auto max-w-3xl lg:max-w-6xl'

export function AdminLayout() {
  // هل الحساب الحالي بلا صف مدرس؟ (أدمن منصة جديد مثلًا) — يفتح له
  // مدخل إنشاء الملف جوه اللوحة، لأن شاشة الإعداد في AppShell لا تصل هنا.
  const teacher = useCurrentTeacher()
  // كارت «أول زيارة»: يُقرأ مرة عند التركيب، وإغلاقه يثبته على الجهاز
  const [introDismissed, setIntroDismissed] = useState(isAdminIntroDismissed)
  const [infoOpen, setInfoOpen] = useState(false)

  const closeIntroCard = () => {
    dismissAdminIntro()
    setIntroDismissed(true)
  }

  return (
    <div className="min-h-screen bg-bg text-text">
      {/* الرأس الثابت: بار 52px + صف تبويبات 56px — الاتنين بيلزقوا
          فوق المحتوى أثناء التمرير (حالة «أ» في ورقة الحالات) */}
      <div className="sticky top-0 z-20 bg-card">
        <div className={`${CONTAINER} px-3 h-[52px] border-b border-border flex items-center gap-2`}>
          <span className="w-7 h-7 shrink-0 rounded-[9px] bg-soft text-primary flex items-center justify-center">
            <ShieldCheck size={16} />
          </span>
          <h1 className="text-[15px] font-extrabold truncate">{t('platformAdmin.pageTitle')}</h1>
          {/* الشرح متاح دائماً من هنا — نفس نص الكارت حرفياً */}
          <button
            type="button"
            onClick={() => setInfoOpen(true)}
            aria-label={t('platformAdmin.introSheetTitle')}
            className="w-9 h-9 shrink-0 flex items-center justify-center rounded-full border-0 bg-transparent text-muted cursor-pointer hover:text-text"
          >
            <Info size={18} />
          </button>
          {/* مخرج واضح ثابت من منطقة الأدمن (طلب مالك 2026-12-03):
              تنقّل عادي للرئيسية بلا أي تغيير في الجلسة — نص 12px بلون
              البراند بلا خلفية ولا حدود (التصميم أ) */}
          <Link
            to="/"
            className="ms-auto flex shrink-0 items-center gap-1 py-2 text-[12.5px] font-semibold text-primary"
          >
            <LogOut size={14} />
            {t('platformAdmin.navExitToApp')}
          </Link>
        </div>

        <nav
          aria-label={t('platformAdmin.pageTitle')}
          className={`${CONTAINER} px-1 h-14 border-b border-border flex items-stretch`}
        >
          {NAV_ITEMS.map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              end={item.end}
              className={({ isActive }) =>
                `flex-1 lg:max-w-[120px] min-w-0 flex flex-col items-center justify-center px-0.5 ${
                  isActive ? 'text-primary' : 'text-muted'
                }`
              }
            >
              {({ isActive }) => (
                <span
                  className={`w-full h-[50px] flex flex-col items-center justify-start pt-1.5 gap-0.5 rounded-xl ${
                    isActive ? 'bg-soft' : ''
                  }`}
                >
                  <item.icon size={17} strokeWidth={1.8} />
                  <span className="text-[9.5px] font-semibold leading-tight whitespace-nowrap">
                    {t(item.labelKey)}
                  </span>
                </span>
              )}
            </NavLink>
          ))}
        </nav>
      </div>

      <div className={`${CONTAINER} px-4 pt-2.5 pb-6 space-y-6`}>
        {/* كارت «أول زيارة»: نفس نص الشرح القديم حرفياً، بيتقفل بـ ×
            ويثبت الإغلاق على الجهاز — بعدها النص من ⓘ بس */}
        {!introDismissed && (
          <div className="bg-card border border-border rounded-2xl px-3 py-2.5 shadow-card flex items-start gap-2">
            <Info size={16} className="shrink-0 text-primary mt-1" />
            <p className="flex-1 min-w-0 text-[13.5px] leading-[1.4] text-muted m-0">
              {t('platformAdmin.intro')}
            </p>
            <button
              type="button"
              onClick={closeIntroCard}
              aria-label={t('platformAdmin.introDismiss')}
              className="-me-1 -mt-1 w-8 h-8 shrink-0 flex items-center justify-center rounded-full border-0 bg-transparent text-muted cursor-pointer hover:text-text"
            >
              <X size={16} />
            </button>
          </div>
        )}

        {/* حساب أدمن بلا صف مدرس (مثلًا إيميل الشركة): منطقة الأدمن خارج
            AppShell، فشاشة الإعداد العادية لا تُركّب أبدًا هنا — وهذا
            المدخل يوصلها كصفحة داخل اللوحة. يظهر فقط في الحالة دي. */}
        {teacher.status === 'no-teacher' && (
          <div className="mb-4 bg-card border border-border rounded-2xl px-3 py-2.5 shadow-card flex items-start gap-2">
            <Info size={16} className="shrink-0 text-primary mt-1" />
            <div className="flex-1 min-w-0">
              <p className="m-0 text-[13.5px] leading-[1.5] text-muted">
                {t('platformAdmin.noTeacherProfileBody')}
              </p>
              <Link
                to="/admin/profile"
                className="inline-flex items-center min-h-[40px] text-[13.5px] font-semibold text-primary no-underline"
              >
                {t('platformAdmin.noTeacherProfileCta')}
              </Link>
            </div>
          </div>
        )}

        <Outlet />
      </div>

      <Sheet
        open={infoOpen}
        onClose={() => setInfoOpen(false)}
        title={
          <span className="flex items-center gap-2">
            <Info size={18} className="shrink-0 text-primary" />
            {t('platformAdmin.introSheetTitle')}
          </span>
        }
        footer={
          <Button full onClick={() => setInfoOpen(false)}>
            {t('platformAdmin.introSheetClose')}
          </Button>
        }
      >
        <p className="type-body text-muted m-0 mb-2">{t('platformAdmin.intro')}</p>
      </Sheet>
    </div>
  )
}
