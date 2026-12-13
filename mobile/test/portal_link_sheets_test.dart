// اختبارات شيتَي إدارة روابط البوابة (D2/D4/D5) — دوال العرض
// الآمنة، حد 20/المزيد، حالة الحساب القائم، التوليد/الإلغاء على
// Fake، وذهبيات 375px للشيتين.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/token_lifecycle.dart';
import 'package:mister/features/portal/ui/portal_link_sheet_view_model.dart';
import 'package:mister/features/portal/ui/portal_link_sheets.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

Student _student() => Student(
      id: 'st-1',
      teacherId: 't-1',
      publicCode: 'T-001',
      name: 'طالب تجريبي',
      grade: 'الصف الثالث',
      phone: '01012345678',
      guardianName: 'ولي تجريبي',
      guardianPhone: '01112345678',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

GuardianAccessToken _guardianToken(
  int i, {
  String? revokedAt,
  String? expiresAt,
  String? lastUsedAt,
  String? createdAt,
}) =>
    GuardianAccessToken(
      id: 'gt-$i',
      teacherId: 't-1',
      guardianId: 'gdn-1',
      studentId: 'st-1',
      expiresAt: expiresAt ?? '2027-01-15T10:00:00.000Z',
      revokedAt: revokedAt,
      lastUsedAt: lastUsedAt,
      createdAt: createdAt ??
          '2026-11-${(10 + i % 18).toString().padLeft(2, '0')}T10:00:00.000Z',
    );

List<Override> _overrides(FakePortalRepository repo) => [
      portalRepositoryProvider.overrideWithValue(repo),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
    ];

Widget _harness(Widget child, FakePortalRepository repo) {
  return ProviderScope(
    overrides: _overrides(repo),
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
      home: Scaffold(body: child),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUpAll(() async {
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
    AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
  });

  group('D4 دوال العرض الآمنة', () {
    PortalTokenRow row({
      String createdAt = '2026-11-28T10:00:00.000Z',
      String expiresAt = '2026-12-28T10:00:00.000Z',
      String? revokedAt,
    }) =>
        PortalTokenRow(
          id: 'x',
          createdAt: createdAt,
          expiresAt: expiresAt,
          revokedAt: revokedAt,
          lastUsedAt: null,
        );

    test('انتهاء بعد الإنشاء يُعرض، وقبله/مساويه يسقط', () {
      expect(displayExpiresAt(row()), '2026-12-28T10:00:00.000Z');
      expect(
        displayExpiresAt(row(expiresAt: '2026-11-21T10:00:00.000Z')),
        isNull,
      );
      expect(
        displayExpiresAt(row(expiresAt: '2026-11-28T10:00:00.000Z')),
        isNull,
      );
    });

    test('إلغاء قبل الإنشاء يسقط والحالة تبقى ملغي', () {
      final corrupt = row(revokedAt: '2026-11-21T10:00:00.000Z');
      expect(displayRevokedAt(corrupt), isNull);
      expect(corrupt.status(), TokenStatus.revoked);
      expect(
        displayRevokedAt(row(revokedAt: '2026-11-29T10:00:00.000Z')),
        '2026-11-29T10:00:00.000Z',
      );
      expect(displayRevokedAt(row()), isNull);
    });

    test('waLink مرآة الويب بما فيه دفاع MR-D82', () {
      expect(waLink('01012345678'), 'https://wa.me/201012345678');
      expect(waLink('1012345678'), 'https://wa.me/201012345678');
      expect(waLink('+20 101 234 5678'), 'https://wa.me/201012345678');
      expect(waLink('00201012345678'), 'https://wa.me/201012345678');
      expect(waLink(null), isNull);
      expect(waLink(''), isNull);
    });

    test('effectiveGuardian: الاسم والهاتف الاحتياطيان', () {
      final g = effectiveGuardian(
        guardianName: '  ',
        guardianPhone: null,
        studentPhone: '01012345678',
        fallbackName: 'ولي أمر طالب',
      );
      expect(g.name, 'ولي أمر طالب');
      expect(g.phone, '01012345678');
    });
  });

  group('الفيوموديل', () {
    Future<ProviderContainer> container(FakePortalRepository repo) async {
      final c = ProviderContainer(overrides: _overrides(repo));
      addTearDown(c.dispose);
      return c;
    }

    test('D2 ولي الأمر: حساب قائم بمطابقة guardian_id', () async {
      final c = await container(FakePortalRepository());
      const arg = (teacherId: 't-1', studentId: 'st-1');
      c.read(guardianLinkSheetViewModelProvider(arg));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final state = c.read(guardianLinkSheetViewModelProvider(arg));
      expect(state.hasPasswordAccount, isTrue);
      expect(state.account?.username, 'guardian-demo');
      expect(state.targetId, 'gdn-1');
      expect(state.isOwner, isTrue);
    });

    test('D2 الطالب: بلا حساب يبقى التوليد، وبحساب يُخفى', () async {
      const arg = (teacherId: 't-1', studentId: 'st-1');
      final noAccount = await container(
        FakePortalRepository(accounts: const []),
      );
      noAccount.read(studentLinkSheetViewModelProvider(arg));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(
        noAccount
            .read(studentLinkSheetViewModelProvider(arg))
            .hasPasswordAccount,
        isFalse,
      );

      final withAccount = await container(
        FakePortalRepository(
          accounts: const [
            PortalAccount(
              id: 'acc-st',
              teacherId: 't-1',
              studentId: 'st-1',
              guardianId: null,
              role: PortalAccountRole.student,
              username: 'T-001',
              isActive: true,
              lastLoginAt: null,
              createdAt: '2026-11-29T00:00:00.000Z',
            ),
          ],
        ),
      );
      withAccount.read(studentLinkSheetViewModelProvider(arg));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(
        withAccount
            .read(studentLinkSheetViewModelProvider(arg))
            .hasPasswordAccount,
        isTrue,
      );
    });

    test('التوليد والإلغاء على Fake + ترتيب الأحدث أولًا', () async {
      final repo = FakePortalRepository(
        guardianTokens: [_guardianToken(1), _guardianToken(2)],
        accounts: const [],
      );
      final c = await container(repo);
      const arg = (teacherId: 't-1', studentId: 'st-1');
      final vm = c.read(guardianLinkSheetViewModelProvider(arg).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 600));

      await vm.generate();
      var state = c.read(guardianLinkSheetViewModelProvider(arg));
      expect(state.freshRawToken, isNotNull);
      expect(state.generateError, isFalse);

      await vm.revoke('gt-1');
      state = c.read(guardianLinkSheetViewModelProvider(arg));
      final tokens = (state.tokens as UiData<List<PortalTokenRow>>).value;
      expect(
        tokens.first.createdAt.compareTo(tokens.last.createdAt),
        greaterThanOrEqualTo(0),
      );
      expect(
        tokens.firstWhere((t) => t.id == 'gt-1').status(),
        TokenStatus.revoked,
      );
    });

    test('تعيين كلمة سر ينشئ الحساب ويقلب حالة D2', () async {
      final repo = FakePortalRepository(accounts: const []);
      final c = await container(repo);
      const arg = (teacherId: 't-1', studentId: 'st-1');
      final vm = c.read(studentLinkSheetViewModelProvider(arg).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await vm.setPassword('secret1');
      final state = c.read(studentLinkSheetViewModelProvider(arg));
      expect(state.justSetUsername, 'student-demo');
      expect(state.hasPasswordAccount, isTrue);
    });
  });

  group('الواجهة', () {
    testWidgets('D2: شرح كلمة السر بدل زر التوليد (ولي الأمر)', (tester) async {
      tester.view.physicalSize = const Size(375, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          GuardianLinkSheetView(student: _student()),
          FakePortalRepository(),
        ),
      );
      await _settle(tester);
      expect(find.text('ولي الأمر عنده كلمة سر دخول'), findsOneWidget);
      expect(find.text('توليد رابط ولي الأمر'), findsNothing);
      expect(find.text('توليد رابط جديد إضافي'), findsNothing);
      expect(find.text('حساب الدخول'), findsOneWidget);
    });

    testWidgets('D5: أحدث 20 + عرض المزيد بالباقي', (tester) async {
      tester.view.physicalSize = const Size(375, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakePortalRepository(
        guardianTokens: [for (var i = 0; i < 25; i++) _guardianToken(i)],
        accounts: const [],
      );
      await tester.pumpWidget(
        _harness(GuardianLinkSheetView(student: _student()), repo),
      );
      await _settle(tester);
      expect(find.text('نشط'), findsNWidgets(20));
      expect(find.text('عرض المزيد — 5 رابط إضافي'), findsOneWidget);
      await tester.ensureVisible(find.text('عرض المزيد — 5 رابط إضافي'));
      await tester.tap(find.text('عرض المزيد — 5 رابط إضافي'));
      await tester.pump();
      expect(find.text('نشط'), findsNWidgets(25));
    });

    testWidgets('D4: تواريخ فاسدة لا تُرسم والحالة تبقى', (tester) async {
      tester.view.physicalSize = const Size(375, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakePortalRepository(
        guardianTokens: [
          _guardianToken(
            1,
            createdAt: '2026-11-28T10:00:00.000Z',
            revokedAt: '2026-11-21T10:00:00.000Z',
            expiresAt: '2026-11-21T10:00:00.000Z',
          ),
        ],
        accounts: const [],
      );
      await tester.pumpWidget(
        _harness(GuardianLinkSheetView(student: _student()), repo),
      );
      await _settle(tester);
      expect(find.text('ملغي'), findsOneWidget);
      expect(find.textContaining('اتلغى:'), findsNothing);
      expect(find.textContaining('بيخلص:'), findsNothing);
      expect(find.textContaining('اتعمل:'), findsOneWidget);
    });

    testWidgets('التوليد يعرض الرابط الجديد مرة واحدة', (tester) async {
      tester.view.physicalSize = const Size(375, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakePortalRepository(
        studentTokens: const [],
        accounts: const [],
      );
      await tester.pumpWidget(
        _harness(StudentLinkSheetView(student: _student()), repo),
      );
      await _settle(tester);
      await tester.ensureVisible(find.text('توليد رابط بوابة الطالب'));
      await tester.tap(find.text('توليد رابط بوابة الطالب'));
      await _settle(tester);
      expect(
        find.text('الرابط الجديد جاهز — بيظهر هنا مرة واحدة بس'),
        findsOneWidget,
      );
      expect(find.textContaining('/student-portal?t='), findsOneWidget);
      expect(find.text('إرسال واتساب'), findsOneWidget);
    });

    testWidgets('ذهبية 375 شيت ولي الأمر (حساب قائم)', (tester) async {
      tester.view.physicalSize = const Size(375, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          GuardianLinkSheetView(student: _student()),
          FakePortalRepository(),
        ),
      );
      await _settle(tester);
      await expectLater(
        find.byType(GuardianLinkSheetView),
        matchesGoldenFile('goldens/portal_link_guardian_light.png'),
      );
    });

    testWidgets('ذهبية 375 شيت الطالب (توليد)', (tester) async {
      tester.view.physicalSize = const Size(375, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakePortalRepository(
        studentTokens: const [
          StudentAccessToken(
            id: 'stt-1',
            teacherId: 't-1',
            studentId: 'st-1',
            expiresAt: '2027-01-15T10:00:00.000Z',
            revokedAt: null,
            lastUsedAt: '2026-11-30T10:00:00.000Z',
            createdAt: '2026-11-29T10:00:00.000Z',
          ),
        ],
        accounts: const [],
      );
      await tester.pumpWidget(
        _harness(StudentLinkSheetView(student: _student()), repo),
      );
      await _settle(tester);
      await expectLater(
        find.byType(StudentLinkSheetView),
        matchesGoldenFile('goldens/portal_link_student_light.png'),
      );
    });
  });
}
