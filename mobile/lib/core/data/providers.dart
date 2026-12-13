import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/app_database.dart';
import 'package:mister/core/data/connectivity_service.dart';
import 'package:mister/core/data/local_storage_service.dart';
import 'package:mister/core/data/secure_storage_service.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/core/theme/appearance_providers.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/auth/data/login_throttle_store.dart';
import 'package:mister/features/backup/data/backup_file_picker.dart';
import 'package:mister/features/backup/data/backup_repository.dart';
import 'package:mister/features/backup/data/backup_repository_impl.dart';
import 'package:mister/features/backup/data/backup_share_service.dart';
import 'package:mister/features/push/data/push_lifecycle_service.dart';
import 'package:mister/features/push/data/push_messaging_gateway.dart';
import 'package:mister/features/push/data/push_token_repository.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/data/auth_repository_impl.dart';
import 'package:mister/features/attendance/data/attendance_repository.dart';
import 'package:mister/features/attendance/data/attendance_repository_impl.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/data/teacher_repository_impl.dart';
import 'package:mister/features/finance/data/invoices_repository.dart';
import 'package:mister/features/finance/data/invoices_repository_impl.dart';
import 'package:mister/features/finance/data/money_repository.dart';
import 'package:mister/features/finance/data/money_repository_impl.dart';
import 'package:mister/features/finance/data/payment_proofs_repository.dart';
import 'package:mister/features/finance/data/proof_extract_service.dart';
import 'package:mister/features/finance/printing/document_print_service.dart';
import 'package:mister/features/finance/data/payment_proofs_repository_impl.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/data/groups_repository_impl.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/data/home_repository_impl.dart';
import 'package:mister/features/portal/data/exam_answers_store.dart';
import 'package:mister/features/portal/data/exams_repository.dart';
import 'package:mister/features/portal/data/exams_repository_impl.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/data/portal_repository_impl.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_pdf_picker.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_repository_impl.dart';
import 'package:mister/features/error_log/data/client_error_reporter.dart';
import 'package:mister/features/error_log/data/error_log_repository.dart';
import 'package:mister/features/students/import/data/import_file_picker.dart';
import 'package:mister/features/students/import/data/import_share_service.dart';
import 'package:mister/features/students/import/data/student_import_service.dart';
import 'package:mister/features/profile/data/profile_save_service.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/data/schedule_repository_impl.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/data/students_repository_impl.dart';
import 'package:mister/features/activity/data/activity_repository.dart';
import 'package:mister/features/activity/data/activity_repository_impl.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/analytics/data/analytics_repository.dart';
import 'package:mister/features/analytics/data/analytics_repository_impl.dart';
import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/assistant/data/assistant_service_impl.dart';
import 'package:mister/features/atrisk/data/at_risk_repository.dart';
import 'package:mister/features/atrisk/data/at_risk_repository_impl.dart';
import 'package:mister/features/enrol/data/enrol_repository.dart';
import 'package:mister/features/enrol/data/enrol_repository_impl.dart';
import 'package:mister/features/enrol/data/enrol_share_service.dart';
import 'package:mister/features/feedback/data/teacher_feedback_repository.dart';
import 'package:mister/features/feedback/data/teacher_feedback_repository_impl.dart';
import 'package:mister/features/grades/data/grades_repository.dart';
import 'package:mister/features/homework/data/homework_repository.dart';
import 'package:mister/features/notifications/data/notifications_repository.dart';
import 'package:mister/features/notifications/data/notifications_repository_impl.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/data/plan_repository_impl.dart';
import 'package:mister/features/new_features/data/new_features_service.dart';
import 'package:mister/features/new_features/data/new_features_service_impl.dart';
import 'package:mister/features/platform_admin/data/admin_excel_file_service.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository_impl.dart';
import 'package:mister/features/portal/data/proof_image_picker.dart';
import 'package:mister/features/settings/data/logo_image_picker.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/data/settings_repository_impl.dart';
import 'package:mister/features/support/data/support_repository.dart';
import 'package:mister/features/support/data/support_repository_impl.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/data/team_repository_impl.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ربط DI المركزي (حزمة الاعتماد أ): خدمة واحدة ← ريبو SSOT لكل فيتشر.
/// الشاشات وفيوموديلات الخط ب تستهلك الريبو من هنا فقط.
final supabaseServiceProvider = Provider<SupabaseService>(
  (ref) => SupabaseServiceImpl(Supabase.instance.client),
);

