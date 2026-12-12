import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/app_build_info.dart';
import 'package:mister/core/data/app_database.dart';
import 'package:mister/core/data/database_recovery.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/error_sink.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/data/secure_storage_service.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/core/config/fake_data_flag.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/router/app_router.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/theme/appearance_providers.dart';
import 'package:mister/features/activity/data/fake_activity_repository.dart';
import 'package:mister/features/analytics/data/fake_analytics_repository.dart';
import 'package:mister/features/assistant/data/fake_assistant_service.dart';
import 'package:mister/features/atrisk/data/fake_at_risk_repository.dart';
import 'package:mister/features/backup/data/fake_backup_repository.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/feedback/data/fake_teacher_feedback_repository.dart';
import 'package:mister/features/new_features/data/fake_new_features_service.dart';
import 'package:mister/features/error_log/data/client_error_reporter.dart';
import 'package:mister/features/error_log/data/error_log_repository.dart';
import 'package:mister/features/error_log/domain/error_report.dart';
import 'package:mister/features/notifications/data/fake_notifications_repository.dart';
import 'package:mister/features/finance/data/fake_proof_extract_service.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/grades/data/fake_grades_repository.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/home/data/fake_home_repository.dart';
import 'package:mister/features/homework/data/fake_homework_repository.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/portal/data/fake_exams_repository.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/profile/data/fake_handle_service.dart';
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/schedule/data/fake_schedule_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/support/data/fake_support_repository.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// نقطة الدخول الافتراضية = prod (الاختيار الآمن لأي بناء بلا مدخل
/// صريح) — للتطوير على الديمو: lib/main_dev.dart.
Future<void> main() => bootstrap(AppFlavor.prod);

/// تركيب ملتقطي الأخطاء العامين (عقود v3.10 ‏§9-12 و — مرآة
/// `installGlobalErrorHandlers` + حدّ خطأ التصيير في الويب):
/// أخطاء الإطار ⇒ `render`، وأخطاء المنصة/المنطقة غير المعالجة ⇒
/// `unhandled`. المُرسِل نفسه لا يرمي أبدًا، والحالات المصممة
/// للمستخدم لا تتغير — التسجيل للتشخيص فقط.
void _installGlobalErrorHandlers(ClientErrorReporter? reporter) {
  if (reporter == null) return;
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    reporter.report(
      ErrorReportKind.render,
      details.exception,
      stackTrace: details.stack?.toString(),
    );
    if (previous != null) {
      previous(details);
    } else {
      FlutterError.presentError(details);
    }
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    reporter.report(
      ErrorReportKind.unhandled,
      error,
      stackTrace: stack.toString(),
    );
    return true;
  };
}

/// هل اكتملت تهيئة Supabase في هذه العملية؟ إعادة محاولة الإقلاع
/// بعد فشل لاحق لا تعيد التهيئة (النداء الثاني يرمي) — علم عملية.
bool _supabaseInitialized = false;

Future<void> _ensureSupabase() async {
  if (_supabaseInitialized || AppConfig.supabaseUrl.isEmpty) return;
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      localStorage: SecureGoTrueStorage(),
    ),
  );
  _supabaseInitialized = true;
}

/// إقلاع التطبيق لفلافيور [flavor] — هيكل F1-T2 + إقلاع F1-T5.
/// العربية افتراضيًا (قرار منتج موثّق — الملحق أ L5) مع الإنجليزية من الإعدادات.
/// إقلاع Supabase: PKCE + جلسة في المخزن الآمن (MASVS) — من dart-define فقط.
/// بلا إعدادات بيئة (بناء دخاني) يُقلع التطبيق بلا عميل؛ البوابات تتحقق محليًا.
Future<void> bootstrap(AppFlavor flavor) async {
  // شبكة أمان الإقلاع (OFF-01/CON-02): ملتقط الأخطاء العام أولًا،
  // وكل الإقلاع داخل zone محروسة — أي خطأ غير معالَج يصل لمنفذ
  // الأخطاء بدل ما يضيع صامتًا أو يقتل التطبيق بلا أثر.
  installGlobalErrorHandlers();
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      // إعداد البيئة داخل الحماية: `AppConfig.configure` كان بيتنادى
      // قبل المنطقة المحروسة، فأي خطأ في حرس الفلافيور (مثلاً
      // WEB_ORIGIN غلط لفلافيور dev) كان بيقتل العملية **قبل أول
      // فريم** — فسبلاش أندرويد الأصلي يفضل على الشاشة للأبد بلا
      // أي رسالة (اللي حصل فعلًا في APK ١٢ ديسمبر). دلوقتي الخطأ
      // يطلع شاشة خطأ الإقلاع المصممة بزر إعادة محاولة.
      try {
        AppConfig.configure(flavor);
      } catch (error, stack) {
        appErrorSink.report(error, stack);
        runApp(BootstrapErrorApp(onRetry: () => bootstrap(flavor)));
        return;
      }
      await _startApp();
    },
    (error, stack) {
      appErrorSink.report(error, stack);
      // مُرسِل السجل (F3-T16) — لو كان اتبنى قبل الخطأ — يصله بلاغ
      // المنطقة أيضًا، كما كان يصله في إقلاع ما قبل شبكة الأمان.
      _activeReporter?.report(
        ErrorReportKind.unhandled,
        error,
        stackTrace: stack.toString(),
      );
    },
  );
}

