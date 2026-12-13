import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_team.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/sections/team_section.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// فريق أدمن المنصة (0120) — مزامنة الويب `/admin/team`:
/// تحليل/تصنيف نقي + قسم الواجهة بحالاته (جاهز/أخير/فراغ/قريبًا)
/// وتدفقا المنح والسحب على الوهمي + ذهبيات 375px.
void main() {
  setUpAll(() async {
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة.
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    // أيقونات Material خط أيضًا — تُحمَّل من حزمة الأصول حتى لا تظهر
    // كمربعات بديلة في اللقطات.
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  group('منطق نقي — مرآة team.ts', () {
    test('parsePlatformAdminTeam يتخطى المشوّه ويسقط لقيم آمنة', () {
      final team = parsePlatformAdminTeam([
        {
          'user_id': 'u1',
          'email': 'a@example.com',
          'granted_by': null,
          'granted_by_email': '',
          'note': 'ملاحظة',
          'created_at': '2026-11-01T00:00:00Z',
          'is_self': true,
        },
        {'user_id': '', 'email': 'b@example.com'},
        {'user_id': 'u3'},
        {
          'user_id': 'u4',
          'email': 'd@example.com',
          'created_at': 42,
          'is_self': 'yes',
        },
      ]);
      expect(team.length, 2);
      expect(team.first.isSelf, isTrue);
      expect(team.first.grantedByEmail, isNull);
      expect(team.first.note, 'ملاحظة');
      expect(team.last.createdAt, '');
      expect(team.last.isSelf, isFalse);
    });

    test('canRevokeAdmin — الأخير لا يُسحب', () {
      expect(canRevokeAdmin(0), isFalse);
      expect(canRevokeAdmin(1), isFalse);
      expect(canRevokeAdmin(2), isTrue);
    });

    test('تصنيف أخطاء المنح والسحب بالرسالة', () {
      expect(
        classifyGrantError('already a platform admin'),
        GrantAdminErrorKind.alreadyAdmin,
      );
      expect(
        classifyGrantError('user not found'),
        GrantAdminErrorKind.notFound,
      );
      expect(classifyGrantError('boom'), GrantAdminErrorKind.generic);
      expect(classifyGrantError(null), GrantAdminErrorKind.generic);
      expect(
        classifyRevokeError('cannot revoke the last platform admin'),
        RevokeAdminErrorKind.lastAdmin,
      );
      expect(
        classifyRevokeError('not a platform admin'),
        RevokeAdminErrorKind.generic,
      );
    });
  });

  Future<ProviderContainer> pumpSection(
    WidgetTester tester,
    FakePlatformAdminRepository repo, {
    bool dark = false,
    Size size = const Size(375, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        platformAdminRepositoryProvider.overrideWithValue(repo),
        authGatewayProvider
            .overrideWithValue(FakeAuthGateway(currentUserId: 'admin-self')),
      ],
    );
    addTearDown(container.dispose);
    container.read(platformAdminSectionsViewModelProvider.notifier).start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: AdminTeamSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    return container;
  }

  group('قسم فريق الأدمن — واجهة', () {
    testWidgets('جاهز: عضوان + أنت + نموذج منح + سحب', (tester) async {
      await pumpSection(tester, FakePlatformAdminRepository());
      expect(find.text('فريق الأدمن'), findsOneWidget);
      expect(find.textContaining('demo@teacher-app.com'), findsWidgets);
      expect(find.textContaining('(أنت)'), findsOneWidget);
      expect(find.textContaining('بذرة يدوية عند الإعداد'), findsOneWidget);
      expect(find.textContaining('ملاحظة المنح: مساعد إدارة'), findsOneWidget);
      expect(find.text('سحب الصفة'), findsNWidgets(2));
      expect(find.text('منح صفة أدمن'), findsOneWidget);
      expect(find.text('منح الصفة'), findsOneWidget);
    });

    testWidgets('الأخير: لا زر سحب + تلميح الحارس', (tester) async {
      await pumpSection(
        tester,
        FakePlatformAdminRepository(
          teamMembers: const [
            PlatformAdminMember(
              userId: 'only',
              email: 'only@example.com',
              createdAt: '2026-11-01T00:00:00Z',
              isSelf: true,
            ),
          ],
        ),
      );
      expect(find.text('سحب الصفة'), findsNothing);
      expect(
        find.text('الأدمن الأخير لا يمكن سحبه — المنصة لا تُترك بلا أدمن أبداً.'),
        findsOneWidget,
      );
    });

    testWidgets('فراغ: رسالة مصممة ونموذج المنح ظاهر', (tester) async {
      await pumpSection(
        tester,
        FakePlatformAdminRepository(teamMembers: const []),
      );
      expect(find.text('لا أعضاء في الفريق لسه.'), findsOneWidget);
      expect(find.text('منح صفة أدمن'), findsOneWidget);
    });

    testWidgets('غياب 0120: قريبًا وبلا نموذج منح', (tester) async {
      await pumpSection(
        tester,
        FakePlatformAdminRepository(teamMissing: true),
      );
      expect(find.text('منح صفة أدمن'), findsNothing);
      expect(find.text('سحب الصفة'), findsNothing);
    });

    testWidgets('منح مكرر: رسالة مصممة؛ ومنح جديد يظهر في القائمة',
        (tester) async {
      await pumpSection(tester, FakePlatformAdminRepository());
      final fields = find.byType(TextField);
      await tester.enterText(fields.first, 'admin@example.com');
      await tester.tap(find.text('منح الصفة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('الحساب ده أدمن منصة أصلاً.'), findsOneWidget);

      await tester.enterText(fields.first, 'new@example.com');
      await tester.tap(find.text('منح الصفة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(
        find.text('تم المنح — العضو الجديد ظاهر في القائمة.'),
        findsOneWidget,
      );
      expect(find.textContaining('new@example.com'), findsOneWidget);
    });

    testWidgets('منح بلا بريد: رسالة لا حساب (سلوك الويب)', (tester) async {
      await pumpSection(tester, FakePlatformAdminRepository());
      await tester.tap(find.text('منح الصفة'));
      await tester.pump();
      expect(
        find.text('لا حساب مصادقة بهذا البريد/المعرّف — المنح لحسابات قائمة فقط.'),
        findsOneWidget,
      );
    });

    testWidgets('سحب بتأكيد: تأكيد/إلغاء ثم يختفي العضو', (tester) async {
      await pumpSection(tester, FakePlatformAdminRepository());
      await tester.tap(find.text('سحب الصفة').last);
      await tester.pump();
      expect(find.text('تأكيد'), findsOneWidget);
      expect(find.text('إلغاء'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pump();
      expect(find.text('تأكيد'), findsNothing);

      await tester.tap(find.text('سحب الصفة').last);
      await tester.pump();
      await tester.tap(find.text('تأكيد'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.textContaining('admin@example.com'), findsNothing);
      // بقي عضو واحد: زر السحب يختفي ويظهر تلميح الأخير.
      expect(find.text('سحب الصفة'), findsNothing);
    });

    testWidgets('سحب مرفوض خادميًا: رسالة الأخير تحت الصف', (tester) async {
      await pumpSection(
        tester,
        FakePlatformAdminRepository(
          revokeError: const AppError(
            kind: AppErrorKind.conflict,
            arbKey: 'platform_admin_team_revoke_last_error',
          ),
        ),
      );
      await tester.tap(find.text('سحب الصفة').last);
      await tester.pump();
      await tester.tap(find.text('تأكيد'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('لا يمكن سحب الأدمن الأخير.'), findsOneWidget);
    });
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('ذهبية قسم فريق الأدمن 375px ($suffix)', (tester) async {
      await pumpSection(tester, FakePlatformAdminRepository(), dark: dark);
      await expectLater(
        find.byType(AdminTeamSection),
        matchesGoldenFile('goldens/parity_admin_team_$suffix.png'),
      );
    });
  }
}
