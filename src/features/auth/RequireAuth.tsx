import { Navigate, Outlet, useLocation, useNavigationType } from 'react-router-dom'
import { useAuth } from '../../lib/useAuth'
import { MascotSplash } from '../../components/mascot/MascotLoader'

/**
 * حماية المسارات الداخلية: لا محتوى بلا جلسة Supabase.
 * أثناء فحص الجلسة الأول تُعرض شاشة تحميل بلوجو دُفّي (MascotSplash —
 * أو لوجو الكتاب إن أوقف المالك الماسكوت)؛ وبدون جلسة يُعاد التوجيه
 * إلى /login مع حفظ المسار المطلوب.
 *
 * وجهة ما بعد الدخول (3A-949 بند 6): الرئيسية دائماً — إلا إن كان
 * الوصول لهذا المسار فتحاً بارداً للتطبيق عليه (تنقّل POP الأول:
 * رابط إشعار/رابط مباشر)، فيُعلَّم `deepLink` ليحترمه قرار الهبوط
 * في postLoginTarget؛ أما انتهاء الجلسة أثناء تصفّح داخلي (PUSH)
 * فيهبط بعد الدخول على الرئيسية لا على آخر صفحة.
 */
export function RequireAuth() {
  const { session, loading, configured } = useAuth()
  const location = useLocation()
  const navigationType = useNavigationType()

  if (loading) {
    return <MascotSplash />
  }

  if (!configured || !session) {
    return (
      <Navigate
        to="/login"
        replace
        state={{ from: location.pathname, deepLink: navigationType === 'POP' }}
      />
    )
  }

  return <Outlet />
}
