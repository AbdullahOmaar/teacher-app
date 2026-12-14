import { lazy, Suspense, useEffect, type ReactNode } from 'react'
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { AuthProvider } from './lib/AuthProvider'
import { setErrorReporterTeacher } from './lib/errorReporter'
import { setWebVitalsTeacher } from './lib/webVitals'
import { useCurrentTeacher } from './hooks/useCurrentTeacher'
import { registerRouteLoaders } from './lib/routePrefetch'
import {
  ERROR_LOG_VISIBLE,
  PROVIDER_KEY_SETTINGS_VISIBLE,
  WHATSAPP_SETTINGS_VISIBLE,
} from './lib/v1Hidden'
import { ToastProvider } from './components/ui/Toast'
import { UpdateAlert } from './components/UpdateAlert'
import { AppShell } from './components/layout/AppShell'
import { LoadingState } from './components/ui/states'
import { HomePage } from './features/home/HomePage'
import { LoginPage } from './features/auth/LoginPage'
import { ResetPasswordPage } from './features/auth/ResetPasswordPage'
import { RequireAuth } from './features/auth/RequireAuth'
import { RequirePlatformAdmin } from './features/platform-admin/RequirePlatformAdmin'
import { NotFoundGate } from './features/notfound/NotFoundGate'

/*
 * تقسيم المسارات (Phase 2 — الخطوة 12): كل شاشة غير أولية تُحمَّل كسولاً
 * بـ React.lazy فتخرج في chunk مستقل يُجلب عند أول زيارة فقط.
 * يبقى في الحزمة الأولية عمداً: القشرة (AppShell) + الدخول (أول ما يراه
 * غير المسجّل) + الرئيسية (وجهة ما بعد الدخول) — أصغر سطح إقلاع ممكن
 * بلا أي وميض تحميل في أهم مسارين. باقي الشاشات (الحضور، الطلاب،
 * الفواتير، الفلوس، الدرجات، الجدول، الإعدادات/التصدير/النسخ، البوابة…)
 * كسولة كلها، والثقيلة منها أول المستفيدين.
 * السقوط الموحّد: LoadingState (Skeleton البطاقات من نظام المكونات)،
 * ويظهر داخل منطقة محتوى القشرة فقط فتبقى الترويسة والشريط السفلي ثابتة.
 */
