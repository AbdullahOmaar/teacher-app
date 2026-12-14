import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/router/app_shell.dart';
import 'package:mister/core/router/deep_link.dart';
import 'package:mister/core/router/link_state_view.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/features/activity/ui/activity_view.dart';
import 'package:mister/features/attendance/ui/attendance_picker_view.dart';
import 'package:mister/features/attendance/ui/attendance_session_view.dart';
import 'package:mister/features/auth/ui/login_view.dart';
import 'package:mister/features/analytics/ui/analytics_view.dart';
import 'package:mister/features/assistant/ui/assistant_key_view.dart';
import 'package:mister/features/assistant/ui/assistant_view.dart';
import 'package:mister/features/atrisk/ui/atrisk_view.dart';
import 'package:mister/features/backup/ui/backup_view.dart';
import 'package:mister/features/enrol/ui/enrol_view.dart';
import 'package:mister/features/entitlements/ui/feature_gate.dart';
import 'package:mister/features/feedback/ui/feedback_view.dart';
import 'package:mister/features/finance/ui/invoice_detail_view.dart';
import 'package:mister/features/finance/ui/invoices_view.dart';
import 'package:mister/features/gallery/ui/gallery_view.dart';
import 'package:mister/features/grades/ui/assessment_detail_view.dart';
import 'package:mister/features/grades/ui/grades_list_view.dart';
import 'package:mister/features/homework/ui/homework_view.dart';
import 'package:mister/features/export/ui/export_view.dart';
import 'package:mister/features/groups/ui/group_members_view.dart';
import 'package:mister/features/groups/ui/group_waitlist_view.dart';
import 'package:mister/features/groups/ui/groups_list_view.dart';
import 'package:mister/features/home/ui/home_view.dart';
import 'package:mister/features/notfound/ui/not_found_view.dart';
import 'package:mister/features/notifications/ui/notifications_view.dart';
import 'package:mister/features/plan/ui/plan_view.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_pages.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/ui/exam_view.dart';
import 'package:mister/features/portal/ui/portal_manage_view.dart';
import 'package:mister/features/portal/ui/portal_mode_view.dart';
import 'package:mister/features/profile/ui/profile_content_view.dart';
import 'package:mister/features/profile/ui/profile_manage_view.dart';
import 'package:mister/features/profile/ui/profile_owner_view.dart';
import 'package:mister/features/profile/ui/profile_posts_view.dart';
import 'package:mister/features/profile/ui/profile_ratings_view.dart';
import 'package:mister/features/profile/ui/public_profile_view.dart';
import 'package:mister/features/quran/ui/quran_view.dart';
import 'package:mister/features/schedule/ui/schedule_view.dart';
import 'package:mister/features/support/ui/announcements_view.dart';
import 'package:mister/features/support/ui/support_view.dart';
import 'package:mister/features/finance/ui/money_day_view.dart';
import 'package:mister/features/finance/ui/money_index_view.dart';
import 'package:mister/features/finance/ui/money_ledger_view.dart';
import 'package:mister/features/finance/ui/money_month_view.dart';
import 'package:mister/features/settings/ui/settings_about_view.dart';
import 'package:mister/features/settings/ui/settings_delete_account_view.dart';import 'package:mister/features/settings/ui/settings_app_view.dart';
import 'package:mister/features/settings/ui/settings_booking_link_view.dart';
import 'package:mister/features/settings/ui/settings_brand_view.dart';
import 'package:mister/features/settings/ui/settings_mascot_view.dart';
import 'package:mister/features/settings/ui/settings_print_font_view.dart';
import 'package:mister/features/settings/ui/settings_push_view.dart';
import 'package:mister/features/settings/ui/advanced_settings_view.dart';
import 'package:mister/features/settings/ui/centres_view.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/features/legal/ui/privacy_view.dart';
import 'package:mister/features/settings/ui/more_view.dart';
import 'package:mister/features/students/ui/student_detail_view.dart';
import 'package:mister/features/students/ui/students_list_view.dart';
import 'package:mister/features/error_log/ui/error_log_view.dart';
import 'package:mister/features/students/import/ui/student_import_view.dart';
import 'package:mister/features/team/ui/team_view.dart';
import 'package:mister/main.dart';