final teacherRepositoryProvider = Provider<TeacherRepository>(
  (ref) => TeacherRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    store: ref.watch(secureStorageServiceProvider),
  ),
);

final studentsRepositoryProvider = Provider<StudentsRepository>(
  (ref) => StudentsRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

final groupsRepositoryProvider = Provider<GroupsRepository>(
  (ref) => GroupsRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

final scheduleRepositoryProvider = Provider<ScheduleRepository>(
  (ref) => ScheduleRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// F2-T1 — المالية (خط أ): فواتير + إثباتات + فلوس.
final invoicesRepositoryProvider = Provider<InvoicesRepository>(
  (ref) => InvoicesRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    activityWriter: ref.watch(activityWriterProvider),
  ),
);

final paymentProofsRepositoryProvider = Provider<PaymentProofsRepository>(
  (ref) => PaymentProofsRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(invoicesRepositoryProvider),
  ),
);

final moneyRepositoryProvider = Provider<MoneyRepository>(
  (ref) => MoneyRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T15 — استخراج إثباتات الدفع (عقود v3.10 §9-12): خدمة دالة
/// الحافة `receipt-extract` — لا ترمي أبدًا، والحالة الحية اليوم
/// `unavailable` مصممة (الدالة غير منشورة على المنصة).
final proofExtractServiceProvider = Provider<ProofExtractService>(
  (ref) => ProofExtractServiceImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T15 — طباعة المستندات عبر طباعة النظام (بلا سحابة).
final documentPrintServiceProvider = Provider<DocumentPrintService>(
  (ref) => const DocumentPrintServiceImpl(),
);

/// مصادقة البوابات (F2-T5a — RPC منفصلة عن GoTrue).
final portalAuthServiceProvider = Provider<PortalAuthService>(
  (ref) => PortalAuthServiceImpl(ref.watch(supabaseServiceProvider)),
);

/// مخزن توكنات جلسات البوابات (flutter_secure_storage — مفتاح لكل دور).
final portalSessionStoreProvider = Provider<PortalSessionStore>(
  (ref) => PortalSessionStore(ref.watch(secureStorageServiceProvider)),
);

final portalRepositoryProvider = Provider<PortalRepository>(
  (ref) => PortalRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

final examsRepositoryProvider = Provider<ExamsRepository>(
  (ref) => ExamsRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// مسودة إجابات المحاولة على الجهاز (مفتاح لكل محاولة، زي الويب).
final examAnswersStoreProvider = Provider<ExamAnswersStore>(
  (ref) => ExamAnswersStore(ref.watch(secureStorageServiceProvider)),
);

final homeRepositoryProvider = Provider<HomeRepository>(
  (ref) => HomeRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(scheduleRepositoryProvider),
    ref.watch(groupsRepositoryProvider),
    ref.watch(assistantServiceProvider),
  ),
);

/// F1-T5 — الدخول والأمان.
final secureStorageServiceProvider = Provider<SecureStorageServiceImpl>(
  (ref) => SecureStorageServiceImpl(),
);

final authGatewayProvider = Provider<AuthGateway>(
  (ref) => SupabaseAuthGateway(Supabase.instance.client.auth),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepositoryImpl(
    ref.watch(authGatewayProvider),
    ref.watch(supabaseServiceProvider),
  ),
);

/// خنق محاولات الدخول على الجهاز (مرآة loginThrottle في الويب):
/// عدّادات فشل لكل بريد في SharedPreferences — ليست جلسة ولا سرًّا.
final loginThrottleStoreProvider = Provider<LoginThrottleStore>(
  (ref) => LoginThrottleStore(SharedPreferences.getInstance()),
);

/// هل عميل Supabase مهيأ في هذا البناء (قيم dart-define موجودة)؟
/// شاشة الدخول تقرأه لتعطيل الإرسال مع ملاحظة «غير مربوط» المصممة
/// في البناء الدخاني — ومزوّدٌ ليُحقَن في الاختبارات.
final supabaseConfiguredProvider = Provider<bool>(
  (ref) => AppConfig.supabaseUrl.isNotEmpty,
);

/// F1-T5 — حارس جلسة الملاحة: يغذّى من تيار أحداث المصادقة ويعيد
/// تقييم توجيه الراوتر عند كل تغيّر جلسة (دخول/خروج/انتهاء).
/// بلا عميل Supabase (بناء دخاني بلا dart-define، أو اختبارات بلا
/// حقن) يفشل بناء سلسلة المصادقة هنا — نلتقطه عمدًا ونترك الحارس
/// صامتًا بلا أي حدث: لا توجيه أبدًا، وتبقى حالات الشاشات المصممة
/// لغياب الجلسة هي السلوك (كما كان قبل الحارس أصلًا).
final sessionGuardProvider = Provider<SessionGuard>((ref) {
  final guard = SessionGuard();
  try {
    final subscription =
        ref.watch(authRepositoryProvider).authStateChanges.listen(
              guard.update,
              // خطأ في التيار نفسه لا يكسر الملاحة — الحارس يبقى
              // على آخر حالة معروفة.
              onError: (Object _) {},
            );
    ref.onDispose(subscription.cancel);
  } catch (_) {
    // بلا عميل: الحارس صامت كما هو موثّق أعلاه.
  }
  ref.onDispose(guard.dispose);
  return guard;
});

final biometricGatewayProvider = Provider<BiometricGateway>(
  (ref) => LocalAuthGateway(),
);

final appLockServiceProvider = Provider<AppLockService>(
  (ref) => AppLockService(
    ref.watch(secureStorageServiceProvider),
    ref.watch(biometricGatewayProvider),
  ),
);

/// F1-T7 — التخزين المحلي والحضور.
/// قاعدة Drift تُفتح في main وتُحقن هنا (override) — أي قراءة بلا حقن = خطأ برمجي.
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('AppDatabase تُحقن في main بعد فتحها'),
);

final localStorageServiceProvider = Provider<LocalStorageServiceImpl>(
  (ref) => LocalStorageServiceImpl(ref.watch(appDatabaseProvider)),
);

final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

final attendanceRepositoryProvider = Provider<AttendanceRepository>(
  (ref) => AttendanceRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(localStorageServiceProvider),
    ref.watch(scheduleRepositoryProvider),
    ref.watch(connectivityServiceProvider),
  ),
);

/// F1-T8/F3-T13 — حلقة FCM (مركونة بعلم مركزي حتى خطوة تفعيل المالك).
/// البوابة الافتراضية نائمة؛ التنفيذ الحقيقي FirebasePushGateway مبني
/// (F3-T13) ويُربط هنا بدل النائم عند التفعيل.
final pushMessagingGatewayProvider = Provider<PushMessagingGateway>(
  (ref) => const DormantPushGateway(),
);

final pushTokenRepositoryProvider = Provider<PushTokenRepository>(
  (ref) => PushTokenRepository(
    ref.watch(supabaseServiceProvider),
    ref.watch(pushMessagingGatewayProvider),
  ),
);

/// F3-T13 — ربط دورة حياة Push بالجلسة: تسجيل بعد الدخول/الاستئناف،
/// إلغاء عند الخروج، إعادة تسجيل عند تجديد التوكن. تستهلكه MisterApp.
/// الخدمة محكومة بالعلم داخليًا (مطفأ = صفر اشتراكات وصفر نداءات)،
/// والمصانع الكسولة لا تبني سلسلة المصادقة/القاعدة إلا عند التفعيل.
final pushLifecycleServiceProvider = Provider<PushLifecycleService>((ref) {
  final service = PushLifecycleService(
    repository: () => ref.read(pushTokenRepositoryProvider),
    authStateChanges: () => ref.read(authRepositoryProvider).authStateChanges,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// F2-T2 — التدريس الموسّع (عقود v2.0 §8-2): التنفيذات الحقيقية عند
/// طبقة البيانات لاحقًا؛ تُحقن هنا (override) كما في appDatabaseProvider —
/// وفي وضع USE_FAKE_DATA تستبدلها main بالتنفيذات الوهمية.
final homeworkRepositoryProvider = Provider<HomeworkRepository>(
  (ref) => throw UnimplementedError('HomeworkRepository تُحقن في main'),
);

final gradesRepositoryProvider = Provider<GradesRepository>(
  (ref) => throw UnimplementedError('GradesRepository تُحقن في main'),
);

/// التنفيذات الحقيقية للمعرّضين وسجل النشاط (مرآة atrisk/activity
/// في الويب — حمولة home_payload وقراءة activity_log المرشّحة).
/// الترجمة تُحلّ من لغة الواجهة الحالية (بديل اسم المجموعة واسم
/// الفاعل) فيعيد الريبو بناؤه عند تبديل اللغة — نمط النسخ
/// الاحتياطي. وفي وضع USE_FAKE_DATA تستبدلهما main بالوهميين.
final atRiskRepositoryProvider = Provider<AtRiskRepository>(
  (ref) => AtRiskRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    lookupAppLocalizations(ref.watch(localeProvider)),
  ),
);

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => ActivityRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    lookupAppLocalizations(ref.watch(localeProvider)),
  ),
);

/// F2-T3 — المؤشرات والمساعد (عقود v2.0 §8-3): التنفيذات الحقيقية
/// للتحليلات والتنبيهات (مرآة analytics/notifications في الويب —
/// تجميع عميل وحمولة alerts_payload). نصوص التنبيهات تُبنى في
/// الريبو كما في الويب، فالترجمة من لغة الواجهة الحالية ويعيد
/// بناؤه عند تبديلها. وفي وضع USE_FAKE_DATA تستبدلهما main
/// بالتنفيذات الوهمية.
final analyticsRepositoryProvider = Provider<AnalyticsRepository>(
  (ref) => AnalyticsRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    lookupAppLocalizations(ref.watch(localeProvider)),
  ),
);

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    lookupAppLocalizations(ref.watch(localeProvider)),
  ),
);