const AttendancePage = lazy(() =>
  import('./features/attendance/AttendancePage').then((m) => ({ default: m.AttendancePage })),
)
const HomeworkPage = lazy(() =>
  import('./features/homework/HomeworkPage').then((m) => ({ default: m.HomeworkPage })),
)
const QuranPage = lazy(() =>
  import('./features/quran/QuranPage').then((m) => ({ default: m.QuranPage })),
)
const AssistantPage = lazy(() =>
  import('./features/assistant/AssistantPage').then((m) => ({ default: m.AssistantPage })),
)
const FeedbackPage = lazy(() =>
  import('./features/feedback/FeedbackPage').then((m) => ({ default: m.FeedbackPage })),
)
const SupportPage = lazy(() =>
  import('./features/support/SupportPage').then((m) => ({ default: m.SupportPage })),
)
const PrivacyPage = lazy(() =>
  import('./features/legal/PrivacyPage').then((m) => ({
    default: m.PrivacyPage,
  })),
)
const AnnouncementsPage = lazy(() =>
  import('./features/support/AnnouncementsPage').then((m) => ({
    default: m.AnnouncementsPage,
  })),
)
const AdminLayout = lazy(() =>
  import('./features/platform-admin/AdminLayout').then((m) => ({
    default: m.AdminLayout,
  })),
)
const AdminDashboardPage = lazy(() =>
  import('./features/platform-admin/pages/DashboardPage').then((m) => ({
    default: m.DashboardPage,
  })),
)
const AdminTeachersPage = lazy(() =>
  import('./features/platform-admin/pages/TeachersPage').then((m) => ({
    default: m.TeachersPage,
  })),
)
const AdminTeacherManagePage = lazy(() =>
  import('./features/platform-admin/pages/TeacherManagePage').then((m) => ({
    default: m.TeacherManagePage,
  })),
)
const AdminPlansPage = lazy(() =>
  import('./features/platform-admin/pages/PlansPage').then((m) => ({
    default: m.PlansPage,
  })),
)
const AdminAuditLogPage = lazy(() =>
  import('./features/platform-admin/pages/AuditLogPage').then((m) => ({
    default: m.AuditLogPage,
  })),
)
const AdminBackupsPage = lazy(() =>
  import('./features/platform-admin/pages/BackupsPage').then((m) => ({
    default: m.BackupsPage,
  })),
)
const AdminSectionsPage = lazy(() =>
  import('./features/platform-admin/PlatformAdminPage').then((m) => ({
    default: m.AdminSectionsPage,
  })),
)
const AdminTeacherProfilePage = lazy(() =>
  import('./features/platform-admin/AdminTeacherProfilePage').then((m) => ({
    default: m.AdminTeacherProfilePage,
  })),
)
const AdminTeamPage = lazy(() =>
  import('./features/platform-admin/pages/TeamPage').then((m) => ({
    default: m.TeamPage,
  })),
)
const StudentsPage = lazy(() =>
  import('./features/students/StudentsPage').then((m) => ({ default: m.StudentsPage })),
)
const StudentDetailPage = lazy(() =>
  import('./features/students/StudentDetailPage').then((m) => ({ default: m.StudentDetailPage })),
)
const GroupsPage = lazy(() =>
  import('./features/groups/GroupsPage').then((m) => ({ default: m.GroupsPage })),
)
const GroupDetailPage = lazy(() =>
  import('./features/groups/GroupDetailPage').then((m) => ({ default: m.GroupDetailPage })),
)
const InvoicesPage = lazy(() =>
  import('./features/invoices/InvoicesPage').then((m) => ({ default: m.InvoicesPage })),
)
const InvoiceDetailPage = lazy(() =>
  import('./features/invoices/InvoiceDetailPage').then((m) => ({ default: m.InvoiceDetailPage })),
)
const SchedulePage = lazy(() =>
  import('./features/schedule/SchedulePage').then((m) => ({ default: m.SchedulePage })),
)
const GradesPage = lazy(() =>
  import('./features/grades/GradesPage').then((m) => ({ default: m.GradesPage })),
)
const AssessmentDetailPage = lazy(() =>
  import('./features/grades/AssessmentDetailPage').then((m) => ({
    default: m.AssessmentDetailPage,
  })),
)
const MoneyPage = lazy(() =>
  import('./features/money/MoneyPage').then((m) => ({ default: m.MoneyPage })),
)
const MoneyMonthPage = lazy(() =>
  import('./features/money/pages/MonthPage').then((m) => ({ default: m.MonthPage })),
)
const MoneyDayPage = lazy(() =>
  import('./features/money/pages/DayPage').then((m) => ({ default: m.DayPage })),
)
const MoneyLedgerPage = lazy(() =>
  import('./features/money/pages/LedgerPage').then((m) => ({ default: m.LedgerPage })),
)
const NotificationsPage = lazy(() =>
  import('./features/notifications/NotificationsPage').then((m) => ({
    default: m.NotificationsPage,
  })),
)
const PortalPage = lazy(() =>
  import('./features/portal/PortalPage').then((m) => ({ default: m.PortalPage })),
)
const ExamPage = lazy(() =>
  import('./features/exams/ExamPage').then((m) => ({ default: m.ExamPage })),
)
const StudentPortalPage = lazy(() =>
  import('./features/student-portal/StudentPortalPage').then((m) => ({
    default: m.StudentPortalPage,
  })),
)
const EnrolPage = lazy(() =>
  import('./features/enrol/EnrolPage').then((m) => ({ default: m.EnrolPage })),
)
const CentrePage = lazy(() =>
  import('./features/centre/CentrePage').then((m) => ({ default: m.CentrePage })),
)
const PortalManagePage = lazy(() =>
  import('./features/portal/PortalManagePage').then((m) => ({ default: m.PortalManagePage })),
)
const SettingsPage = lazy(() =>
  import('./features/settings/SettingsPage').then((m) => ({ default: m.SettingsPage })),
)
const SettingsProfilePage = lazy(() =>
  import('./features/settings/pages/ProfilePage').then((m) => ({ default: m.ProfilePage })),
)
const SettingsAppPage = lazy(() =>
  import('./features/settings/pages/AppSettingsPage').then((m) => ({
    default: m.AppSettingsPage,
  })),
)
const SettingsBrandPage = lazy(() =>
  import('./features/settings/pages/BrandPage').then((m) => ({ default: m.BrandPage })),
)
const SettingsCentresPage = lazy(() =>
  import('./features/settings/pages/CentresPage').then((m) => ({ default: m.CentresPage })),
)
const SettingsTeamPage = lazy(() =>
  import('./features/settings/pages/TeamPage').then((m) => ({ default: m.TeamPage })),
)
const SettingsPlanPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.PlanPage })),
)
const SettingsWhatsAppPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.WhatsAppPage })),
)
const SettingsAssistantKeyPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({
    default: m.AssistantKeyPage,
  })),
)
const SettingsPushPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.PushPage })),
)
const SettingsMascotPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.MascotPage })),
)
const SettingsInstallPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.InstallPage })),
)
const SettingsErrorsPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.ErrorsPage })),
)
const SettingsBookingLinkPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({
    default: m.BookingLinkPage,
  })),
)
const SettingsPrintFontPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({
    default: m.PrintFontPage,
  })),
)
const SettingsAboutPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({ default: m.AboutPage })),
)
const SettingsDeleteAccountPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({
    default: m.DeleteAccountPage,
  })),
)
const SettingsAdvancedPage = lazy(() =>
  import('./features/settings/pages/CardPages').then((m) => ({
    default: m.AdvancedPage,
  })),
)
const ExportPage = lazy(() =>
  import('./features/settings/ExportPage').then((m) => ({ default: m.ExportPage })),
)
const BackupPage = lazy(() =>
  import('./features/settings/BackupPage').then((m) => ({ default: m.BackupPage })),
)
const MorePage = lazy(() =>
  import('./features/settings/MorePage').then((m) => ({ default: m.MorePage })),
)
const ActivityLogPage = lazy(() =>
  import('./features/activity/ActivityLogPage').then((m) => ({ default: m.ActivityLogPage })),
)
const AnalyticsPage = lazy(() =>
  import('./features/analytics/AnalyticsPage').then((m) => ({ default: m.AnalyticsPage })),
)
const AtRiskPage = lazy(() =>
  import('./features/atrisk/AtRiskPage').then((m) => ({ default: m.AtRiskPage })),
)
const PublicProfilePage = lazy(() =>
  import('./features/profile/PublicProfilePage').then((m) => ({
    default: m.PublicProfilePage,
  })),
)
const ProfileManagePage = lazy(() =>
  import('./features/profile/ProfileManagePage').then((m) => ({
    default: m.ProfileManagePage,
  })),
)
const ProfilePostsPage = lazy(() =>
  import('./features/profile/ProfilePostsPage').then((m) => ({
    default: m.ProfilePostsPage,
  })),
)
const ProfileContentPage = lazy(() =>
  import('./features/profile/ProfileContentPage').then((m) => ({
    default: m.ProfileContentPage,
  })),
)
const ProfileRatingsPage = lazy(() =>
  import('./features/profile/ProfileRatingsPage').then((m) => ({
    default: m.ProfileRatingsPage,
  })),
)
/* صفحة 404 لا تُعرَّف هنا: بوابتها (features/notfound/NotFoundGate)
   تحملها كسولاً بنفسها — انظر تعليق مسار `*` العلوي أسفل الشجرة */