/// مُرسِل سجل الأخطاء النشط (F3-T16) — يُبنى داخل `_startApp`
/// بعد تهيئة Supabase وفتح القاعدة، ويقرأه معالج الـzone في
/// `bootstrap` حتى تصل أخطاء المنطقة للمُرسِل أيضًا لا لمنفذ
/// شبكة الأمان وحده. قبل بنائه (أو في البناء الدخاني) = null.
ClientErrorReporter? _activeReporter;

/// جسم الإقلاع الفعلي — أي فشل هنا (تهيئة Supabase أو فتح القاعدة
/// حتى بعد الاسترداد) مصيره شاشة خطأ الإقلاع المصممة مع إعادة
/// المحاولة، لا موت صامت. مسار النجاح مطابق لسلوك ما قبل شبكة
/// الأمان: نفس التهيئة ونفس الحقن ونفس التطبيق.
Future<void> _startApp() async {
  ClientErrorReporter? reporter;
  try {
    await _ensureSupabase();
    final AppDatabase db = await openAppDatabaseWithRecovery();
    // F3-T16 — مُرسِل سجل الأخطاء: نسخة واحدة مشتركة بين الملتقطين
    // العامين والمزوّد (حتى تضبط جسر الهوية سياق المدرّس عليها).
    // بلا عميل Supabase (بناء دخاني) لا مُرسِل — الالتقاط يُتخطى.
    reporter = AppConfig.supabaseUrl.isNotEmpty && !useFakeData
        ? SupabaseClientErrorReporter(
            SupabaseServiceImpl(Supabase.instance.client),
            routeResolver: () =>
                liveAppRouter?.routeInformationProvider.value.uri.path,
          )
        : null;
    _activeReporter = reporter;
    _installGlobalErrorHandlers(reporter);
    runApp(
      ProviderScope(
        overrides: _appOverrides(db, reporter),
        child: const MisterApp(),
      ),
    );
  } catch (error, stack) {
    appErrorSink.report(error, stack);
    reporter?.report(
      ErrorReportKind.unhandled,
      error,
      stackTrace: stack.toString(),
    );
    runApp(const BootstrapErrorApp(onRetry: _startApp));
  }
}