/// F3-T1 — المساعد الشغال (خط أ): التنفيذ الحقيقي فوق خدمة Supabase
/// الوحيدة؛ وفي وضع USE_FAKE_DATA تستبدله main بالتنفيذ الوهمي.
final assistantServiceProvider = Provider<AssistantService>(
  (ref) => AssistantServiceImpl(ref.watch(supabaseServiceProvider)),
);

/// F2-T4 — الإعدادات الكاملة وحذف الحساب (عقود v2.0 §8-4).
/// F3-T15: التنفيذ الحقيقي وصل (`SettingsRepositoryImpl` — مرآة
/// apiSettings/apiBrandLogo/deleteAccount في الويب) فصار المزوّد
/// يبنيه مباشرة كبقية الريبو؛ وفي وضع USE_FAKE_DATA تستبدله main
/// بالتنفيذ الوهمي.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(authGatewayProvider),
  ),
);

/// F3-T15 — منتقي صورة شعار الهوية (image_picker خلف واجهة ضيقة).
final logoImagePickerProvider = Provider<LogoImagePicker>(
  (ref) => DeviceLogoImagePicker(),
);

/// مزامنة الويب — منتقي لقطة إثبات دفع بوابة ولي الأمر
/// (image_picker خلف واجهة ضيقة، إعادة مقاس 1600px/جودة 85).
final proofImagePickerProvider = Provider<ProofImagePicker>(
  (ref) => DeviceProofImagePicker(),
);