/*
 * تسخين الحزم (3A-312 — بند ٢): تسجيل نفس import() الخاص بكل مسار
 * كسول في سجلّ الجلب المقدم (lib/routePrefetch) — عناصر التنقّل
 * (صفوف «المزيد» وتبويبات الشريط السفلي) تُسخّن وجهتها عند بدء اللمس،
 * وصفحة «المزيد» تُسخّن وجهاتها كلها عند الخمول، فلا تدفع أول ضغطة
 * ثمن الجلب والتحليل. نفس محمّلات الصفحات العامة (البوابات/الامتحان/
 * الحجز) غير مسجّلة عمداً: لا تُفتح من تنقّل داخلي.
 */
registerRouteLoaders({
  '/attendance': () => import('./features/attendance/AttendancePage'),
  '/homework': () => import('./features/homework/HomeworkPage'),
  '/quran': () => import('./features/quran/QuranPage'),
  '/assistant': () => import('./features/assistant/AssistantPage'),
  '/feedback': () => import('./features/feedback/FeedbackPage'),
  '/support': () => import('./features/support/SupportPage'),
  '/announcements': () => import('./features/support/AnnouncementsPage'),
  '/students': () => import('./features/students/StudentsPage'),
  '/groups': () => import('./features/groups/GroupsPage'),
  '/invoices': () => import('./features/invoices/InvoicesPage'),
  '/schedule': () => import('./features/schedule/SchedulePage'),
  '/grades': () => import('./features/grades/GradesPage'),
  '/money': () => import('./features/money/MoneyPage'),
  '/money/month': () => import('./features/money/pages/MonthPage'),
  '/money/day': () => import('./features/money/pages/DayPage'),
  '/money/ledger': () => import('./features/money/pages/LedgerPage'),
  '/notifications': () => import('./features/notifications/NotificationsPage'),
  '/settings': () => import('./features/settings/SettingsPage'),
  '/settings/profile': () => import('./features/settings/pages/ProfilePage'),
  '/profile': () => import('./features/settings/pages/ProfilePage'),
  '/settings/app': () => import('./features/settings/pages/AppSettingsPage'),
  '/settings/brand': () => import('./features/settings/pages/BrandPage'),
  '/settings/centres': () => import('./features/settings/pages/CentresPage'),
  '/settings/team': () => import('./features/settings/pages/TeamPage'),
  '/settings/plan': () => import('./features/settings/pages/CardPages'),
  '/settings/whatsapp': () => import('./features/settings/pages/CardPages'),
  '/settings/assistant-key': () => import('./features/settings/pages/CardPages'),
  '/settings/push': () => import('./features/settings/pages/CardPages'),
  '/settings/mascot': () => import('./features/settings/pages/CardPages'),
  '/settings/install': () => import('./features/settings/pages/CardPages'),
  '/settings/errors': () => import('./features/settings/pages/CardPages'),
  '/settings/booking-link': () => import('./features/settings/pages/CardPages'),
  '/settings/print-font': () => import('./features/settings/pages/CardPages'),
  '/settings/about': () => import('./features/settings/pages/CardPages'),
  '/settings/delete-account': () => import('./features/settings/pages/CardPages'),
  '/settings/advanced': () => import('./features/settings/pages/CardPages'),
  '/export': () => import('./features/settings/ExportPage'),
  '/backup': () => import('./features/settings/BackupPage'),
  '/more': () => import('./features/settings/MorePage'),
  '/activity-log': () => import('./features/activity/ActivityLogPage'),
  '/analytics': () => import('./features/analytics/AnalyticsPage'),
  '/at-risk': () => import('./features/atrisk/AtRiskPage'),
  '/portal-links': () => import('./features/portal/PortalManagePage'),
  '/profile-page': () => import('./features/profile/ProfileManagePage'),
})