/// جدول التنقّل — عقود F1-T1 v1.1 (§6). المسارات مطابقة لأسماء موديولز الويب.
/// شاشات القلب الحقيقية من الخط ب (F1-T3/F1-T6) داخل قشرة سفلية بلا «المزيد»؛
/// الدخول (F1-T5) والحضور (F1-T7) صارا حقيقيين — وحارس الجلسة
/// (SessionGuard) يوجّه غير المسجّل للدخول والمسجّل بعيدًا عنه.
/// النسخة الحيّة الحالية من الموجّه — يضبطها [appRouterProvider] عند
/// إنشائه ويصفّرها عند إتلاف النسخة نفسها. جسر قراءة فقط لمُرسِل سجل
/// الأخطاء (F3-T16): المُرسِل يُبنى في `bootstrap` قبل الشجرة فلا يملك
/// `Ref`، ومحلّله كسول — لا يُستدعى إلا عند إبلاغ فعلي، أي بعد إقلاع
/// التطبيق ووجود الموجّه. قبل أول إنشاء (أو بعد الإتلاف) يبقى `null`
/// فيصل البلاغ بلا مسار، كما يسمح عقد المُرسِل أصلًا.
GoRouter? _liveAppRouter;

/// الموجّه الحيّ الحالي إن أُنشئ، وإلا `null`.
GoRouter? get liveAppRouter => _liveAppRouter;

final appRouterProvider = Provider<GoRouter>((ref) {
  // رابط عميق عند الإقلاع (بوابة/امتحان/تعيين كلمة سر) يفتح سطحه
  // مباشرة بدل السبلاش؛ غيره يبدأ بالسبلاش كالمعتاد.
  final platformRoute =
      WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  final deepLink = parseDeepLink(platformRoute);
  final router = createAppRouter(
    ref.watch(sessionGuardProvider),
    initialLocation: deepLink?.location ?? '/splash',
  );
  _liveAppRouter = router;
  ref.onDispose(() {
    if (identical(_liveAppRouter, router)) _liveAppRouter = null;
  });
  return router;
});

