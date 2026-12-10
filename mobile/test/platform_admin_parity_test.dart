import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_centre_excel.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_usage.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات مزامنة أدمن المنصة مع الويب (2026-12-10): استخدام
/// مساحة العمل، إكسل المركز، عدّادات الإعلانات، لوحة كاملة،
/// صفحات مستقلة بتنقّل ثابت، مدرس غير موجود.
void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  group('استخدام مساحة العمل (نقي)', () {
    test('تحليل دفاعي: سالب/مشوّه ⇒ مستهلَك صفر وبلا حد', () {
      expect(parseAdminUsageEntry({'used': -5, 'limit': 'x'}).used, 0);
      expect(parseAdminUsageEntry({'used': -5, 'limit': 'x'}).limit, isNull);
      expect(parseAdminUsageEntry(null).used, 0);
      expect(parseAdminUsageEntry({'used': 3, 'limit': 0}).atLimit, isTrue);
    });

    test('صفوف: متبقٍ ونسبة مقصوصة وبلا حد بلا شريط', () {
      final summary = parseAdminUsageSummary({
        'teacher_id': 't1',
        'period_month': '2026-11-01',
        'students': {'used': 120, 'limit': 100},
        'messages_month': {'used': 10, 'limit': null},
        'storage_mb': {'used': 0, 'limit': 0},
        'team_members': {'used': 1, 'limit': 3},
        'ai_messages_month': {'used': 0, 'limit': 200},
      })!;
      final rows = buildAdminUsageRows(summary);
      expect(rows, hasLength(5));
      expect(rows[0].remaining, 0);
      expect(rows[0].percentUsed, 1);
      expect(rows[0].atLimit, isTrue);
      expect(rows[1].percentUsed, isNull);
      expect(rows[1].remaining, isNull);
      expect(rows[2].percentUsed, 1);
      expect(isAdminUsageEmpty(summary), isFalse);
    });

    test('فارغ عند صفر استهلاك كلي', () {
      final summary = parseAdminUsageSummary({
        'teacher_id': 't1',
        'students': {'used': 0, 'limit': 100},
      })!;
      expect(isAdminUsageEmpty(summary), isTrue);
    });
  });

  group('إكسل المركز (نقي)', () {
    final centre = parseCentreExport({
      'students': [
        {
          'id': 's1',
          'public_code': 'ST1',
          'name': 'أحمد',
          'paused': false,
        },
      ],
      'groups': [
        {'id': 'g1', 'name': 'مجموعة أ'},
      ],
      'enrollments': [
        {'student_id': 's1', 'group_id': 'g1'},
      ],
      'invoices': [
        {
          'id': 'i1',
          'period_month': '2026-11-01',
          'students': {'name': 'أحمد', 'public_code': 'ST1'},
          'groups': {'name': 'مجموعة أ'},
        },
      ],
      'invoice_balances': [
        {'invoice_id': 'i1', 'total': 400, 'paid': 100, 'balance': 300},
      ],
    })!;

    test('عدّادات وحمولة مشوّهة', () {
      expect(centreExportCounts(centre)[CsvKind.students], 1);
      expect(centreExportCounts(centre)[CsvKind.payments], 0);
      expect(parseCentreExport('x'), isNull);
      expect(parseCentreExport({})!.students, isEmpty);
    });

    test('صفوف CSV متداخلة كالويب', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
      final students = centreCsvRows(l10n, centre, CsvKind.students);
      expect(students.single[1], 'أحمد');
      expect(students.single[7], 'مجموعة أ');
      final invoices = centreCsvRows(l10n, centre, CsvKind.invoices);
      expect(invoices.single, ['2026-11', 'ST1', 'أحمد', 'مجموعة أ', 400.0, 100.0, 300.0]);
      final csv = buildCentreCsv(l10n, centre, CsvKind.students, now: pinnedNow);
      expect(csv.rowCount, 1);
      expect(csv.content, contains('أحمد'));
    });

    test('عدّادات إعلانات دفاعية', () {
      final stats = parseAnnouncementStats({
        'total_teachers': 12,
        'announcements': [
          {'announcement_id': 'an1', 'reads_count': 5},
          {'announcement_id': 'an2', 'reads_count': -1},
          {'reads_count': 3},
        ],
      });
      expect(stats.totalTeachers, 12);
      expect(stats.readsByAnnouncement, {'an1': 5, 'an2': 0});
      expect(parseAnnouncementStats(null).totalTeachers, 0);
    });
  });

  Widget harness(Widget child, {FakePlatformAdminRepository? repo}) {
    return ProviderScope(
      overrides: [
        platformAdminRepositoryProvider
            .overrideWithValue(repo ?? FakePlatformAdminRepository()),
        authGatewayProvider
            .overrideWithValue(FakeAuthGateway(currentUserId: 'admin-uid')),
        currentTeacherIdProvider
            .overrideWith((ref) async => FakeDatabase.teacherId),
        nowProvider.overrideWithValue(() => pinnedNow),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        home: child,
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump();
  }

  void view375(WidgetTester tester, [double height = 812]) {
    tester.view.physicalSize = Size(375, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('صفحات مستقلة: تنقّل ثابت ورجوع دائم للتطبيق', (tester) async {
    view375(tester);
    await tester.pumpWidget(harness(const PlatformAdminView()));
    await settle(tester);
    expect(find.text('رجوع للتطبيق'), findsOneWidget);
    expect(find.text('لوحة القيادة'), findsWidgets);
    await tester.ensureVisible(find.text('المدرسون').first);
    await tester.pump();
    await tester.tap(find.text('المدرسون').first);
    await settle(tester);
    expect(find.text('مدرس تجريبي'), findsWidgets);
    // الرأس الثابت لا يختفي عند تبديل الصفحة.
    expect(find.text('رجوع للتطبيق'), findsOneWidget);
  });

  testWidgets('لوحة كاملة: معلّقة بباقة/تاريخ/تفعيل وأحدث بإيميل/باقة/حالة',
      (tester) async {
    view375(tester, 2400);
    await tester.pumpWidget(
      harness(const PlatformAdminView(), repo: _DashboardRepo()),
    );
    await settle(tester);
    expect(find.text('مدرس معلّق'), findsWidgets);
    expect(find.text('pending@example.com'), findsWidgets);
    expect(find.textContaining('سجّل في'), findsWidgets);
    expect(find.text('تفعيل'), findsWidgets);
    // فتح كنترول التفعيل المضمّن يعرض الباقة والسبب.
    await tester.tap(find.text('تفعيل').first);
    await settle(tester);
    expect(find.text('باقة التفعيل'), findsOneWidget);
    expect(find.textContaining('سبب التفعيل'), findsOneWidget);
  });

  testWidgets('إدارة مدرس: استخدام ومركز بطلب صريح ورأس كامل', (tester) async {
    view375(tester, 3200);
    await tester.pumpWidget(
      harness(const WorkspaceManagerView(teacherId: 't1')),
    );
    await settle(tester);
    expect(find.text('رجوع للمدرسين'), findsOneWidget);
    expect(find.text('فترة تجريبية'), findsOneWidget);
    expect(find.text('استخدام مساحة العمل'), findsOneWidget);
    expect(find.textContaining('شهر العدّ'), findsOneWidget);
    expect(find.text('بلغ الحد'), findsOneWidget);
    expect(find.textContaining('المتبقي'), findsWidgets);
    // اللقطة لا تُجلب إلا بزر صريح.
    expect(find.text('جلب بيانات المركز'), findsOneWidget);
    await tester.ensureVisible(find.text('جلب بيانات المركز'));
    await tester.tap(find.text('جلب بيانات المركز'));
    await settle(tester);
    expect(find.text('تصدير المركز (CSV)'), findsOneWidget);
    expect(find.text('استيراد طلاب لهذا المركز'), findsOneWidget);
    expect(find.text('تنزيل'), findsWidgets);
  });

  testWidgets('مدرس غير موجود: بطاقة مصممة لا خطأ عام', (tester) async {
    view375(tester);
    await tester.pumpWidget(
      harness(const WorkspaceManagerView(teacherId: 'ghost')),
    );
    await settle(tester);
    expect(
      find.textContaining('مساحة العمل دي مش موجودة'),
      findsOneWidget,
    );
    expect(find.text('رجوع للمدرسين'), findsOneWidget);
  });

  testWidgets('إعلانات: عدّاد قراءة وحدود طول 200/4000', (tester) async {
    view375(tester, 3200);
    await tester.pumpWidget(harness(const PlatformAdminView()));
    await settle(tester);
    await tester.ensureVisible(find.text('أقسام اللوحة').first);
    await tester.pump();
    await tester.tap(find.text('أقسام اللوحة').first);
    await settle(tester);
    expect(find.text('قُرئت من 5 من 12 حساب'), findsOneWidget);
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    final lengths = fields.map((f) => f.maxLength).toSet();
    expect(lengths, containsAll(<int>[200, 4000]));
  });

  testWidgets('ذهبية 375: صفحة لوحة القيادة', (tester) async {
    view375(tester, 1600);
    await tester.pumpWidget(
      harness(const PlatformAdminView(), repo: _DashboardRepo()),
    );
    await settle(tester);
    await expectLater(
      find.byType(PlatformAdminView),
      matchesGoldenFile('goldens/admin_parity_dashboard_375.png'),
    );
  });

  testWidgets('ذهبية 375: إدارة مدرس (استخدام + مركز)', (tester) async {
    view375(tester, 2400);
    await tester.pumpWidget(
      harness(const WorkspaceManagerView(teacherId: 't1')),
    );
    await settle(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await settle(tester);
    await tester.ensureVisible(find.text('جلب بيانات المركز'));
    await tester.pump();
    await tester.tap(find.text('جلب بيانات المركز'));
    await settle(tester);
    await expectLater(
      find.byType(WorkspaceManagerView),
      matchesGoldenFile('goldens/admin_parity_workspace_375.png'),
    );
  });

  testWidgets('ذهبية 375: صفحة الأقسام (إعلانات بعدّاد)', (tester) async {
    view375(tester, 2400);
    await tester.pumpWidget(harness(const PlatformAdminView()));
    await settle(tester);
    await tester.ensureVisible(find.text('أقسام اللوحة').first);
    await tester.pump();
    await tester.tap(find.text('أقسام اللوحة').first);
    await settle(tester);
    await expectLater(
      find.byType(PlatformAdminView),
      matchesGoldenFile('goldens/admin_parity_sections_375.png'),
    );
  });
}

/// Fake بلوحة قيادة جاهزة (الافتراضي null = 0090 غائبة).
class _DashboardRepo extends FakePlatformAdminRepository {
  @override
  Future<PlatformDashboard?> dashboard() async => const PlatformDashboard(
        teachersTotal: 12,
        teachersNewThisMonth: 3,
        teachersNewLastMonth: 2,
        studentsTotal: 480,
        studentsNewThisMonth: 40,
        studentsNewLastMonth: 30,
        subscriptionsActive: 9,
        subscriptionsNewThisMonth: 2,
        subscriptionsNewLastMonth: 1,
        growth: [],
      );
}
