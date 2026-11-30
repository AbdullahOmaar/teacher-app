import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/analytics/data/fake_analytics_repository.dart';
import 'package:mister/features/analytics/ui/analytics_view.dart';
import 'package:mister/features/assistant/data/fake_assistant_service.dart';
import 'package:mister/features/assistant/ui/assistant_view.dart';
import 'package:mister/features/feedback/data/fake_teacher_feedback_repository.dart';
import 'package:mister/features/feedback/ui/feedback_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/notifications/data/fake_notifications_repository.dart';
import 'package:mister/features/notifications/ui/notifications_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات دخان لشاشات F2-T3 على بيانات Fake — كل شاشة تُبنى
/// وتحمّل بياناتها المزروعة بلا أخطاء وبلا نصوص خام.
/// المساعد صار شاتًا شغالًا في F3-T2 (لا سطح مطفأ) — اختبار
/// الدخان هنا يتحقق من الشات الفارغ فقط؛ والتغطية الكاملة
/// في `test/f3t2_assistant_chat_test.dart`.
List<Override> _fakeOverrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      analyticsRepositoryProvider.overrideWithValue(FakeAnalyticsRepository()),
      notificationsRepositoryProvider
          .overrideWithValue(FakeNotificationsRepository()),
      assistantServiceProvider.overrideWithValue(FakeAssistantService()),
      // F3-T9 — الملاحظات صارت شاشة حقيقية (لا حالة «قريبًا»):
      // الريبو + مساحة العمل + البوابة لفحص الملكية.
      teacherFeedbackRepositoryProvider
          .overrideWithValue(FakeTeacherFeedbackRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child) {
  return ProviderScope(
    overrides: _fakeOverrides(),
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
}

void main() {
  setUpAll(() {
    // مرساة زمنية ثابتة (سبت 2026-11-28 18:30) — نفس مرساة
    // لقطات فيز 1/F2-T2؛ التنبيهات الوهمية تبني «اليوم» عليها.
    FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
  });

  testWidgets('التحليلات: شهر مثبّت ومؤشراته تظهر', (tester) async {
    // نافذة طويلة حتى تُبنى القائمة الكسولة كلها دفعة واحدة.
    tester.view.physicalSize = const Size(375, 5000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _harness(const AnalyticsView(initialMonthStart: '2026-11-01')),
    );
    await _settle(tester);
    expect(find.text('نوفمبر 2026'), findsWidgets);
    expect(find.text('تحصيل آخر 6 شهور'), findsOneWidget);
    expect(find.text('طلاب نشطون الآن'), findsOneWidget);
    expect(find.text('أهم 3 رؤى'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('التحليلات: التنقل بين الشهور يبدّل التسمية', (tester) async {
    await tester.pumpWidget(
      _harness(const AnalyticsView(initialMonthStart: '2026-11-01')),
    );
    await _settle(tester);
    // في RTL: السهم الأيمن = الشهر السابق.
    await tester.tap(find.byIcon(Icons.chevron_right));
    await _settle(tester);
    expect(find.text('أكتوبر 2026'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الإشعارات: الأقسام وإجراءات المتأخرات تظهر', (tester) async {
    // نافذة طويلة حتى تُبنى القائمة الكسولة كلها دفعة واحدة.
    tester.view.physicalSize = const Size(375, 5000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(const NotificationsView()));
    await _settle(tester);
    expect(find.text('الإشعارات'), findsOneWidget);
    expect(find.text('نسخ قائمة المتأخرات'), findsOneWidget);
    expect(find.text('حضور اليوم لسه متسجلش'), findsOneWidget);
    expect(find.text('متأخرات الدفع'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('المساعد: شات فارغ بإجراءات سريعة وصندوق كتابة',
      (tester) async {
    tester.view.physicalSize = const Size(375, 5000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(const AssistantView()));
    await _settle(tester);
    expect(find.text('المتأخرات'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.send), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الملاحظات: القائمة الحقيقية تظهر (F3-T9)',
      (tester) async {
    await tester.pumpWidget(_harness(const FeedbackView()));
    await _settle(tester);
    expect(find.text('ملاحظاتك لفريق مستر'), findsOneWidget);
    expect(find.text('ملاحظات الحساب'), findsOneWidget);
    expect(find.text('رابط الحجز لا يفتح من بعض الهواتف.'), findsOneWidget);
    expect(find.text('1 غير مقروءة'), findsOneWidget);
    expect(find.text('قريباً'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