/// حقن الإقلاع: قاعدة الجهاز + مُرسِل سجل الأخطاء عند وجوده +
/// ريبو الواجهة الوهمية عند علمها.
List<Override> _appOverrides(AppDatabase db, ClientErrorReporter? reporter) => [
  appDatabaseProvider.overrideWithValue(db),
  if (reporter != null) clientErrorReporterProvider.overrideWithValue(reporter),
  // وضع تطوير الواجهة فقط (--dart-define=USE_FAKE_DATA=true):
  // ريبو القلب الأربعة بواجهات العقد نفسها + معرّف مدرّس ثابت.
  // غياب العلم = ربط الخط أ الحقيقي دون أي تغيير.
  if (useFakeData) ...[
    studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
    groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
    scheduleRepositoryProvider.overrideWithValue(FakeScheduleRepository()),
    homeRepositoryProvider.overrideWithValue(FakeHomeRepository()),
    // F2-T2 — ريبو التدريس الموسّع الأربعة بنفس واجهات عقد v2.0.
    homeworkRepositoryProvider.overrideWithValue(FakeHomeworkRepository()),
    gradesRepositoryProvider.overrideWithValue(FakeGradesRepository()),
    atRiskRepositoryProvider.overrideWithValue(FakeAtRiskRepository()),
    activityRepositoryProvider.overrideWithValue(FakeActivityRepository()),
    // F2-T3 — المؤشرات والمساعد بنفس واجهات عقد v2.0.
    analyticsRepositoryProvider.overrideWithValue(FakeAnalyticsRepository()),
    notificationsRepositoryProvider.overrideWithValue(
      FakeNotificationsRepository(),
    ),
    assistantServiceProvider.overrideWithValue(FakeAssistantService()),
    // F2-T4 — الإعدادات الكاملة وحذف الحساب بنفس واجهة عقد v2.0.
    settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
    // F3-T15 — استخراج الإثباتات بواجهة العقد نفسها؛ الافتراضي
    // هو الحالة الحية الصادقة (الدالة غير منشورة ⇒ unavailable).
    proofExtractServiceProvider.overrideWithValue(FakeProofExtractService()),
    portalAuthServiceProvider.overrideWithValue(FakePortalAuthService()),
    portalRepositoryProvider.overrideWithValue(FakePortalRepository()),
    examsRepositoryProvider.overrideWithValue(FakeExamsRepository()),
    // F2-T6 — النسخ الاحتياطي والتصدير بنفس واجهة عقد v2.3.
    backupRepositoryProvider.overrideWithValue(FakeBackupRepository()),
    // F3-T4 — الملف العام بنفس واجهة عقد v3.3 §9-3.
    profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
    handleServiceProvider.overrideWithValue(FakeHandleService()),
    // F3-T5 — الاستحقاق (F3-T11 — قرار مدير #162؛ الوهمي
    // للوضع الوهمي فقط — الحالة المستحقة افتراضيًا).
    planRepositoryProvider.overrideWithValue(FakePlanRepository()),
    // F3-T8 — الدعم و«ما الجديد» بنفس واجهتي عقد v3.0 §9-5.
    supportRepositoryProvider.overrideWithValue(FakeSupportRepository()),
    newFeaturesServiceProvider.overrideWithValue(FakeNewFeaturesService()),
    // F3-T9 — الملاحظات الواردة + رابط التسجيل بنفس واجهتي
    // عقد v3.0 §9-6/§9-7.
    teacherFeedbackRepositoryProvider.overrideWithValue(
      FakeTeacherFeedbackRepository(),
    ),
    enrolRepositoryProvider.overrideWithValue(FakeEnrolRepository()),
    // F3-T10 — إدارة الفريق (عقود v3.6 §9-8): عضو فعّال +
    // دعوة معلّقة، حدّ 5.
    teamRepositoryProvider.overrideWithValue(FakeTeamRepository()),
    // F3-T7 — أدمن المنصة (عقود §9-4 v3.9): الوهمي بافتراضيات
    // حالة الديمو الحية (لوحة null لغياب 0090؛ كتابات
    // 0100/0090 بخطأ مصمم) — يكمل توثيق المزوّد في
    // providers.dart («تستبدله main بالوهمي»).
    platformAdminRepositoryProvider.overrideWithValue(
      FakePlatformAdminRepository(),
    ),
    // F3-T16 — سجل الأخطاء: مُرسِل ذاكرة + قارئ لقطة ثابتة
    // (وضع وهمي بلا أي خادم).
    clientErrorReporterProvider.overrideWithValue(FakeClientErrorReporter()),
    errorLogRepositoryProvider.overrideWithValue(FakeErrorLogRepository()),
    currentTeacherIdProvider.overrideWith(
      (ref) async => FakeDatabase.teacherId,
    ),
  ],
];

class MisterApp extends ConsumerWidget {
  const MisterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // F3-T13 — تفعيل ربط دورة حياة Push بالجلسة (الخدمة محكومة بعلم
    // pushNotifications داخليًا: مطفأ = لا اشتراكات ولا نداءات).
    ref.watch(pushLifecycleServiceProvider);
    // F3-T16 — جسر سياق المدرّس لمُرسِل الأخطاء (مرآة
    // `setErrorReporterTeacher` في الويب): عند حلّ الهوية يُضبط
    // السياق، وعند غيابها/فشلها يُصفَّر — البلاغات قبل السياق
    // تصل بلا مدرّس كما يسمح الـRPC.
    ref.listen<AsyncValue<String>>(currentTeacherIdProvider, (_, next) {
      ref.read(clientErrorReporterProvider).setTeacherContext(next.valueOrNull);
    });
    return MaterialApp.router(
      routerConfig: ref.watch(appRouterProvider),
      locale: ref.watch(localeProvider),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      debugShowCheckedModeBanner: false,
    );
  }
}

/// سبلاش — سطر الإصدار من بيانات البناء (قاعدة مالك 2026-11-25).
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'مستر',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(AppBuildInfo.releaseLine),
          ],
        ),
      ),
    );
  }
}

class BootstrapErrorApp extends StatefulWidget {
  const BootstrapErrorApp({super.key, required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  State<BootstrapErrorApp> createState() => _BootstrapErrorAppState();
}

class _BootstrapErrorAppState extends State<BootstrapErrorApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await widget.onRetry();
    // نجاحًا أو فشلًا جديدًا، _startApp يستبدل الشجرة كلها
    // بـrunApp — فلو وصل التنفيذ هنا وبقينا مركّبين، نفكّ التحميل.
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      l10n.common_crash_title,
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.common_bootstrap_error_body,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    AppButton(
                      label: l10n.common_retry,
                      loading: _retrying,
                      onPressed: _retry,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// كل الشاشات حقيقية الآن — آخرها الدخول (F1-T5) والحضور (F1-T7)
/// على عقود F1-T1، وبلا أي شاشات مؤقتة.
