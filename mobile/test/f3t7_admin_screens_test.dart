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
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات شاشات أدمن المنصة (F3-T7): اللوحة على بيانات الـFake
/// (حالة الديمو) + شاشة الرفض المصممة + مدخل الإعدادات المشروط.
void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    // الخط الحقيقي حتى تطابق قياسات التخطيط الإنتاج (بلا خط
    // الاختبار البديل تتضخم النصوص العربية وتفيض صفوف سليمة).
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

  Widget harness(Widget child, {FakePlatformAdminRepository? repo}) {
    return ProviderScope(
      overrides: [
        platformAdminRepositoryProvider
            .overrideWithValue(repo ?? FakePlatformAdminRepository()),
        authGatewayProvider
            .overrideWithValue(FakeAuthGateway(currentUserId: 'admin-uid')),
        settingsRepositoryProvider
            .overrideWithValue(FakeSettingsRepository()),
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

  /// تمرير سكرول الصفحة الرئيسي (أكبر مدى تمرير) خطوات حتى
  /// يظهر الهدف أو ينفد المحتوى — `scrollUntilVisible` الافتراضي
  /// يقع مع تعدد السكرولابلز المتداخلة في هذه الشاشات.
  Future<void> scrollMainUntil(
    WidgetTester tester,
    Finder finder, {
    bool untilFound = true,
  }) async {
    ScrollPosition mainPosition() {
      ScrollPosition? best;
      for (final state
          in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
        if (best == null ||
            state.position.maxScrollExtent > best.maxScrollExtent) {
          best = state.position;
        }
      }
      return best!;
    }

    for (var step = 0; step < 60; step++) {
      final found = finder.evaluate().isNotEmpty;
      if (found == untilFound) return;
      final position = mainPosition();
      final next = (position.pixels + 300)
          .clamp(0.0, position.maxScrollExtent)
          .toDouble();
      if (next == position.pixels && !untilFound) return;
      position.jumpTo(next);
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('لوحة الأدمن', () {
    testWidgets('الأدمن: اللوحة تفتح بأقسامها وشريط الجهاز الجديد',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness(const PlatformAdminView()));
      await settle(tester);
      expect(find.text('لوحة أدمن المنصة'), findsOneWidget);
      // «رجوع للتطبيق» دائم في الرأس الثابت (مرآة AdminLayout).
      expect(find.text('رجوع للتطبيق'), findsOneWidget);
      // الـFake فيه جهاز غير موثوق ⇒ الشريط ظاهر (بلا زر تجاهل).
      expect(find.text('جهاز جديد سجّل دخول'), findsOneWidget);
      // صفحة الأقسام المستقلة: النظرة العامة وقسم واتساب «قريبًا».
      await tester.ensureVisible(find.text('أقسام اللوحة').first);
      await tester.pump();
      await tester.tap(find.text('أقسام اللوحة').first);
      await settle(tester);
      expect(find.text('المنصة في أرقام'), findsOneWidget);
      await scrollMainUntil(tester, find.text('إعدادات واتساب المنصة'));
      await tester.pump();
      expect(
        find.textContaining('لا يوجد رقم واتساب للمنصة بعد'),
        findsOneWidget,
      );
    });

    testWidgets('غير الأدمن: شاشة رفض مصممة بلا أي خطأ خام', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(
          const PlatformAdminView(),
          repo: FakePlatformAdminRepository(isAdmin: false),
        ),
      );
      await settle(tester);
      expect(find.text('الصفحة دي لإدارة المنصة بس'), findsOneWidget);
      expect(find.textContaining('مش حساب أدمن منصة'), findsOneWidget);
      // بلا أي قسم من أقسام اللوحة.
      expect(find.text('المنصة في أرقام'), findsNothing);
    });
  });

  group('مدخل الإعدادات', () {
    testWidgets('يظهر للأدمن', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness(const SettingsView()));
      await settle(tester);
      await scrollMainUntil(tester, find.text('لوحة أدمن المنصة'));
      expect(find.text('لوحة أدمن المنصة'), findsOneWidget);
    });

    testWidgets('مخفي لغير الأدمن (إخفاء عرض — الـRPC هو التفويض)',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(
          const SettingsView(),
          repo: FakePlatformAdminRepository(isAdmin: false),
        ),
      );
      await settle(tester);
      // مرّر القائمة كلها للأسفل: الصف غير موجود أصلًا.
      await scrollMainUntil(
        tester,
        find.text('لوحة أدمن المنصة'),
        untilFound: false,
      );
      expect(find.text('لوحة أدمن المنصة'), findsNothing);
    });
  });
}