/** غلاف Suspense بسقوط Skeleton الموحّد — يُستخدم لكل مسار كسول */
function LazyRoute({ children }: { children: ReactNode }) {
  return <Suspense fallback={<LoadingState />}>{children}</Suspense>
}

// إعدادات الكاش (3A-296، بعد إصلاح خريطة الإبطال PAT-1): staleTime
// ‏30 ثانية آمن الآن لأن كل طفرة تُبطل الوحدات المشتقة منها مركزياً
// (lib/invalidate) — التنقّل بين الشاشات خلال النافذة يعيد استخدام
// الكاش بدل إعادة جلب كل شيء عند كل تركيب (السلوك القديم staleTime=0
// كان سبباً رئيسياً في تضخّم عدد الطلبات). retry مرة واحدة يقلّل
// إعادة محاولات الشبكة المتقطعة بلا إخفاء للأخطاء الحقيقية.
// سياسة إعادة المحاولة (توحيد موثق 3A-383 لملاحظة مراجعة #11 عن تفاوت
// الصفحات): الافتراضي للمصادَق retry:1، والطفرات retry:0 دائماً؛
// والاستثناء الوحيد المقصود هو أسطح التوكنات العامة (بوابة ولي الأمر
// وبوابة الطالب والامتحان العام والتسجيل) بـ retry:false — رمز
// خاطئ/منتهٍ لن يتصلّح بإعادة المحاولة، والتكرار هناك يضخّم الحمل
// ويؤخّر رسالة الانتهاء الواضحة. أي سطح جديد يختار من هذين بوعي.
const queryClient = new QueryClient({
  defaultOptions: {
    queries: { staleTime: 30_000, retry: 1 },
    mutations: { retry: 0 },
  },
})

