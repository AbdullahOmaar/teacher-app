import { Link, Navigate, Outlet, useLocation, useNavigationType } from 'react-router-dom'
import { ShieldAlert } from 'lucide-react'
import { useAuth } from '../../lib/useAuth'
import { t } from '../../i18n'
import { MascotSplash } from '../../components/mascot/MascotLoader'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { useIsPlatformAdmin } from './hooks'

/** حالات بوابة أدمن المنصة — قرار نقي قابل للاختبار بلا تصيير */
export type AdminGateState = 'loading' | 'signed-out' | 'denied' | 'allowed'

export interface AdminGateInput {
  /** جلسة المصادقة ما زالت تُفحص */
  sessionLoading: boolean
  /** توجد جلسة Supabase أصلاً */
  hasSession: boolean
  /** فحص صفة الأدمن (RPC) ما زال جارياً أو لم يبدأ */
  adminPending: boolean
  /** فحص الأدمن انتهى بنجاح وقال: نعم أدمن */
  isAdmin: boolean
}

/**
 * قرار البوابة: لا «allowed» إلا بجلسة قائمة + إثبات أدمن ناجح عبر
 * my_platform_admin — تسجيل الدخول العادي (إيميل + كلمة سر) وحده.
 * شرط التحقق بخطوتين (TOTP/aal2 — 0067) أزاله قرار مالك مباشر
 * 2026-11-28 («تعقيد دلوقتي على الفاضي»): لا تسجيل TOTP ولا فحص
 * aal2 ولا شاشات خطوات في البوابة. دوال 0067 الخادمية باقية في
 * القاعدة بلا استخدام، وإعادة التفعيل قرار مالك لاحق. أي فشل/غياب
 * في فحص الأدمن (ومنها غياب 0055 قبل بوابة التجميد) = denied —
 * تدهور مصمم بلا خطأ خام، والفصل بين نوعي المستخدمين يُفرض هنا
 * وفي قاعدة البيانات (RLS) معاً، لا في الواجهة وحدها.
 */
export function adminGateState(input: AdminGateInput): AdminGateState {
  if (input.sessionLoading) return 'loading'
  if (!input.hasSession) return 'signed-out'
  if (input.adminPending) return 'loading'
  if (!input.isAdmin) return 'denied'
  return 'allowed'
}

/** شاشة الرفض: حساب مصادق لكنه ليس أدمن منصة */
function PlatformAdminDenied() {
  return (
    <div className="min-h-screen bg-bg text-text flex items-center justify-center p-4">
      <Card className="max-w-md w-full text-center py-8">
        <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-warn/15 text-warn-text flex items-center justify-center">
          <ShieldAlert size={28} />
        </div>
        <h1 className="type-section mb-2">{t('platformAdmin.deniedTitle')}</h1>
        <p className="text-muted type-secondary mb-5">{t('platformAdmin.deniedHint')}</p>
        <Link to="/">
          <Button variant="soft">{t('platformAdmin.backHome')}</Button>
        </Link>
      </Card>
    </div>
  )
}

/**
 * حماية مسارات /admin: طبقة فوق RequireAuth (الجلسة) تضيف إثبات نوع
 * المستخدم «أدمن منصة» عبر my_platform_admin — وبهذا وحده يعبر
 * الأدمن (قرار مالك 2026-11-28: بلا شرط تحقق بخطوتين). المدرس
 * والمجهول لا يعبران، والأدمن لا يحتاج أي ملف مدرس ليصل إلى لوحته.
 */
export function RequirePlatformAdmin() {
  const { session, loading } = useAuth()
  const location = useLocation()
  const navigationType = useNavigationType()
  const adminQ = useIsPlatformAdmin(Boolean(session))
  const isAdmin = adminQ.data === true

  const gate = adminGateState({
    sessionLoading: loading,
    hasSession: Boolean(session),
    adminPending: adminQ.isPending,
    isAdmin,
  })

  if (gate === 'loading') return <MascotSplash />
  if (gate === 'signed-out') {
    // نفس عقد RequireAuth (3A-949 بند 6): الرئيسية بعد الدخول إلا
    // لفتح بارد على المسار (رابط عميق) فيُعلَّم deepLink
    return (
      <Navigate
        to="/login"
        replace
        state={{ from: location.pathname, deepLink: navigationType === 'POP' }}
      />
    )
  }
  if (gate === 'denied') return <PlatformAdminDenied />
  return <Outlet />
}