/// F3-T3 — النسخ الاحتياطي والاستيراد (عقود v3.2 §9-2 — خط أ):
/// التنفيذ الحقيقي فوق خدمة Supabase الوحيدة (قرار مدير #117 —
/// التصدير الحقيقي + الاستيراد في كلاس واحد)؛ وفي وضع USE_FAKE_DATA
/// تستبدله main بالتنفيذ الوهمي. الترجمة تُحلّ من لغة الواجهة
/// الحالية (ترويسات CSV + تسميات طرق الدفع/الحالات) فيعيد الريبو
/// بناؤه عند تبديل اللغة.
final backupRepositoryProvider = Provider<BackupRepository>(
  (ref) => BackupRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    lookupAppLocalizations(ref.watch(localeProvider)),
  ),
);

/// F3-T11 — الباقة والاستحقاقات (عقود §9-10 v3.4): التنفيذ
/// الحقيقي (`PlanRepositoryImpl` — RPCs الثلاثة). في وضع
/// USE_FAKE_DATA تستبدله main بالوهمي (الحالة المستحقة
/// افتراضيًا — الديمو الحي يقرأ `personal_page=false` بعد
/// اختفاء قلب #163، فبانر القفل ظاهر حتى قرار Q-1).
final planRepositoryProvider = Provider<PlanRepository>(
  (ref) => PlanRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T9 — الملاحظات الواردة (عقود v3.0 §9-6 — خط ب): التنفيذ
/// الحقيقي فوق خدمة Supabase الوحيدة؛ وفي وضع USE_FAKE_DATA
/// تستبدله main بالتنفيذ الوهمي.
final teacherFeedbackRepositoryProvider = Provider<TeacherFeedbackRepository>(
  (ref) => TeacherFeedbackRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T9 — رابط التسجيل/الحجز (عقود v3.0 §9-7 — خط ب): التنفيذ
/// الحقيقي فوق خدمة Supabase الوحيدة؛ وفي وضع USE_FAKE_DATA
/// تستبدله main بالتنفيذ الوهمي.
final enrolRepositoryProvider = Provider<EnrolRepository>(
  (ref) => EnrolRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// مشاركة نص رابط الحجز عبر ورقة المشاركة الأصلية (`share_plus`).
final enrolShareServiceProvider = Provider<EnrolShareService>(
  (ref) => SharePlusEnrolShareService(),
);

/// F3-T6 — أدمن المنصة (عقود §9-4 v3.9 — خط أ): التنفيذ الحقيقي
/// (`PlatformAdminRepositoryImpl` — RPCs + قراءات جداول مباشرة).
/// في وضع USE_FAKE_DATA تستبدله main بالوهمي (افتراضياته = حالة
/// الديمو الحية: `dashboard` null لِغياب 0090؛ كتابات 0100/0090
/// تفشل بخطأ مصمم؛ `isPlatformAdmin` افتراضيًا true حتى تُختبَر
/// شاشات الأدمن — الديمو الحي يرجع false للمدرس التجريبي).
final platformAdminRepositoryProvider = Provider<PlatformAdminRepository>(
  (ref) => PlatformAdminRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    keyValueStore: ref.watch(secureStorageServiceProvider),
  ),
);

/// F3-T7 — ملفات Excel لأدمن المنصة: انتقاؤ/قراءة (xlsx/csv) +
/// بناء/مشاركة — المنطق النقي في طبقة البيانات (العقد §9-4).
/// قابل للاستبدال في الاختبارات عبر `overrideWithValue`.
final adminExcelFileServiceProvider = Provider<AdminExcelFileService>(
  (ref) => const FileAdminExcelFileService(),
);

/// مشاركة ملفات التصدير عبر ورقة المشاركة الأصلية (`share_plus`).
final backupShareServiceProvider = Provider<BackupShareService>(
  (ref) => SharePlusBackupShareService(),
);

/// اختيار ملف النسخة (F3-T3) — قابل للاستبدال في اختبارات الويدجت
/// عبر `overrideWithValue`.
final backupFilePickerProvider = Provider<BackupFilePicker>(
  (ref) => FilePickerBackupFilePicker(),
);

/// F3-T4 — الملف العام (عقود v3.3 §9-3 — خط أ): التنفيذ الحقيقي فوق
/// خدمة Supabase الوحيدة؛ وفي وضع USE_FAKE_DATA تستبدله main
/// بالتنفيذ الوهمي.
final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// منتقي PDF الكتب/الدروس (مزامنة 2026-12-10 — file_picker خلف
/// واجهة ضيقة قابلة للاستبدال في الاختبارات).
final profilePdfPickerProvider = Provider<ProfilePdfPicker>(
  (ref) => DeviceProfilePdfPicker(),
);

final handleServiceProvider = Provider<HandleService>(
  (ref) => HandleServiceImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T8 — الدعم وإعلانات المنصة (عقود v3.0 §9-5 — خط ب كاملًا):
/// التنفيذ الحقيقي فوق خدمة Supabase الوحيدة (القراءات تعيد null
/// عند غياب 0065 ⇒ «قريبًا» مصممة)؛ وفي وضع USE_FAKE_DATA
/// تستبدله main بالتنفيذ الوهمي.
final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => SupportRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T8 — «ما الجديد» (عقود v3.0 §9-5): حالة «شوهدت» في تفضيل
/// جهاز (SharedPreferences) — ليست جلسة ولا خادم. في وضع
/// USE_FAKE_DATA تستبدله main بالتنفيذ الوهمي.
final newFeaturesServiceProvider = Provider<NewFeaturesService>(
  (ref) => NewFeaturesServiceImpl(SharedPreferences.getInstance()),
);

/// F3-T10 — كاتب سجل النشاط (عقود v3.6 §9-8): مساعد مشترك صغير
/// في طبقة البيانات (نار-وانسى، لا يرمي أبدًا)؛ تستخدمه طفرات
/// الفريق، وأي ريبو لاحق يحتاج تسجيل أحداث.
final activityWriterProvider = Provider<ActivityWriter>(
  (ref) => ActivityWriterImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(authGatewayProvider),
  ),
);

/// F3-T10 — إدارة الفريق (عقود v3.6 §9-8): التنفيذ الحقيقي فوق
/// خدمة Supabase الوحيدة + `PlanRepository` للحدود + كاتب النشاط؛
/// وفي وضع USE_FAKE_DATA تستبدله main بالتنفيذ الوهمي.
final teamRepositoryProvider = Provider<TeamRepository>(
  (ref) => TeamRepositoryImpl(
    ref.watch(supabaseServiceProvider),
    ref.watch(planRepositoryProvider),
    ref.watch(activityWriterProvider),
  ),
);

/// تنسيق حفظ الملف العام (§6 من تحضير F3-T4 — غلاف → فحص → ادعاء
/// أو مسار قديم → upsert) — يبني فوق الريبو والخدمة أعلاه فيُستبدلان
/// بالوهميين تلقائيًا في وضع USE_FAKE_DATA بلا override خاص.
final profileSaveServiceProvider = Provider<ProfileSaveService>(
  (ref) => ProfileSaveService(
    ref.watch(profileRepositoryProvider),
    ref.watch(handleServiceProvider),
  ),
);

/// F3-T16 — مُرسِل سجل أخطاء الإنتاج (عقود v3.10 ‏§9-12 و):
/// مرآة `errorReporter.ts` — RPC ‏`report_client_error` وحده بعد
/// التجريد والقصّ وبوابة التكرار؛ لا يرمي أبدًا. حلّال المسار
/// يضبطه الإقلاع من الراوتر. وفي وضع USE_FAKE_DATA تستبدله main
/// بالوهمي (ذاكرة فقط). الحلّ كسول حتى لا يمسّ بناؤه عميل
/// Supabase (يُقرأ من جسر هوية `MisterApp` في كل الأغلفة).
final clientErrorReporterProvider = Provider<ClientErrorReporter>(
  (ref) => SupabaseClientErrorReporter.deferred(
    () => ref.read(supabaseServiceProvider),
  ),
);

/// F3-T16 — قارئ سجل الأخطاء (قراءة مباشرة من `error_reports`؛
/// فشلها ⇒ لقطة «مش مفعّل» مصممة). الوهمي في USE_FAKE_DATA.
final errorLogRepositoryProvider = Provider<ErrorLogRepository>(
  (ref) => ErrorLogRepositoryImpl(ref.watch(supabaseServiceProvider)),
);

/// F3-T16 — تنسيق استيراد الطلاب (ملف + نص) فوق ريبوَي الطلاب
/// والمجموعات — يبني فوقهما فيُستبدلان بالوهميين تلقائيًا في
/// وضع USE_FAKE_DATA بلا override خاص.
final studentImportServiceProvider = Provider<StudentImportService>(
  (ref) => StudentImportServiceImpl(
    ref.watch(studentsRepositoryProvider),
    ref.watch(groupsRepositoryProvider),
  ),
);

/// F3-T16 — اختيار ملف الاستيراد (file_picker — قابل للاستبدال
/// في الاختبارات).
final importFilePickerProvider = Provider<ImportFilePicker>(
  (ref) => FilePickerImportFilePicker(),
);

/// F3-T16 — مشاركة ملفات القوالب عبر ورقة المشاركة الأصلية.
final importShareServiceProvider = Provider<ImportShareService>(
  (ref) => SharePlusImportShareService(),
);