GoRouter createAppRouter(
  SessionGuard guard, {
  String initialLocation = '/splash',
}) =>
    GoRouter(
      initialLocation: initialLocation,
      refreshListenable: guard,
      redirect: (context, state) => guard.redirect(state.uri.toString()),
      // أي مسار مجهول يرسم صفحة 404 المصممة (مرآة NotFoundPage في الويب).
      errorBuilder: (context, state) => const NotFoundView(),
      routes: [
        GoRoute(
          path: '/splash',
          builder: (context, state) => const _SplashGate(),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginView(),
        ),
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              AppShell(navigationShell: navigationShell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) => const HomeView(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/students',
                  builder: (context, state) => const StudentsListView(),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => StudentDetailView(
                        studentId: state.pathParameters['id']!,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/invoices',
                  builder: (context, state) => const InvoicesView(),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => InvoiceDetailView(
                        invoiceId: state.pathParameters['id']!,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                // «المزيد» — مرآة `/more` في الويب: وجهة التبويب الرابع في
                // قشرة الويب، وبداخلها «المجموعات» و«الجدول» كتبويبات فرعية
                // (نفس `resolveRoute` في الويب). صف واحد فيها («المصروفات
                // والأرباح») مؤجّل حتى تصل شاشته — التفصيل في `MoreView`.
                GoRoute(
                  path: '/more',
                  builder: (context, state) => const MoreView(),
                ),
                GoRoute(
                  path: '/settings',
                  builder: (context, state) => const SettingsView(),
                ),
                GoRoute(
                  path: '/settings/assistant-key',
                  builder: (context, state) => const AssistantKeyView(),
                ),
                GoRoute(
                  path: '/settings/team',
                  builder: (context, state) => const FeatureGate(
                    featureKey: 'team_accounts',
                    standalone: true,
                    child: TeamView(),
                  ),
                ),
                GoRoute(
                  path: '/settings/plan',
                  builder: (context, state) => const PlanView(),
                ),
                GoRoute(
                  path: '/settings/centres',
                  builder: (context, state) => const FeatureGate(
                    featureKey: 'multi_centre',
                    standalone: true,
                    child: CentresView(),
                  ),
                ),
                GoRoute(
                  path: '/settings/app',
                  builder: (context, state) => const SettingsAppView(),
                ),
                GoRoute(
                  path: '/settings/booking-link',
                  builder: (context, state) => const FeatureGate(
                    featureKey: 'booking_page',
                    standalone: true,
                    child: SettingsBookingLinkView(),
                  ),
                ),
                GoRoute(
                  path: '/settings/brand',
                  builder: (context, state) => const SettingsBrandView(),
                ),
                GoRoute(
                  path: '/settings/mascot',
                  builder: (context, state) => const SettingsMascotView(),
                ),
                GoRoute(
                  path: '/settings/print-font',
                  builder: (context, state) => const SettingsPrintFontView(),
                ),
                GoRoute(
                  path: '/settings/about',
                  builder: (context, state) => const SettingsAboutView(),
                ),
                GoRoute(
                  path: '/settings/push',
                  builder: (context, state) => const SettingsPushView(),
                ),
                GoRoute(
                  path: '/settings/advanced',
                  builder: (context, state) => const AdvancedSettingsView(),
                ),
                // «حذف الحساب» — مرآة `/settings/delete-account` في الويب:
                // تُوصل من «منطقة الخطر» جوّا «إعدادات متقدمة».
                GoRoute(
                  path: '/settings/delete-account',
                  builder: (context, state) =>
                      const SettingsDeleteAccountView(),
                ),
                // مسارات ويب ألغاها المالك أو خفاها في v1 — تحويل
                // لفهرس الإعدادات بدل صفحة ميتة (نفس سلوك App.tsx).
                // صفحة المدرّس الحالي — مرآة `/profile` في الويب،
                // والرابط القديم `/settings/profile` بيحوّل لها.
                GoRoute(
                  path: '/profile',
                  builder: (context, state) => const ProfileOwnerView(),
                ),
                GoRoute(
                  path: '/settings/profile',
                  redirect: (context, state) => '/profile',
                ),
                GoRoute(
                  path: '/settings/account',
                  redirect: (context, state) => '/settings',
                ),
                GoRoute(
                  path: '/settings/whatsapp',
                  redirect: (context, state) => '/settings',
                ),
                GoRoute(
                  path: '/settings/errors',
                  builder: (context, state) => const ErrorLogView(),
                ),
                // «تصدير واستيراد» — مرآة `/export` في الويب: تصل من فهرس
                // الإعدادات، وتبقى داخل القشرة (تبويب «المزيد»).
                GoRoute(
                  path: '/export',
                  builder: (context, state) => const ExportView(),
                ),
                GoRoute(
                  path: '/groups',
                  builder: (context, state) => const GroupsListView(),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => GroupMembersView(
                        groupId: state.pathParameters['id']!,
                      ),
                      routes: [
                        GoRoute(
                          path: 'waitlist',
                          builder: (context, state) => GroupWaitlistView(
                            groupId: state.pathParameters['id']!,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                GoRoute(
                  path: '/schedule',
                  builder: (context, state) => const ScheduleView(),
                ),
              ],
            ),
          ],
        ),
        // منتقي حصة الحضور (مزامنة الويب `/attendance`): تاريخ + حصص
        // اليوم، واختيار حصة يفتح شاشتها أدناه. المدخل من قسم
        // «التدريس» في الرئيسية (لا تبويب خامس).
        GoRoute(
          path: '/attendance',
          builder: (context, state) => const FeatureGate(
            featureKey: 'attendance',
            standalone: true,
            child: AttendancePickerView(),
          ),
        ),
        GoRoute(
          path: '/attendance/:sessionId',
          builder: (context, state) => FeatureGate(
            featureKey: 'attendance',
            standalone: true,
            child: AttendanceSessionView(
              sessionId: state.pathParameters['sessionId']!,
            ),
          ),
        ),
        GoRoute(
          path: '/privacy',
          builder: (context, state) => const PrivacyView(),
        ),
        GoRoute(
          path: '/gallery',
          builder: (context, state) => const GalleryView(),
        ),
        // F2-T2 — التدريس الموسّع (عقود v2.0 §8-6): خارج القشرة،
        // والدخول إليها من قسم «التدريس» في الرئيسية (لا تبويب خامس).
        GoRoute(
          path: '/homework',
          builder: (context, state) => const FeatureGate(
            featureKey: 'homework',
            standalone: true,
            child: HomeworkView(),
          ),
        ),
        GoRoute(
          path: '/grades',
          builder: (context, state) => const FeatureGate(
            featureKey: 'grades',
            standalone: true,
            child: GradesListView(),
          ),
          routes: [
            GoRoute(
              path: ':id',
              builder: (context, state) => FeatureGate(
                featureKey: 'grades',
                standalone: true,
                child: AssessmentDetailView(
                  assessmentId: state.pathParameters['id']!,
                ),
              ),
            ),
          ],
        ),
        // الحفظ والقرآن (مزامنة الويب 2026-12-10): سطح نايم بصفحة
        // تشويق «قريبًا» مصممة كما الويب — خارج القشرة، والدخول إليه
        // من قسم «التدريس» في الرئيسية (لا تبويب خامس).
        GoRoute(
          path: '/quran',
          builder: (context, state) => const QuranView(),
        ),
        GoRoute(
          path: '/at-risk',
          builder: (context, state) => const FeatureGate(
            featureKey: 'at_risk',
            standalone: true,
            child: AtRiskView(),
          ),
        ),
        GoRoute(
          path: '/activity',
          builder: (context, state) => const FeatureGate(
            featureKey: 'activity_log',
            standalone: true,
            child: ActivityView(),
          ),
        ),
        // F2-T3 — المؤشرات والمساعد (عقود v2.0 §8-6): خارج القشرة،
        // والدخول إليها من الإعدادات (لا تبويب خامس).
        GoRoute(
          path: '/analytics',
          builder: (context, state) => const FeatureGate(
            featureKey: 'analytics',
            standalone: true,
            child: AnalyticsView(),
          ),
        ),
        GoRoute(
          path: '/notifications',
          builder: (context, state) => const FeatureGate(
            featureKey: 'notifications',
            standalone: true,
            child: NotificationsView(),
          ),
        ),
        GoRoute(
          path: '/assistant',
          builder: (context, state) => const FeatureGate(
            featureKey: 'ai_assistant',
            standalone: true,
            child: AssistantView(),
          ),
        ),
        // F3-T2 — شاشة مفتاح مزوّد المساعد في الإعدادات (عقود v3.1
        // §9-1): خارج القشرة، والدخول إليها من الإعدادات ومن بطاقة
        // «بلا مفتاح» في الشات (لا تبويب خامس).
        // F3-T10 — إدارة الفريق (عقود v3.6 §9-8): خارج القشرة،
        // والدخول إليها من الإعدادات (لا تبويب خامس).
        GoRoute(
          path: '/feedback',
          builder: (context, state) => const FeatureGate(
            featureKey: 'feedback',
            standalone: true,
            child: FeedbackView(),
          ),
        ),
        // F3-T8 — إعلانات المنصة والدعم (عقود v3.0 §9-5): خارج القشرة،
        // والدخول من الإعدادات (نفس انحراف #142 الموثّق: الويب يدخل
        // من قائمة «المزيد» — والموبايل بلا صفحة «المزيد»).
        GoRoute(
          path: '/announcements',
          builder: (context, state) => const FeatureGate(
            featureKey: 'announcements',
            standalone: true,
            child: AnnouncementsView(),
          ),
        ),
        GoRoute(
          path: '/support',
          builder: (context, state) => const FeatureGate(
            featureKey: 'support',
            standalone: true,
            child: SupportView(),
          ),
        ),
        // F3-T9 — إدارة رابط التسجيل/الحجز (عقود v3.0 §9-7): خارج
        // القشرة، والدخول إليها من الإعدادات (لا تبويب خامس).
        GoRoute(
          path: '/enrol',
          builder: (context, state) => const EnrolView(),
        ),
        // إدارة روابط البوابة (مطابقة الويب /portal-links): خارج
        // القشرة، والدخول إليها من الإعدادات (لا تبويب خامس).
        GoRoute(
          path: '/portal-links',
          builder: (context, state) => const FeatureGate(
            featureKey: 'portal_links',
            standalone: true,
            child: PortalManageView(),
          ),
        ),
        // وضع البوابات (F2-T5b — عقود v2.1 §8-6): خارج القشرة (بلا تبويبات).
        // شكل الرابط مرآة الويب: ولي أمر `?student=<uuid>&t=<token>`،
        // طالب `?t=<token>`؛ ومعامل `role` الصريح يغلّب عند وجوده.
        GoRoute(
          path: '/portal-mode',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            final roleParam = params['role'];
            final role = roleParam == 'student'
                ? PortalAccountRole.student
                : roleParam == 'guardian'
                    ? PortalAccountRole.guardian
                    : params['student'] != null
                        ? PortalAccountRole.guardian
                        : PortalAccountRole.student;
            return PortalModeView(
              role: role,
              studentId: params['student'],
              rawToken: params['t'],
            );
          },
        ),
        // أداء الامتحان (F2-T5b — عقود v2.1 §8-6): التوكن الخام في المسار.
        GoRoute(
          path: '/exam/:token',
          builder: (context, state) =>
              ExamView(rawToken: state.pathParameters['token']!),
        ),
        // أشكال روابط الويب العامة حرفيًا (روابط عميقة — مزامنة
        // 2026-12-10): الرابط اللي بيتبعت لولي الأمر/الطالب يفتح نفس
        // السطح داخل التطبيق. الاعتماد هو التوكن الموقّع خادميًا.
        GoRoute(
          path: '/portal',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return PortalModeView(
              role: PortalAccountRole.guardian,
              studentId: params['student'],
              rawToken: params['t'] ?? params['token'],
            );
          },
          routes: [
            GoRoute(
              path: ':studentId',
              builder: (context, state) {
                final params = state.uri.queryParameters;
                return PortalModeView(
                  role: PortalAccountRole.guardian,
                  studentId: state.pathParameters['studentId'],
                  rawToken: params['t'] ?? params['token'],
                );
              },
            ),
          ],
        ),
        GoRoute(
          path: '/student-portal',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return PortalModeView(
              role: PortalAccountRole.student,
              rawToken: params['t'] ?? params['token'],
            );
          },
        ),
        GoRoute(
          path: '/exam',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return ExamView(rawToken: params['t'] ?? params['token'] ?? '');
          },
        ),
        // تعيين كلمة السر من رابط عميق — نقطة ربط #377 (الشاشة
        // الكاملة هناك)؛ لحد الدمج حالة مصممة بلا خطأ خام.
        GoRoute(
          path: '/reset-password',
          builder: (context, state) => const ResetPasswordLinkView(),
        ),
        // F2-T6 — النسخ الاحتياطي والتصدير (عقود v2.3): خارج القشرة،
        // والدخول إليها من الإعدادات (لا تبويب خامس ولا صفحة «المزيد»).
        GoRoute(
          path: '/backup',
          builder: (context, state) => const FeatureGate(
            featureKey: 'backup',
            standalone: true,
            child: BackupView(),
          ),
        ),
        // F3-T5 — إدارة الصفحة العامة (عقود v3.3 §9-3): خارج القشرة،
        // والدخول من الإعدادات (بطاقة الويب `ProfileSettingsCard` —
        // نفس انحراف #142 الموثّق: بلا صفحة «المزيد»).
        GoRoute(
          path: '/profile-page',
          builder: (context, state) => const FeatureGate(
            featureKey: 'personal_page',
            standalone: true,
            child: ProfileManageView(),
          ),
        ),
        GoRoute(
          path: '/profile-page/posts',
          builder: (context, state) => const FeatureGate(
            featureKey: 'personal_page',
            standalone: true,
            child: ProfilePostsView(),
          ),
        ),
        GoRoute(
          path: '/profile-page/content',
          builder: (context, state) => const FeatureGate(
            featureKey: 'personal_page',
            standalone: true,
            child: ProfileContentView(),
          ),
        ),
        GoRoute(
          path: '/profile-page/ratings',
          builder: (context, state) => const FeatureGate(
            featureKey: 'personal_page',
            standalone: true,
            child: ProfileRatingsView(),
          ),
        ),
        // مزامنة 2026-12-10 — الصفحة العامة الأصلية داخل التطبيق
        // (مرآة `/t/:slug` في الويب) بدل فتح المتصفح.
        GoRoute(
          path: '/t/:slug',
          builder: (context, state) =>
              PublicProfileView(slug: state.pathParameters['slug'] ?? ''),
        ),
        // F3-T15 — الفواتير + تفاصيلها (§9-12): خارج القشرة، والدخول
        // من قسم «المالية» في الرئيسية وبطاقة الإثباتات المعلّقة
        // (لا تبويب خامس ولا صفحة «المزيد»). قسم مراجعة الإثباتات
        // يعيش داخل شاشة الفواتير — موضعه في الويب حرفيًا.
        // F3-T12 — شاشة الباقة (§9-10) + شاشة المراكز (§9-9):
        // خارج القشرة، والدخول من الإعدادات (لا تبويب خامس
        // ولا صفحة «المزيد»).
        // المالية — مرآة مسارات الويب `/money` و`/money/month`
        // و`/money/day` و`/money/ledger` (أربع شاشات).
        GoRoute(
          path: '/money',
          builder: (context, state) => const FeatureGate(
            featureKey: 'money',
            standalone: true,
            child: MoneyIndexView(),
          ),
        ),
        GoRoute(
          path: '/money/month',
          builder: (context, state) => const FeatureGate(
            featureKey: 'money',
            standalone: true,
            child: MoneyMonthView(),
          ),
        ),
        GoRoute(
          path: '/money/day',
          builder: (context, state) => const FeatureGate(
            featureKey: 'money',
            standalone: true,
            child: MoneyDayView(),
          ),
        ),
        GoRoute(
          path: '/money/ledger',
          builder: (context, state) => const FeatureGate(
            featureKey: 'money',
            standalone: true,
            child: MoneyLedgerView(),
          ),
        ),
        // «إعدادات التطبيق» — مرآة مسار الويب `/settings/app`.
        // «صفحة الحجز العامة» — مرآة مسار الويب `/settings/booking-link`.
        // «إشعارات Push» — مرآة مسار الويب `/settings/push`.
        // «حول التطبيق» — مرآة مسار الويب `/settings/about`.
        // «إعدادات متقدمة» — مرآة مسار الويب `/settings/advanced`
        // (`AdvancedPage`، مالك فقط): صفحة فرعية خارج القشرة.
        // F3-T7 — أدمن المنصة (عقود §9-4 v3.9): خارج القشرة،
        // والدخول من صف في الإعدادات يظهر للأدمن بس (إخفاء عرض —
        // البوابة داخل الشاشة بالترتيب الحرفي، والـRPC هو التفويض).
        GoRoute(
          path: '/platform-admin',
          builder: (context, state) => const PlatformAdminView(),
        ),
        // صفحات الأدمن المستقلة — مرآة `/admin/plans` و`/admin/audit`
        // و`/admin/sections` في الويب، تحت مسار اللوحة في فلاتر.
        GoRoute(
          path: '/platform-admin/plans',
          builder: (context, state) => const AdminPlansPageView(),
        ),
        GoRoute(
          path: '/platform-admin/audit',
          builder: (context, state) => const AdminAuditPageView(),
        ),
        GoRoute(
          path: '/platform-admin/sections',
          builder: (context, state) => const AdminSectionsPageView(),
        ),
        GoRoute(
          path: '/platform-admin/workspace/:teacherId',
          builder: (context, state) => WorkspaceManagerView(
            teacherId: state.pathParameters['teacherId']!,
          ),
        ),
        // F3-T16 — استيراد الطلاب من ملف (عقود v3.10 §9-12 هـ):
        // خارج القشرة، والدخول من شاشة الطلاب ومن بطاقة التصدير
        // والاستيراد في الإعدادات (مرآة مدخلي الويب).
        GoRoute(
          path: '/students/import',
          builder: (context, state) => const StudentImportView(),
        ),
        // F3-T16 — سجل أخطاء التطبيق (عقود v3.10 §9-12 و): خارج
        // القشرة. ⚠️ مدخل التنقّل إليها من الإعدادات مخفي في v1
        // (أمر مالك 2026-11-30 — نمط #182: إخفاء عرض فقط؛ المسار
        // والشاشة والطبقة كاملة).
      ],
    );

/// بوابة السبلاش: تعرض SplashView (سطر الإصدار من بيانات البناء)
/// ثم تنتقل للرئيسية — وحارس الجلسة (redirect) يحوّل غير المسجّل
/// منها للدخول تلقائيًا، فلا منطق جلسة هنا.
class _SplashGate extends StatefulWidget {
  const _SplashGate();

  @override
  State<_SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<_SplashGate> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) context.go('/home');
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SplashView();
}