/**
 * جسر سياق مُرسِل الأخطاء (مهمة 11 — فجوة 21): حدّ الخطأ يعمل خارج
 * المزوّدات فلا يعرف المدرس؛ هذا الجسر الصامت يضبط سياقه كلما حُلّت
 * الهوية، فتصل البلاغات مرتبطة بحسابها (أو بلا سياق قبل الحلّ).
 */
function ErrorReporterTeacherBridge() {
  const teacher = useCurrentTeacher()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : null
  useEffect(() => {
    setErrorReporterTeacher(teacherId)
    setWebVitalsTeacher(teacherId)
  }, [teacherId])
  return null
}

export default function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <ErrorReporterTeacherBridge />
        {/* ألرت التحديث الثابت (3A-903): خارج المسارات عند الجذر حتى
            يظهر قبل الدخول وبعده — انظر components/UpdateAlert */}
        <UpdateAlert />
        <ToastProvider>
        <BrowserRouter>
          <Routes>
            <Route path="/login" element={<LoginPage />} />
            <Route path="/reset-password" element={<ResetPasswordPage />} />
            <Route
              path="/privacy"
              element={
                <LazyRoute>
                  <PrivacyPage />
                </LazyRoute>
              }
            />
            {/* بوابة ولي الأمر: صفحة عامة بلا جلسة مدرس — الاعتماد هو
                الرابط الموقّع في الاستعلام (?student=&t=) عبر RPC فقط */}
            <Route
              path="/portal"
              element={
                <LazyRoute>
                  <PortalPage />
                </LazyRoute>
              }
            />
            <Route
              path="/portal/:studentId"
              element={
                <LazyRoute>
                  <PortalPage />
                </LazyRoute>
              }
            />
            {/* الامتحان الإلكتروني: صفحة عامة بلا جلسة — الاعتماد هو
                رابط الامتحان الموقّع (?t=) + كود الطالب عبر RPC فقط */}
            <Route
              path="/exam"
              element={
                <LazyRoute>
                  <ExamPage />
                </LazyRoute>
              }
            />
            {/* بوابة الطالب: صفحة عامة بلا جلسة — الاعتماد هو رابط
                الطالب الموقّع (?t=) وحده عبر RPC قراءة فقط */}
            <Route
              path="/student-portal"
              element={
                <LazyRoute>
                  <StudentPortalPage />
                </LazyRoute>
              }
            />
            {/* صفحة الحجز العامة: بلا جلسة — الاعتماد هو رابط السنتر
                (?t=) وحده عبر دالتي RPC مقيدتين، والطلبات تهبط في
                قوائم انتظار المجموعات بمصدر «صفحة الحجز» (0019) */}
            <Route
              path="/book"
              element={
                <LazyRoute>
                  <EnrolPage />
                </LazyRoute>
              }
            />
            {/* صفحة السنتر العامة (مهمة 12 — ج10-4): بلا جلسة — نفس رمز
                رابط الحجز ونفس الـRPC المقيدة، قراءة تعريفية فقط وزرها
                ينقل لصفحة الحجز بنفس الرمز */}
            <Route
              path="/centre"
              element={
                <LazyRoute>
                  <CentrePage />
                </LazyRoute>
              }
            />
            {/* صفحة المدرّس الشخصية العامة (0074 — 3A-929): بلا جلسة —
                الاعتماد هو السلاج وحده عبر RPC مقيدة الحقول؛ لا تظهر
                إلا لصفحة ظاهرة + مستحقة برو، وزر حجزها ينقل لصفحة
                الحجز بمسار السلاج ‎/book?p=<slug>‎ */}
            <Route
              path="/t/:slug"
              element={
                <LazyRoute>
                  <PublicProfilePage />
                </LazyRoute>
              }
            />
            <Route element={<RequireAuth />}>
            {/* لوحة أدمن المنصة (مهمة 17 — 0055): داخل الجلسة لكن بره
                قشرة المدرس تماماً — نوع مستخدم مستقل بلوحته الخاصة،
                وبوابتها RequirePlatformAdmin تثبت صفة الأدمن عبر RPC
                فوق جلسة RequireAuth؛ لا ملف مدرس مطلوب ولا شاشة مدرس
                تُفتح من هنا */}
            <Route element={<RequirePlatformAdmin />}>
              <Route
                path="admin"
                element={
                  <LazyRoute>
                    <AdminLayout />
                  </LazyRoute>
                }
              >
                <Route
                  index
                  element={
                    <LazyRoute>
                      <AdminDashboardPage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="teachers"
                  element={
                    <LazyRoute>
                      <AdminTeachersPage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="teachers/:teacherId"
                  element={
                    <LazyRoute>
                      <AdminTeacherManagePage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="plans"
                  element={
                    <LazyRoute>
                      <AdminPlansPage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="audit"
                  element={
                    <LazyRoute>
                      <AdminAuditLogPage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="sections"
                  element={
                    <LazyRoute>
                      <AdminSectionsPage />
                    </LazyRoute>
                  }
                />
                {/* ملف مدرس لحساب الأدمن — نفس حقول إعداد الحساب، بلا أي
                    أزرار دخول اجتماعي (قرار المالك 2026-12-13) */}
                <Route
                  path="profile"
                  element={
                    <LazyRoute>
                      <AdminTeacherProfilePage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="backups"
                  element={
                    <LazyRoute>
                      <AdminBackupsPage />
                    </LazyRoute>
                  }
                />
                <Route
                  path="team"
                  element={
                    <LazyRoute>
                      <AdminTeamPage />
                    </LazyRoute>
                  }
                />
              </Route>
            </Route>
            <Route element={<AppShell />}>
              <Route index element={<HomePage />} />
              <Route
                path="attendance"
                element={
                  <LazyRoute>
                    <AttendancePage />
                  </LazyRoute>
                }
              />
              <Route
                path="homework"
                element={
                  <LazyRoute>
                    <HomeworkPage />
                  </LazyRoute>
                }
              />
              <Route
                path="quran"
                element={
                  <LazyRoute>
                    <QuranPage />
                  </LazyRoute>
                }
              />
              <Route
                path="assistant"
                element={
                  <LazyRoute>
                    <AssistantPage />
                  </LazyRoute>
                }
              />
              <Route
                path="feedback"
                element={
                  <LazyRoute>
                    <FeedbackPage />
                  </LazyRoute>
                }
              />
              <Route
                path="support"
                element={
                  <LazyRoute>
                    <SupportPage />
                  </LazyRoute>
                }
              />
              <Route
                path="announcements"
                element={
                  <LazyRoute>
                    <AnnouncementsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="students"
                element={
                  <LazyRoute>
                    <StudentsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="students/:id"
                element={
                  <LazyRoute>
                    <StudentDetailPage />
                  </LazyRoute>
                }
              />
              <Route
                path="invoices"
                element={
                  <LazyRoute>
                    <InvoicesPage />
                  </LazyRoute>
                }
              />
              <Route
                path="invoices/:id"
                element={
                  <LazyRoute>
                    <InvoiceDetailPage />
                  </LazyRoute>
                }
              />
              <Route
                path="more"
                element={
                  <LazyRoute>
                    <MorePage />
                  </LazyRoute>
                }
              />
              <Route
                path="schedule"
                element={
                  <LazyRoute>
                    <SchedulePage />
                  </LazyRoute>
                }
              />
              <Route
                path="groups"
                element={
                  <LazyRoute>
                    <GroupsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="groups/:id"
                element={
                  <LazyRoute>
                    <GroupDetailPage />
                  </LazyRoute>
                }
              />
              <Route
                path="grades"
                element={
                  <LazyRoute>
                    <GradesPage />
                  </LazyRoute>
                }
              />
              {/* (MR-D134) لينك /assessments (القائمة) كان بيفتح صفحة
                  «الرابط ده مش موجود» — تحويل مباشر لصفحة الامتحانات والدرجات */}
              <Route path="assessments" element={<Navigate to="/grades" replace />} />
              <Route
                path="assessments/:id"
                element={
                  <LazyRoute>
                    <AssessmentDetailPage />
                  </LazyRoute>
                }
              />
              <Route
                path="money"
                element={
                  <LazyRoute>
                    <MoneyPage />
                  </LazyRoute>
                }
              />
              {/* أقسام المال الفرعية (فهرس + صفحات مستقلة — قاعدة
                  الإعدادات MR-D28 مطبّقة على المال بأمر المالك
                  2026-11-30: الشهر / اليوم والخزنة / دفتر السنتر) */}
              <Route
                path="money/month"
                element={
                  <LazyRoute>
                    <MoneyMonthPage />
                  </LazyRoute>
                }
              />
              <Route
                path="money/day"
                element={
                  <LazyRoute>
                    <MoneyDayPage />
                  </LazyRoute>
                }
              />
              <Route
                path="money/ledger"
                element={
                  <LazyRoute>
                    <MoneyLedgerPage />
                  </LazyRoute>
                }
              />
              <Route
                path="notifications"
                element={
                  <LazyRoute>
                    <NotificationsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="export"
                element={
                  <LazyRoute>
                    <ExportPage />
                  </LazyRoute>
                }
              />
              <Route
                path="backup"
                element={
                  <LazyRoute>
                    <BackupPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings"
                element={
                  <LazyRoute>
                    <SettingsPage />
                  </LazyRoute>
                }
              />
              {/* أقسام الإعدادات صفحات مستقلة (حكم المالك 2026-11-28 —
                  MR-D28): كل قسم بمساره تحت /settings، بلا أكورديون */}
              {/* قسم «حسابي» أُلغي (أمر مالك 2026-11-30): محتواه كان
                  مكرراً أو منقولاً للصفحة الشخصية — الرابط العميق القديم
                  يحوّل لفهرس الإعدادات بدل صفحة ميتة */}
              <Route
                path="settings/account"
                element={<Navigate to="/settings" replace />}
              />
              {/* (طلب المالك 2026-12-11 3:25) صفحة البروفايل مستقلة على
                  /profile — مش تحت /settings. المسار القديم يتحوّل. */}
              <Route
                path="profile"
                element={
                  <LazyRoute>
                    <SettingsProfilePage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/profile"
                element={<Navigate to="/profile" replace />}
              />
              <Route
                path="settings/app"
                element={
                  <LazyRoute>
                    <SettingsAppPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/brand"
                element={
                  <LazyRoute>
                    <SettingsBrandPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/centres"
                element={
                  <LazyRoute>
                    <SettingsCentresPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/team"
                element={
                  <LazyRoute>
                    <SettingsTeamPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/plan"
                element={
                  <LazyRoute>
                    <SettingsPlanPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/whatsapp"
                element={
                  WHATSAPP_SETTINGS_VISIBLE ? (
                    <LazyRoute>
                      <SettingsWhatsAppPage />
                    </LazyRoute>
                  ) : (
                    // بند مالك 2026-12-01 (30): السطح مخفي في v1 —
                    // المسار المباشر يرجع للفهرس (انظر lib/v1Hidden)
                    <Navigate to="/settings" replace />
                  )
                }
              />
              <Route
                path="settings/assistant-key"
                element={
                  PROVIDER_KEY_SETTINGS_VISIBLE ? (
                    <LazyRoute>
                      <SettingsAssistantKeyPage />
                    </LazyRoute>
                  ) : (
                    // بند مالك 2026-12-01 (31): BYOK مخفي في v1
                    <Navigate to="/settings" replace />
                  )
                }
              />
              <Route
                path="settings/push"
                element={
                  <LazyRoute>
                    <SettingsPushPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/mascot"
                element={
                  <LazyRoute>
                    <SettingsMascotPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/install"
                element={
                  <LazyRoute>
                    <SettingsInstallPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/errors"
                element={
                  ERROR_LOG_VISIBLE ? (
                    <LazyRoute>
                      <SettingsErrorsPage />
                    </LazyRoute>
                  ) : (
                    // بند مالك 2026-12-01 (33): سجل الأخطاء مخفي من
                    // المدرّس في v1 — المسار المباشر يرجع للفهرس
                    // (انظر lib/v1Hidden)
                    <Navigate to="/settings" replace />
                  )
                }
              />
              <Route
                path="settings/booking-link"
                element={
                  <LazyRoute>
                    <SettingsBookingLinkPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/print-font"
                element={
                  <LazyRoute>
                    <SettingsPrintFontPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/about"
                element={
                  <LazyRoute>
                    <SettingsAboutPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/delete-account"
                element={
                  <LazyRoute>
                    <SettingsDeleteAccountPage />
                  </LazyRoute>
                }
              />
              <Route
                path="settings/advanced"
                element={
                  <LazyRoute>
                    <SettingsAdvancedPage />
                  </LazyRoute>
                }
              />
              <Route
                path="portal-links"
                element={
                  <LazyRoute>
                    <PortalManagePage />
                  </LazyRoute>
                }
              />
              {/* إدارة الصفحة الشخصية (0074 — 3A-929): أربع شاشات
                  مستقلة تحت الإعدادات — بيانات/ظهور، منشورات، محتوى،
                  تقييمات (لا صفحة مجمّعة طويلة) */}
              <Route
                path="profile-page"
                element={
                  <LazyRoute>
                    <ProfileManagePage />
                  </LazyRoute>
                }
              />
              <Route
                path="profile-page/posts"
                element={
                  <LazyRoute>
                    <ProfilePostsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="profile-page/content"
                element={
                  <LazyRoute>
                    <ProfileContentPage />
                  </LazyRoute>
                }
              />
              <Route
                path="profile-page/ratings"
                element={
                  <LazyRoute>
                    <ProfileRatingsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="activity-log"
                element={
                  <LazyRoute>
                    <ActivityLogPage />
                  </LazyRoute>
                }
              />
              <Route
                path="analytics"
                element={
                  <LazyRoute>
                    <AnalyticsPage />
                  </LazyRoute>
                }
              />
              <Route
                path="at-risk"
                element={
                  <LazyRoute>
                    <AtRiskPage />
                  </LazyRoute>
                }
              />
            </Route>
            </Route>
            {/* catch-all وحيد واعٍ بالجلسة (إصلاح 3A-331): كان هنا
                مساران `*` متنافسان — هذا وآخر متداخل داخل فرع
                RequireAuth>AppShell أُزيل — فكان RequireAuth يبتلع
                المسار المجهول لغير المسجّل ويحوّله إلى /login قبل
                رسم أي 404. البوابة الواحدة هنا لا تُبلَغ إلا لمسار
                لم يطابق أي مسار معروف (المسارات المعروفة أعلى درجة
                من `*` فتُحسم أولاً: الداخلية منها عبر RequireAuth
                وتحويله إلى /login محفوظ، والعامة كما هي)، وداخلها:
                تحميل الجلسة → MascotSplash، بلا جلسة → 404 منفردة،
                بجلسة → 404 داخل القشرة */}
            <Route path="*" element={<NotFoundGate />} />
          </Routes>
        </BrowserRouter>
        </ToastProvider>
      </AuthProvider>
    </QueryClientProvider>
  )
}
