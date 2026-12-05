import { Link, NavLink, Outlet } from 'react-router-dom'
import { Home, Layers, LayoutDashboard, LayoutGrid, ScrollText, ShieldCheck, UserCog, Users } from 'lucide-react'
import { t, type I18nKey } from '../../i18n'

/**
 * هيكل منطقة أدمن المنصة (3A-949 — الدفعة 1 من توسيع الأدمن):
 * /admin لم تعد صفحة واحدة مكدّسة — هي منطقة بصفحات مستقلة وتنقّل
 * ثابت (نمط الإعدادات): لوحة القيادة / المدرسون / سجل التدقيق /
 * أقسام اللوحة / فريق الأدمن (0120 — منح/سحب الصفة من اللوحة).
 * دفعات لاحقة تضيف صفحاتها (اشتراكات / تحكم المنصة / الدعم)
 * كصفوف تنقّل ومسارات جديدة دون إعادة تصميم.
 * الهيكل يُركَّب داخل RequirePlatformAdmin فقط — البوابة فوقه،
 * وكل RPC خلفه بحارسه الخادمي.
 */
const NAV_ITEMS: {
  to: string
  end: boolean
  icon: typeof LayoutDashboard
  labelKey: I18nKey
}[] = [
  { to: '/admin', end: true, icon: LayoutDashboard, labelKey: 'platformAdmin.navDashboard' },
  { to: '/admin/teachers', end: false, icon: Users, labelKey: 'platformAdmin.navTeachers' },
  { to: '/admin/plans', end: false, icon: Layers, labelKey: 'platformAdmin.navPlans' },
  { to: '/admin/audit', end: false, icon: ScrollText, labelKey: 'platformAdmin.navAudit' },
  { to: '/admin/sections', end: false, icon: LayoutGrid, labelKey: 'platformAdmin.navSections' },
  { to: '/admin/team', end: false, icon: UserCog, labelKey: 'platformAdmin.navTeam' },
]

export function AdminLayout() {
  return (
    <div className="min-h-screen bg-bg text-text">
      <div className="mx-auto max-w-3xl lg:max-w-6xl px-4 py-6 space-y-6">
        <header className="flex items-center gap-3">
          <span className="w-11 h-11 shrink-0 rounded-full bg-card shadow-card flex items-center justify-center text-primary">
            <ShieldCheck size={22} />
          </span>
          <div className="min-w-0 flex-1">
            <h1 className="type-title">{t('platformAdmin.pageTitle')}</h1>
            <p className="text-muted type-secondary">{t('platformAdmin.intro')}</p>
          </div>
          {/* مخرج واضح ثابت من منطقة الأدمن (طلب مالك 2026-12-03):
              زر «رجوع للتطبيق» في الترويسة نفسها — ظاهر دائماً على كل
              صفحات الأدمن وعلى الموبايل (مش جوه قايمة)، هدفه لمسي
              مريح، وتنقّل عادي للرئيسية بلا أي تغيير في الجلسة. */}
          <Link
            to="/"
            className="flex min-h-[48px] shrink-0 items-center gap-2 rounded-full border border-border bg-card px-4 text-[14px] font-semibold text-text shadow-card"
          >
            <Home size={18} />
            {t('platformAdmin.navExitToApp')}
          </Link>
        </header>

        <nav className="flex gap-2 overflow-x-auto pb-1" aria-label={t('platformAdmin.pageTitle')}>
          {NAV_ITEMS.map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              end={item.end}
              className={({ isActive }) =>
                `flex items-center gap-2 whitespace-nowrap rounded-full border px-4 py-2 text-[14px] font-semibold ${
                  isActive
                    ? 'bg-primary text-white border-primary'
                    : 'bg-card text-muted border-border'
                }`
              }
            >
              <item.icon size={16} />
              {t(item.labelKey)}
            </NavLink>
          ))}
        </nav>

        <Outlet />
      </div>
    </div>
  )
}
