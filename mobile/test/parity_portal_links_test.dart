// اختبارات صفحة إدارة روابط البوابة `/portal-links` — مطابقة
// `PortalManagePage.tsx` في الويب: قواعد نقية (خريطة الرابط
// النشط + تصفية البحث) + فيوموديل (تحميل متوازٍ/حفظ فوري) +
// ذهبيات 375px فاتح/داكن وفراغ. التوليد:
// `flutter test --update-goldens test/parity_portal_links_test.dart`
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart'
    hide PortalAccessSettings;
import 'package:mister/features/portal/domain/portal_manage_rules.dart';
import 'package:mister/features/portal/ui/portal_manage_view.dart';
import 'package:mister/features/portal/ui/portal_manage_view_model.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

Student _student({
  required String id,
  required String name,
  String publicCode = 'ST1001XY',
  String? grade = '3 ثانوي',
  String? phone,
  String? guardianPhone = '01110000001',
  bool paused = false,
}) =>
    Student(
      id: id,
      teacherId: 't-1',
      publicCode: publicCode,
      name: name,
      grade: grade,
      phone: phone,
      guardianPhone: guardianPhone,
      paused: paused,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

GuardianAccessToken _token({
  required String id,
  required String studentId,
  required String expiresAt,
  String? revokedAt,
}) =>
    GuardianAccessToken(
      id: id,
      teacherId: 't-1',
      guardianId: 'gdn-1',
      studentId: studentId,
      expiresAt: expiresAt,
      revokedAt: revokedAt,
      lastUsedAt: null,
      createdAt: '2026-11-29T00:00:00.000Z',
    );

TeacherSettings _settings() => TeacherSettings.fromJson({
      'teacher_id': 't-1',
      'whatsapp_template': '',
      'center_share_percent': 0,
      'reminder_minutes': 0,
      'theme': 'auto',
      'created_at': '2026-11-01T00:00:00.000Z',
      'updated_at': '2026-11-01T00:00:00.000Z',
    });

class _StubStudents implements StudentsRepository {
  _StubStudents(this.students);
  final List<Student> students;

  @override
  Future<List<Student>> list(String teacherId) async => students;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

class _StubPortal implements PortalRepository {
  _StubPortal(this.tokens);
  final List<GuardianAccessToken> tokens;

  @override
  Future<List<GuardianAccessToken>> guardianTokens(
    String teacherId, {
    String? studentId,
  }) async =>
      tokens;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

class _StubSettings implements SettingsRepository {
  _StubSettings({this.failSave = false});
  final bool failSave;
  PortalAccessSettings? saved;

  @override
  Future<TeacherSettings> get(String teacherId) async => _settings();

  @override
  Future<void> updatePortalAccess(
    String teacherId,
    PortalAccessSettings access,
  ) async {
    if (failSave) throw AppError.unknown();
    saved = access;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

List<Student> _seedStudents() => [
      _student(id: 's1', name: 'أحمد محمد علي'),
      _student(
        id: 's2',
        name: 'مريم خالد سمير',
        publicCode: 'ST1002XY',
        grade: '2 ثانوي',
        guardianPhone: null,
      ),
      _student(id: 's3', name: 'طالب موقوف', paused: true),
    ];

List<GuardianAccessToken> _seedTokens() => [
      _token(
        id: 'gt-1',
        studentId: 's1',
        expiresAt: '2027-01-15T00:00:00.000Z',
      ),
      _token(
        id: 'gt-2',
        studentId: 's2',
        expiresAt: '2027-01-15T00:00:00.000Z',
        revokedAt: '2026-12-01T00:00:00.000Z',
      ),
    ];

List<Override> _overrides({
  List<Student>? students,
  List<GuardianAccessToken>? tokens,
  _StubSettings? settings,
}) =>
    [
      currentTeacherIdProvider.overrideWith((ref) async => 't-1'),
      studentsRepositoryProvider
          .overrideWithValue(_StubStudents(students ?? _seedStudents())),
      portalRepositoryProvider
          .overrideWithValue(_StubPortal(tokens ?? _seedTokens())),
      settingsRepositoryProvider
          .overrideWithValue(settings ?? _StubSettings()),
    ];

Widget _harness({required bool dark, List<Override>? overrides}) {
  return ProviderScope(
    overrides: overrides ?? _overrides(),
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
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: const PortalManageView(),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump();
}

void main() {
  setUpAll(() async {
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic + أيقونات Material صراحة (نمط screenshots_test.dart)
    // حتى تُرسَم الحروف العربية لا مربعات بديلة.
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

  group('قواعد نقية — مرآة PortalManagePage', () {
    final now = DateTime(2026, 12, 10);

    test('خريطة الرابط النشط: أول نشط فقط، الملغى والمنتهي خارجها', () {
      final map = activeLinkExpiryByStudent(
        [
          _token(
            id: 'a',
            studentId: 's1',
            expiresAt: '2026-12-01T00:00:00.000Z',
          ), // منتهٍ
          _token(
            id: 'b',
            studentId: 's1',
            expiresAt: '2027-01-15T00:00:00.000Z',
          ), // نشط — يدخل
          _token(
            id: 'c',
            studentId: 's1',
            expiresAt: '2027-03-01T00:00:00.000Z',
          ), // نشط ثانٍ — الأول يبقى
          _token(
            id: 'd',
            studentId: 's2',
            expiresAt: '2027-01-15T00:00:00.000Z',
            revokedAt: '2026-12-01T00:00:00.000Z',
          ), // ملغى
        ],
        now: now,
      );
      expect(map, {'s1': '2027-01-15T00:00:00.000Z'});
    });

    test('التصفية: الموقوف خارج، والبحث بالاسم/الكود/الموبايل/الصف', () {
      final students = _seedStudents();
      expect(
        filterPortalManageStudents(students, '').map((s) => s.id),
        ['s1', 's2'],
      );
      expect(
        filterPortalManageStudents(students, 'مريم').map((s) => s.id),
        ['s2'],
      );
      expect(
        filterPortalManageStudents(students, 'st1001').map((s) => s.id),
        ['s1'],
      );
      expect(
        filterPortalManageStudents(students, '01110000001').map((s) => s.id),
        ['s1'],
      );
      expect(
        filterPortalManageStudents(students, '2 ثانوي').map((s) => s.id),
        ['s2'],
      );
      expect(filterPortalManageStudents(students, 'موقوف'), isEmpty);
    });
  });

  group('الفيوموديل', () {
    test('التحميل يجمع الطلاب والروابط والإعدادات', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      container.read(portalManageViewModelProvider);
      await Future<void>.delayed(Duration.zero);
      await container
          .read(portalManageViewModelProvider.notifier)
          .load();
      final state = container.read(portalManageViewModelProvider);
      expect(state.data?.students.length, 3);
      expect(state.data?.activeExpiryByStudent.keys, ['s1']);
      expect(state.data?.access.ttlDays, 30);
      expect(state.data?.access.student[StudentSection.content], isTrue);
    });

    test('حفظ الإعدادات فوري + مفتاح توست النجاح', () async {
      final settings = _StubSettings();
      final container =
          ProviderContainer(overrides: _overrides(settings: settings));
      addTearDown(container.dispose);
      final vm = container.read(portalManageViewModelProvider.notifier);
      await vm.load();
      final next = container
          .read(portalManageViewModelProvider)
          .data!
          .access
          .copyWith(ttlDays: 90);
      await vm.saveAccess(next);
      final state = container.read(portalManageViewModelProvider);
      expect(settings.saved?.ttlDays, 90);
      expect(state.data?.access.ttlDays, 90);
      expect(state.messageKey, 'portal_access_saved_toast');
      expect(state.savingAccess, isFalse);
    });

    test('فشل الحفظ يعيد القيمة المحفوظة + مفتاح توست الخطأ', () async {
      final container = ProviderContainer(
        overrides: _overrides(settings: _StubSettings(failSave: true)),
      );
      addTearDown(container.dispose);
      final vm = container.read(portalManageViewModelProvider.notifier);
      await vm.load();
      final next = container
          .read(portalManageViewModelProvider)
          .data!
          .access
          .copyWith(ttlDays: 90);
      await vm.saveAccess(next);
      final state = container.read(portalManageViewModelProvider);
      expect(state.data?.access.ttlDays, 30);
      expect(state.errorKey, 'portal_access_save_error_toast');
    });
  });

  group('الواجهة 375px', () {
    Future<void> shot(
      WidgetTester tester,
      String name, {
      required bool dark,
      List<Override>? overrides,
    }) async {
      tester.view.physicalSize = const Size(375, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(dark: dark, overrides: overrides));
      await _settle(tester);
      await expectLater(
        find.byType(PortalManageView),
        matchesGoldenFile('goldens/$name.png'),
      );
    }

    testWidgets('قائمة الطلاب بحالة الرابط — فاتح', (tester) async {
      await shot(tester, 'parity_portal_links_light', dark: false);
      expect(find.text('أحمد محمد علي'), findsOneWidget);
      expect(find.text('مريم خالد سمير'), findsOneWidget);
      expect(find.text('طالب موقوف'), findsNothing);
      expect(find.textContaining('رابط نشط حتى'), findsOneWidget);
      expect(find.text('لا يوجد رابط'), findsOneWidget);
      expect(find.text('إدارة الرابط'), findsNWidgets(2));
    });

    testWidgets('قائمة الطلاب بحالة الرابط — داكن', (tester) async {
      await shot(tester, 'parity_portal_links_dark', dark: true);
    });

    testWidgets('لا طلاب نشطين — حالة فراغ مصممة', (tester) async {
      await shot(
        tester,
        'parity_portal_links_empty_light',
        dark: false,
        overrides: _overrides(students: const [], tokens: const []),
      );
      expect(find.text('مفيش طلاب نشطين'), findsOneWidget);
    });

    testWidgets('بحث بلا مطابق — حالة مصممة', (tester) async {
      tester.view.physicalSize = const Size(375, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(dark: false));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'zzz-no-match');
      await _settle(tester);
      expect(find.text('مفيش طالب مطابق لبحثك'), findsOneWidget);
    });
  });
}
