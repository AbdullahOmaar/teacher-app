import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/attendance/ui/attendance_session_view.dart';
import 'package:mister/features/auth/ui/login_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/schedule/data/fake_schedule_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:mister/main.dart';

import 'f1t5_login_attendance_fakes.dart';

/// اختبارات F1-T5 (الدخول + حارس الجلسة) وF1-T7 (حضور حصة) —
/// كلها على الوهميات بنفس واجهات العقد، وبلا أي خادم.

Widget _harness(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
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

void main() {
  group('حارس الجلسة — قرارات التوجيه النقية', () {
    test('غير معروف: لا توجيه أبدًا', () {
      final guard = SessionGuard();
      expect(guard.redirect('/home'), isNull);
      expect(guard.redirect('/login'), isNull);
    });

    test('غير مسجّل: المحمي ← الدخول مع from، والعام يبقى', () {
      final guard = SessionGuard()..update(false);
      expect(guard.redirect('/home'), '/login?from=%2Fhome');
      expect(
        guard.redirect('/attendance/sess-1'),
        '/login?from=%2Fattendance%2Fsess-1',
      );
      expect(guard.redirect('/login'), isNull);
      expect(guard.redirect('/splash'), isNull);
      expect(guard.redirect('/portal-mode'), isNull);
      expect(guard.redirect('/exam/token123'), isNull);
    });

    test('مسجّل: الدخول ← الوجهة أو الرئيسية، وغيره يبقى', () {
      final guard = SessionGuard()..update(true);
      expect(guard.redirect('/login'), '/home');
      expect(
        guard.redirect('/login?from=%2Fattendance%2Fsess-1'),
        '/attendance/sess-1',
      );
      // from عام (بوابة) لا يُتّبع — يرجع للرئيسية بدل الدورة.
      expect(guard.redirect('/login?from=%2Fportal-mode'), '/home');
      expect(guard.redirect('/home'), isNull);
      expect(guard.redirect('/portal-mode'), isNull);
    });
  });

  group('شاشة الدخول', () {
    late FakeAuthRepository auth;

    setUp(() => auth = FakeAuthRepository());

    Widget loginApp({String initial = '/login'}) {
      final router = GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(path: '/login', builder: (_, __) => const LoginView()),
          GoRoute(
            path: '/home',
            builder: (_, __) => const Scaffold(body: Text('HOME-MARKER')),
          ),
          GoRoute(
            path: '/attendance/:id',
            builder: (_, __) =>
                const Scaffold(body: Text('ATTENDANCE-MARKER')),
          ),
        ],
      );
      return ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          supabaseConfiguredProvider.overrideWithValue(true),
        ],
        child: MaterialApp.router(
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
          routerConfig: router,
        ),
      );
    }

    testWidgets('نجاح الدخول ينقل للرئيسية ويرسل البريد مقصوصًا',
        (tester) async {
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.enterText(
        find.byType(TextField).at(0),
        '  teacher@mister.app ',
      );
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.tap(find.widgetWithText(AppButton, 'دخول'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(auth.lastEmail, 'teacher@mister.app');
      expect(find.text('HOME-MARKER'), findsOneWidget);
    });

    testWidgets('نجاح الدخول مع from يرجع للوجهة المطلوبة', (tester) async {
      await tester.pumpWidget(
        loginApp(initial: '/login?from=%2Fattendance%2Fsess-9'),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), 't@mister.app');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.tap(find.widgetWithText(AppButton, 'دخول'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ATTENDANCE-MARKER'), findsOneWidget);
    });

    testWidgets('فشل الدخول يعرض رسالة بيانات خاطئة المصممة ويبقى',
        (tester) async {
      auth.signInError = const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'auth_invalid_credentials',
      );
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), 't@mister.app');
      await tester.enterText(find.byType(TextField).at(1), 'wrong-pass');
      await tester.tap(find.widgetWithText(AppButton, 'دخول'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining('البريد أو كلمة السر مش صح'),
        findsOneWidget,
      );
      expect(find.text('HOME-MARKER'), findsNothing);
    });

    testWidgets('حقول فارغة: أخطاء حقول عربية بلا أي نداء للريبو',
        (tester) async {
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'دخول'));
      await tester.pump();
      expect(find.text('اكتب بريدك الإلكتروني الأول.'), findsOneWidget);
      expect(find.text('اكتب كلمة المرور.'), findsOneWidget);
      expect(auth.lastEmail, isNull);
    });

    testWidgets('نسيت كلمة المرور يرسل الاستعادة للبريد المكتوب',
        (tester) async {
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), 't@mister.app');
      await tester.tap(find.text('نسيت كلمة المرور؟'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(auth.lastResetEmail, 't@mister.app');
    });
  });

  group('حضور حصة', () {
    late FakeAttendanceRepository attendance;
    late FakeDatabase db;

    setUp(() {
      attendance = FakeAttendanceRepository();
      db = FakeDatabase.instance;
    });

    List<Override> overrides() => [
          attendanceRepositoryProvider.overrideWithValue(attendance),
          scheduleRepositoryProvider
              .overrideWithValue(FakeScheduleRepository()),
          studentsRepositoryProvider
              .overrideWithValue(FakeStudentsRepository()),
          groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
          currentMembershipProvider.overrideWith((ref) async => null),
        ];

    testWidgets('القائمة تعرض طلاب مجموعة الحصة والتعليم يحفظ فورًا',
        (tester) async {
      final now = DateTime.now();
      final session =
          db.sessionsInRange(now, now.add(const Duration(days: 7))).first;
      final enrolledIds = db.enrollments
          .where((e) => e.groupId == session.groupId)
          .map((e) => e.studentId)
          .toSet();
      // أول صف في العرض = أول طالب بترتيب الاسم (ترتيب الـVM نفسه).
      final firstStudent = (db.students
              .where((s) => enrolledIds.contains(s.id) && !s.paused)
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name)))
          .first;

      await tester.pumpWidget(
        _harness(AttendanceSessionView(sessionId: session.id), overrides()),
      );
      // سلاسل الوهميات (250ms لكل نداء ريبو).
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();

      // الاسم في صف القائمة ورقاقة بطاقة الواجب معًا (أدوات الحصة).
      expect(find.text(firstStudent.name), findsWidgets);
      await tester.tap(find.text('حاضر').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(
        attendance.saved[firstStudent.id]?.status,
        AttendanceStatus.present,
      );
    });

    testWidgets('حصة غير موجودة تعرض الحالة المصممة لا خطأ خامًا',
        (tester) async {
      await tester.pumpWidget(
        _harness(
          const AttendanceSessionView(sessionId: 'sess-missing-404'),
          overrides(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      expect(find.text('الحصة دي مش موجودة'), findsOneWidget);
    });

    testWidgets('انقطاع الشبكة عند الحفظ يعلّق القيمة في الطابور بشارة',
        (tester) async {
      attendance.saveError = AppError.network();
      final now = DateTime.now();
      final session =
          db.sessionsInRange(now, now.add(const Duration(days: 7))).first;
      final enrolledIds = db.enrollments
          .where((e) => e.groupId == session.groupId)
          .map((e) => e.studentId)
          .toSet();
      // أول صف في العرض = أول طالب بترتيب الاسم (ترتيب الـVM نفسه).
      final firstStudent = (db.students
              .where((s) => enrolledIds.contains(s.id) && !s.paused)
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name)))
          .first;

      await tester.pumpWidget(
        _harness(AttendanceSessionView(sessionId: session.id), overrides()),
      );
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();

      await tester.tap(find.text('حاضر').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(attendance.saved.containsKey(firstStudent.id), isFalse);
      expect(attendance.queue, hasLength(1));
      expect(attendance.queue.single.studentId, firstStudent.id);
      expect(find.text('قيد الانتظار'), findsWidgets);
    });
  });

  group('التطبيق كاملًا مع حارس الجلسة', () {
    testWidgets('غير مسجّل: السبلاش يحوّل لشاشة الدخول', (tester) async {
      final guard = SessionGuard()..update(false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionGuardProvider.overrideWithValue(guard),
            studentsRepositoryProvider
                .overrideWithValue(FakeStudentsRepository()),
            groupsRepositoryProvider
                .overrideWithValue(FakeGroupsRepository()),
            scheduleRepositoryProvider
                .overrideWithValue(FakeScheduleRepository()),
            currentTeacherIdProvider
                .overrideWith((ref) async => FakeDatabase.teacherId),
          ],
          child: const MisterApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      // السبلاش 900ms ثم توجيه الحارس للدخول.
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('سجّل دخولك علشان تكمل'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'دخول'), findsOneWidget);
    });
  });
}
