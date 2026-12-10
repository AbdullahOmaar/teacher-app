// اختبارات F3-T10 — ويدجت شاشة إدارة الفريق (عقود v3.6 §9-8).
//
// يغطي: الحالة المحمّلة (العنوان + المقدمة + سطر الحد + بطاقتا
// الدعوة + المعلّقة + الأعضاء)، حالة «مالك فقط»، حالة الفراغ،
// حالة الخطأ، وخطوتا تأكيد الإيقاف عبر النقر.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/ui/team_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

List<Override> _overrides({
  FakeTeamRepository? team,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) => [
      teamRepositoryProvider.overrideWithValue(team ?? FakeTeamRepository()),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child, {List<Override>? overrides}) => ProviderScope(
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
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      ),
    );

void main() {
  group('TeamView', () {
    testWidgets('محمّلة: العنوان + الحد + بطاقتا الدعوة + معلّقة + عضو',
        (tester) async {
      await tester.pumpWidget(_harness(const TeamView()));
      await tester.pumpAndSettle();

      expect(find.text('فريق العمل (المساعدون)'), findsOneWidget);
      expect(find.text('أعضاء الفريق: 2 من 5'), findsOneWidget);
      expect(find.text('دعوة بالبريد الإلكتروني'), findsOneWidget);
      expect(find.text('إضافة باليوزرنيم أو التليفون'), findsOneWidget);
      expect(
        find.text(
          'دعوات معلّقة (1) — بتتفعّل تلقائياً عند دخول صاحب البريد',
        ),
        findsOneWidget,
      );
      expect(find.text('new@example.com'), findsOneWidget);
      expect(find.text('أعضاء الفريق الحاليون'), findsOneWidget);
      expect(find.text('مساعد الديمو'), findsOneWidget);
      expect(find.text('@demo.assistant'), findsOneWidget);
      // ملاحظة قفل صلاحية المالية تحت رقائق الصلاحيات.
      expect(find.textContaining('عرض المالية'), findsWidgets);
      // زر الإرسال ظاهر دائمًا؛ ورابط mailto (`settings_notify_by_email`)
      // يظهر فقط عندما يكون البريد صالحًا.
      expect(find.text('إرسال الدعوة'), findsOneWidget);
      expect(find.text('إخطار المساعد بالبريد (اختياري)'), findsNothing);
    });

    testWidgets('غير المالك ⇒ حالة «مالك فقط» بلا قائمة', (tester) async {
      await tester.pumpWidget(
        _harness(
          const TeamView(),
          overrides: _overrides(
            teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('للمالك فقط'), findsOneWidget);
      expect(find.text('أعضاء الفريق الحاليون'), findsNothing);
    });

    testWidgets('فراغ: حالة فراغ الأعضاء', (tester) async {
      await tester.pumpWidget(
        _harness(
          const TeamView(),
          overrides: _overrides(team: FakeTeamRepository.empty()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لا يوجد مساعدون بعد'), findsOneWidget);
      expect(
        find.text(
          'دعوات معلّقة (1) — بتتفعّل تلقائياً عند دخول صاحب البريد',
        ),
        findsNothing,
      );
      expect(find.text('أعضاء الفريق: 0 من 5'), findsOneWidget);
    });

    testWidgets('خطأ التحميل ⇒ حالة خطأ مع إعادة المحاولة', (tester) async {
      final team = FakeTeamRepository()..errorToThrow = AppError.network();
      await tester.pumpWidget(
        _harness(const TeamView(), overrides: _overrides(team: team)),
      );
      await tester.pumpAndSettle();

      expect(find.text('حصلت مشكلة في التحميل'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
    });

    testWidgets(
        'فشل currentWorkspace() في أول تحميل ⇒ حالة خطأ لا «مالك فقط» (QA #187)',
        (tester) async {
      // المسار الذي كان يمرّ من الـCI: الوهمية تنجح في
      // `currentWorkspace()` والفشل يأتي بعدها (بعد `isOwner=true`)؛
      // هنا الفشل نفسه في `currentWorkspace()` (بلا مدرّس نشط في
      // نافذة 45ث / فشل شبكة) — فالشاشة كانت تعرض «مالك فقط».
      final teacher = FakeTeacherRepository()
        ..workspaceError = AppError.noTeacher();
      await tester.pumpWidget(
        _harness(const TeamView(), overrides: _overrides(teacher: teacher)),
      );
      await tester.pumpAndSettle();

      expect(find.text('حصلت مشكلة في التحميل'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('للمالك فقط'), findsNothing);

      // إعادة المحاولة بعد زوال الخطأ ⇒ القائمة.
      teacher.workspaceError = null;
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();

      expect(find.text('أعضاء الفريق الحاليون'), findsOneWidget);
      expect(find.text('للمالك فقط'), findsNothing);
    });

    testWidgets('الإيقاف: نقرة أولى ⇒ تأكيد، ونقرة ثانية ⇒ موقوف',
        (tester) async {
      await tester.pumpWidget(_harness(const TeamView()));
      await tester.pumpAndSettle();

      // بطاقة العضو تحت الطيّ في منفذ 800×600 — مرّرها للظهور
      // قبل النقر (مرآة `scrollUntilVisible` في اختبارات الويب).
      await tester.ensureVisible(find.text('إيقاف العضو مؤقتاً'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إيقاف العضو مؤقتاً'));
      await tester.pump();

      expect(find.text('أيوه، إيقاف مؤقت'), findsOneWidget);
      expect(find.text('إلغاء'), findsOneWidget);

      await tester.tap(find.text('أيوه، إيقاف مؤقت'));
      await tester.pumpAndSettle();

      expect(find.text('موقوف'), findsOneWidget);
      expect(find.text('إعادة تفعيل العضو'), findsOneWidget);
    });

    testWidgets('الدعوة بالبريد: رابط mailto يظهر عند بريد صالح',
        (tester) async {
      await tester.pumpWidget(_harness(const TeamView()));
      await tester.pumpAndSettle();

      // تسمية `AppField` نص شقيق فوق الحقل (ليست سليلة
      // `TextField`) — فالحقل الأول في الشاشة هو حقل البريد.
      await tester.enterText(
        find.byType(TextField).first,
        'fresh@ex.com',
      );
      await tester.pump();

      expect(find.text('إخطار المساعد بالبريد (اختياري)'), findsOneWidget);
    });
  });
}
