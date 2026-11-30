import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/feedback/data/fake_teacher_feedback_repository.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/ui/feedback_view.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات ودجت بطاقة إرسال الملاحظات (عقود v3.8 §9-6 —
/// مرآة بطاقة الإرسال في `FeedbackSection.tsx`).

List<Override> _overrides({
  FakeTeacherFeedbackRepository? feedback,
  FakeTeacherRepository? teacher,
}) =>
    [
      teacherFeedbackRepositoryProvider.overrideWithValue(
        feedback ?? FakeTeacherFeedbackRepository(),
      ),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Future<void> _pump(
  WidgetTester tester, {
  FakeTeacherFeedbackRepository? feedback,
  FakeTeacherRepository? teacher,
}) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(feedback: feedback, teacher: teacher),
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        home: const FeedbackView(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1000));
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1000));
  await tester.pump();
}

void main() {
  setUpAll(() async {
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — بدونها
    // تُرسَم الحروف العربية بخط احتياطي أعرض فيفيض صف
    // الشارات (نفس هارنس لقطات F3-T9).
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

  group('بطاقة إرسال الملاحظات', () {
    testWidgets('تظهر للمالك: العنوان + الأنواع الأربعة + زر الإرسال',
        (tester) async {
      await _pump(tester);
      expect(find.text('اكتب ملاحظة جديدة'), findsOneWidget);
      // «اقتراح» و«إشادة» يظهران مرتين: رقاقة في البطاقة +
      // شارة نوع في القائمة.
      expect(find.text('اقتراح'), findsWidgets);
      expect(find.text('إشادة'), findsWidgets);
      expect(find.text('أخرى'), findsOneWidget);
      expect(find.text('إرسال الملاحظة'), findsOneWidget);
      // والقائمة تحته كما كانت.
      expect(find.text('ملاحظات الحساب'), findsOneWidget);
    });

    testWidgets('إرسال فارغ ⇒ خطأ الحقل وبلا نداء', (tester) async {
      final repo = FakeTeacherFeedbackRepository();
      await _pump(tester, feedback: repo);
      await tester.tap(find.text('إرسال الملاحظة'));
      await _settle(tester);
      expect(find.text('اكتب نص الملاحظة الأول.'), findsOneWidget);
      expect(repo.submitted, isEmpty);
    });

    testWidgets('إرسال ناجح ⇒ توست + مسح الحقل + الملاحظة أول القائمة',
        (tester) async {
      final repo = FakeTeacherFeedbackRepository();
      await _pump(tester, feedback: repo);
      // اختيار نوع غير الافتراضي — أول مطابقة هي الرقاقة
      // (شارة «مشكلة» في القائمة تأتي بعدها).
      await tester.tap(find.text('مشكلة').first);
      await tester.pump();
      await tester.enterText(
        find.byType(TextField),
        'ملاحظة جديدة من الاختبار.',
      );
      await tester.tap(find.text('إرسال الملاحظة'));
      await _settle(tester);
      expect(find.text('وصلتنا ملاحظتك — شكراً لك'), findsOneWidget);
      expect(
        repo.submitted.single,
        (
          kind: FeedbackKind.problem,
          body: 'ملاحظة جديدة من الاختبار.',
        ),
      );
      // الحقل مُسح (النص الظاهر في القائمة هو الصف الجديد).
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text ?? '', isEmpty);
      expect(find.text('ملاحظة جديدة من الاختبار.'), findsOneWidget);
    });

    testWidgets('فشل الإرسال ⇒ توست الخطأ والحقل باقٍ', (tester) async {
      final repo = FakeTeacherFeedbackRepository();
      await _pump(tester, feedback: repo);
      // الخطأ يُضبط بعد التحميل الأول (وإلا فشلت القراءة نفسها
      // وعُرضت حالة الخطأ بلا بطاقة).
      repo.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'feedback_send_error',
      );
      await tester.enterText(find.byType(TextField), 'شكرًا.');
      await tester.tap(find.text('إرسال الملاحظة'));
      await _settle(tester);
      expect(
        find.text('تعذّر إرسال الملاحظة — حاول تاني.'),
        findsOneWidget,
      );
      expect(repo.submitted, isEmpty);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text ?? '', 'شكرًا.');
    });

    testWidgets('المساعد: البطاقة + ملاحظة المالك فقط بلا قائمة',
        (tester) async {
      await _pump(
        tester,
        teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
      );
      expect(find.text('اكتب ملاحظة جديدة'), findsOneWidget);
      expect(find.text('إرسال الملاحظة'), findsOneWidget);
      expect(
        find.text(
          'قائمة ملاحظات الحساب يراها مالك السنتر فقط — ملاحظتك أنت اتبعتت ووصلت.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('رابط الحجز لا يفتح من بعض الهواتف.'),
        findsNothing,
      );
    });
  });
}
