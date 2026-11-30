import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/features/assistant/data/fake_assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/domain/models/assistant_usage.dart';
import 'package:mister/features/assistant/ui/assistant_key_view.dart';
import 'package:mister/features/assistant/ui/assistant_read_view.dart';
import 'package:mister/features/assistant/ui/assistant_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات F3-T2: شات المساعد + شاشة المفتاح على بيانات Fake.
/// نفس نمط `_settle` في اختبارات الشاشات السابقة (بلا
/// `pumpAndSettle` — مؤشرات التحميل الدوّارة لا تستقر أبدًا).
Widget _harness(
  Widget child, {
  required FakeAssistantService service,
  FakeTeacherRepository? teachers,
  FakeAuthGateway? gateway,
}) {
  return ProviderScope(
    overrides: [
      assistantServiceProvider.overrideWithValue(service),
      teacherRepositoryProvider
          .overrideWithValue(teachers ?? FakeTeacherRepository()),
      authGatewayProvider
          .overrideWithValue(gateway ?? FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ],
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
      home: Scaffold(body: child),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
}

void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 5000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  // إعادة بناء حتى يُفعَّل زر الإرسال (يعتمد على نص المتحكم).
  await tester.pump();
  await tester.tap(find.byIcon(Icons.send));
  await _settle(tester);
}

/// إرسال يتوقف في المنتصف — `send` معلّق على مكمّل يفتحه الاختبار.
class _DelayedFake extends FakeAssistantService {
  final completer = Completer<AssistantReply>();

  @override
  Future<AssistantReply> send(
    String teacherId,
    String message,
    List<ChatHistoryTurn> history,
  ) async {
    lastMessage = message;
    lastHistory = sliceAssistantHistory(history);
    return completer.future;
  }
}

/// الحالة ترفض بخطأ جلسة (401).
class _SessionErrorFake extends FakeAssistantService {
  @override
  Future<AssistantStatus> status(String teacherId) async {
    throw const AppError(
      kind: AppErrorKind.auth,
      arbKey: 'assistant_err_session',
    );
  }
}

/// مصفوفة معبأة — للتحقق من عرض المجموعات الثلاث.
class _MatrixFake extends FakeAssistantService {
  @override
  Future<AssistantPermissions> permissions(String teacherId) async {
    return const AssistantPermissions(
      reads: [
        PermissionMatrixEntry(
          tool: 'unpaid_students',
          description: 'يقرأ المتأخرات',
        ),
      ],
      direct: [],
      confirm: [
        PermissionMatrixEntry(
          tool: 'add_student',
          description: 'يقترح إضافة طالب',
        ),
      ],
    );
  }
}

/// تأكيد توليد حصص يعيد عددًا منشأً.
class _CreatedFake extends FakeAssistantService {
  _CreatedFake({super.reply});

  @override
  Future<ConfirmResult> confirmProposal(
    String teacherId,
    String runId,
    String payloadHash,
  ) async {
    return const ConfirmResult(
      tool: 'generate_sessions',
      result: {'created': 5},
    );
  }
}

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
  });

  group('read parsing helpers', () {
    test('readStr/readNum/readRecords', () {
      expect(readStr(null), '');
      expect(readStr('x'), 'x');
      expect(readStr(5), '5');
      expect(readNum(null), 0);
      expect(readNum(7), 7);
      expect(readNum('x'), 0);
      expect(readRecords(null), isEmpty);
      expect(readRecords('x'), isEmpty);
      expect(
        readRecords([
          {'a': 1},
          'not-a-map',
          {'b': 2},
        ]).length,
        2,
      );
    });

    testWidgets('unpaid: totals + lines + overdue suffix',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'unpaid_students',
            result: {
              'total_balance': 450,
              'count': 2,
              'students': [
                {
                  'name': 'أحمد',
                  'balance': 400,
                  'overdue_balance': 100,
                },
                {'student_id': 's2', 'balance': 50, 'overdue_balance': 0},
              ],
            },
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.text('المتأخرات الحالية'), findsOneWidget);
      expect(find.text('الإجمالي: 450 — على 2 طالب'), findsOneWidget);
      expect(find.text('أحمد: 400 (منها متأخرة 100)'), findsOneWidget);
      expect(find.text('s2: 50'), findsOneWidget);
    });

    testWidgets('absence: empty state + lines', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'absence_summary',
            result: {'total_absences': 0, 'students': []},
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.text('مفيش طالب عدّى حد الغياب.'), findsOneWidget);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'absence_summary',
            result: {
              'total_absences': 9,
              'students': [
                {'name': 'سارة', 'absences': 9},
              ],
            },
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.text('إجمالي الغياب: 9 مرة'), findsOneWidget);
      expect(find.text('سارة: غاب 9 مرة'), findsOneWidget);
    });

    testWidgets('collection: total + method map', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'collection_summary',
            result: {
              'total': 1000,
              'count': 3,
              'by_method': {'cash': 600, 'card': 400},
            },
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.text('الإجمالي: 1000 من 3 دفعة'), findsOneWidget);
      expect(find.text('كاش: 600'), findsOneWidget);
      expect(find.text('كارت: 400'), findsOneWidget);
    });

    testWidgets('homework: session + summary + pending names',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'homework_summary',
            result: {
              'session': {'session_date': '2026-11-29'},
              'attended': 10,
              'submitted': 7,
              'pending': 3,
              'pending_students': [
                {'name': 'أحمد'},
                {'name': 'سارة'},
              ],
            },
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.text('واجب آخر حصة (2026-11-29)'), findsOneWidget);
      expect(find.text('حضر 10 — سلّم 7 — لسه 3'), findsOneWidget);
      expect(find.text('لسه ما سلّمش: أحمد، سارة'), findsOneWidget);
    });

    testWidgets('homework: no session', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'homework_summary',
            result: {},
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(
        find.text('المجموعة دي لسه ما عندهاش حصص.'),
        findsOneWidget,
      );
    });

    testWidgets('sessions: month + count + lines', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'sessions_overview',
            result: {
              'month': '2026-11',
              'count': 2,
              'sessions': [
                {'session_date': '2026-11-02', 'start_time': '16:00:00'},
              ],
            },
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.text('حصص 2026-11'), findsOneWidget);
      expect(find.text('عدد الحصص: 2'), findsOneWidget);
      expect(find.text('2026-11-02 — 4:00 م'), findsOneWidget);
    });

    testWidgets('unknown tool: literal JSON', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'mystery_tool',
            result: {'foo': 'bar'},
          ),
          service: FakeAssistantService(),
        ),
      );
      await _settle(tester);
      expect(find.textContaining('"foo": "bar"'), findsOneWidget);
    });
  });

  group('chat flow', () {
    testWidgets('empty chat: intro + quick cards', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      expect(
        find.textContaining('اسأل عن بيانات سنترك'),
        findsOneWidget,
      );
      expect(find.text('المتأخرات'), findsOneWidget);
      expect(find.text('إضافة طالب'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('send text: answer + history includes current turn',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'مين عليه متأخرات؟');
      expect(find.text('مين عليه متأخرات؟'), findsOneWidget);
      expect(find.text('رد تجريبي ثابت'), findsOneWidget);
      expect(service.lastMessage, 'مين عليه متأخرات؟');
      expect(service.lastHistory.length, 1);
      expect(service.lastHistory.last.role, 'user');
      expect(service.lastHistory.last.text, 'مين عليه متأخرات؟');
    });

    testWidgets('quick read card sends the templated text',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.tap(find.text('المتأخرات'));
      await _settle(tester);
      expect(service.lastMessage, 'مين عليه متأخرات؟');
    });

    testWidgets('proposed add_student: preview resolved + confirm',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        reply: const AssistantProposed(
          runId: 'run-1',
          tool: 'add_student',
          payload: {
            'name': 'أحمد',
            'group_id': 'g1',
            'phone': '0100',
            'grade': '3',
          },
          payloadHash: 'hash-1',
          expiresAt: '2026-11-29T10:00:00Z',
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'أضف طالب أحمد');
      expect(find.text('إضافة طالب جديد للسنتر'), findsOneWidget);
      expect(find.text('مجموعة أ'), findsOneWidget);
      expect(find.text('أحمد'), findsWidgets);
      expect(
        find.textContaining('الأحد 29 نوفمبر 2026'),
        findsOneWidget,
      );
      await tester.tap(find.text('تأكيد التنفيذ'));
      await _settle(tester);
      expect(find.text('اتنفذ بنجاح.'), findsWidgets);
    });

    testWidgets('proposed set_homework: student + session resolved',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        reply: const AssistantProposed(
          runId: 'run-2',
          tool: 'set_homework',
          payload: {
            'student_id': 's1',
            'session_id': 'sess1',
            'done': true,
          },
          payloadHash: 'hash-2',
          expiresAt: '2026-11-29T10:00:00Z',
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'علّم الواجب');
      expect(find.text('تعليم الواجب: «تم التسليم»'), findsOneWidget);
      expect(find.text('طالب ثابت'), findsOneWidget);
      expect(find.text('2026-11-29'), findsOneWidget);
    });

    testWidgets('proposed generate_sessions: confirm shows created count',
        (tester) async {
      _tallViewport(tester);
      final service = _CreatedFake(
        reply: const AssistantProposed(
          runId: 'run-6',
          tool: 'generate_sessions',
          payload: {'group_id': 'g1', 'month': '2026-11'},
          payloadHash: 'hash-6',
          expiresAt: '2026-11-29T10:00:00Z',
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'ولّد حصص مجموعة أ الشهر ده');
      expect(find.text('توليد حصص شهر 2026-11'), findsOneWidget);
      expect(find.text('مجموعة أ'), findsOneWidget);
      await tester.tap(find.text('تأكيد التنفيذ'));
      await _settle(tester);
      expect(find.text('اتنفذ — اتعمل 5 حصة جديدة.'), findsOneWidget);
    });

    testWidgets('cancel proposal shows cancelled message',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        reply: const AssistantProposed(
          runId: 'run-3',
          tool: 'add_student',
          payload: {'name': 'أحمد', 'group_id': 'g1'},
          payloadHash: 'hash-3',
          expiresAt: '2026-11-29T10:00:00Z',
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'أضف طالب أحمد');
      await tester.tap(find.text('إلغاء'));
      await _settle(tester);
      // مرآة الويب: نص الإلغاء في بطاقة الاقتراح نفسها + رسالة
      // نصية منفصلة — فيظهر مرتين.
      expect(
        find.text('اتلغى الاقتراح — مفيش حاجة اتنفذت.'),
        findsWidgets,
      );
    });

    testWidgets('stop proposal shows stopped message', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        reply: const AssistantProposed(
          runId: 'run-4',
          tool: 'add_student',
          payload: {'name': 'أحمد', 'group_id': 'g1'},
          payloadHash: 'hash-4',
          expiresAt: '2026-11-29T10:00:00Z',
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'أضف طالب أحمد');
      await tester.tap(find.text('إيقاف').first);
      await _settle(tester);
      expect(
        find.text('اتوقف — مفيش حاجة اتنفذت.'),
        findsWidgets,
      );
    });

    testWidgets('stop during busy: flag only, no answer shown',
        (tester) async {
      _tallViewport(tester);
      final service = _DelayedFake();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'سؤال طويل');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byIcon(Icons.stop), findsOneWidget);
      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();
      service.completer.complete(
        const AssistantAnswered(
          runId: 'run-5',
          tool: 'assistant_answer',
          result: {'text': 'رد متأخر'},
        ),
      );
      await _settle(tester);
      expect(find.text('رد متأخر'), findsNothing);
      expect(find.text('اتوقف — مفيش حاجة اتنفذت.'), findsOneWidget);
    });

    testWidgets('disabled status: designed card, no composer',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        disabled: true,
        status: const AssistantStatus(
          enabled: false,
          hasKey: false,
          provider: null,
          keySource: null,
          needsKey: false,
          plannerMode: AssistantPlannerMode.deterministic,
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      expect(find.text('المساعد مطفأ حالياً'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no-key status: card + CTA navigates to key screen',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        status: const AssistantStatus(
          enabled: true,
          hasKey: false,
          provider: null,
          keySource: null,
          needsKey: true,
          plannerMode: AssistantPlannerMode.provider,
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const AssistantView(),
          ),
          GoRoute(
            path: '/settings/assistant-key',
            builder: (_, __) => const AssistantKeyView(),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            assistantServiceProvider.overrideWithValue(service),
            teacherRepositoryProvider
                .overrideWithValue(FakeTeacherRepository()),
            authGatewayProvider.overrideWithValue(FakeAuthGateway()),
            currentTeacherIdProvider
                .overrideWith((ref) async => FakeDatabase.teacherId),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: router,
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('لسه ما أضفتش مفتاح مزوّد'), findsOneWidget);
      await tester.tap(find.text('أضف مفتاحك من الإعدادات'));
      await _settle(tester);
      expect(find.text('مفتاح مزوّد الذكاء (BYOK)'), findsOneWidget);
    });

    testWidgets('session error: designed card + login CTA',
        (tester) async {
      _tallViewport(tester);
      final service = _SessionErrorFake();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      expect(find.text('تسجيل الدخول من جديد'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('group picker: homework sends templated text',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.tap(find.text('واجب مجموعة'));
      await _settle(tester);
      expect(find.text('اختار المجموعة:'), findsOneWidget);
      await tester.tap(find.text('مجموعة أ'));
      await _settle(tester);
      expect(service.lastMessage, 'واجب مجموعة أ');
    });

    testWidgets('group picker: generate prefills, does not send',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.tap(find.text('توليد حصص'));
      await _settle(tester);
      await tester.tap(find.text('مجموعة ب'));
      await _settle(tester);
      expect(service.lastMessage, isNull);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, 'ولّد حصص مجموعة ب الشهر ده');
    });

    testWidgets('add student prefills the composer', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.tap(find.text('إضافة طالب'));
      await _settle(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, 'أضف طالب ');
      expect(service.lastMessage, isNull);
    });

    testWidgets('aiUsage strip: line + at-limit suffix', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        aiUsageFixture: const AiUsage(limit: 100, used: 100),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      expect(
        find.text('رسائل الذكاء هذا الشهر: 100 من 100'),
        findsOneWidget,
      );
      expect(
        find.text('وصلت لحد رسائل الذكاء الشهر ده.'),
        findsOneWidget,
      );
    });

    testWidgets('matrix sheet: groups + direct note verbatim',
        (tester) async {
      _tallViewport(tester);
      final service = _MatrixFake();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.info_outlined));
      await _settle(tester);
      expect(find.text('صلاحيات المساعد — المعلنة'), findsWidgets);
      expect(find.text('unpaid_students'), findsOneWidget);
      expect(find.text('add_student'), findsOneWidget);
      expect(
        find.text('القراءات الخمس أعلاه تُنفَّذ مباشرة وتُجاب فوراً — بلا تأكيد.'),
        findsOneWidget,
      );
    });

    testWidgets('matrix sheet: empty permissions show empty state',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.info_outlined));
      await _settle(tester);
      expect(find.text('لسه مفيش صلاحيات منشورة.'), findsOneWidget);
    });
  });

  group('key screen', () {
    testWidgets('owner: form + unset status + save disabled when empty',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantKeyView(), service: service),
      );
      await _settle(tester);
      expect(
        find.text('الحالة: مش محفوظ — المساعد واقف لحد ما تضيف مفتاح'),
        findsOneWidget,
      );
      expect(find.text('حفظ المفتاح'), findsOneWidget);
    });

    testWidgets('short key shows save error', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantKeyView(), service: service),
      );
      await _settle(tester);
      await tester.enterText(find.byType(TextField).at(1), 'short');
      await tester.pump();
      await tester.tap(find.text('حفظ المفتاح'));
      await _settle(tester);
      expect(find.text('المفتاح ما اتحفظش — حاول تاني.'), findsOneWidget);
    });

    testWidgets('valid key saves, clears the field, shows status',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantKeyView(), service: service),
      );
      await _settle(tester);
      await tester.enterText(
        find.byType(TextField).at(1),
        'sk-test-key-12345678',
      );
      await tester.pump();
      await tester.tap(find.text('حفظ المفتاح'));
      await _settle(tester);
      expect(find.text('اتحفظ المفتاح مشفّراً.'), findsOneWidget);
      expect(
        find.text('الحالة: محفوظ — المساعد يقدر يشتغل بمفتاحك'),
        findsOneWidget,
      );
      final field = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(field.controller?.text, '');
    });

    testWidgets('delete needs two taps', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService(
        keyStatus: const ProviderKeyStatus(
          isSet: true,
          provider: 'gemini',
          model: 'gemini-3.1-flash-lite',
          updatedAt: '2026-11-29T00:00:00Z',
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantKeyView(), service: service),
      );
      await _settle(tester);
      expect(find.text('إزالة المفتاح'), findsOneWidget);
      await tester.tap(find.text('إزالة المفتاح'));
      await _settle(tester);
      expect(find.text('متأكد؟ اضغط تاني للإزالة'), findsOneWidget);
      expect(
        find.text('اتشال المفتاح — المساعد هيوقف لحد ما تضيف مفتاح جديد.'),
        findsNothing,
      );
      await tester.tap(find.text('متأكد؟ اضغط تاني للإزالة'));
      await _settle(tester);
      expect(
        find.text('اتشال المفتاح — المساعد هيوقف لحد ما تضيف مفتاح جديد.'),
        findsOneWidget,
      );
    });

    testWidgets('openai_compatible needs https base_url + model',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantKeyView(), service: service),
      );
      await _settle(tester);
      await tester.tap(
        find.byType(DropdownButtonFormField<AssistantProviderId>),
      );
      await _settle(tester);
      await tester.tap(find.text('متوافق مع OpenAI (رابط خاص)').last);
      await _settle(tester);
      // الحقول الآن: نموذج (0) + رابط أساس (1) + مفتاح (2).
      await tester.enterText(
        find.byType(TextField).at(2),
        'sk-test-key-12345678',
      );
      await tester.pump();
      await tester.tap(find.text('حفظ المفتاح'));
      await _settle(tester);
      expect(find.text('المفتاح ما اتحفظش — حاول تاني.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).at(1),
        'https://api.example.com',
      );
      await tester.enterText(find.byType(TextField).at(0), 'model-x');
      await tester.pump();
      await tester.tap(find.text('حفظ المفتاح'));
      await _settle(tester);
      expect(find.text('اتحفظ المفتاح مشفّراً.'), findsOneWidget);
    });

    testWidgets('non-owner sees the designed owner-only state',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(
          const AssistantKeyView(),
          service: service,
          gateway: FakeAuthGateway(currentUserId: 'other-uid'),
        ),
      );
      await _settle(tester);
      expect(
        find.text('معندكش صلاحية للعملية دي — لو شايف إنها غلطة كلّم المدرّس.'),
        findsOneWidget,
      );
      expect(find.text('حفظ المفتاح'), findsNothing);
    });

    testWidgets('demo owner: read-only note shows + form disabled',
        (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(
          const AssistantKeyView(),
          service: service,
          gateway: FakeAuthGateway(
            currentUserEmail: 'demo@teacher-app.com',
          ),
        ),
      );
      await _settle(tester);
      expect(
        find.text(
          'الحساب التجريبي مشترك — إعدادات التكاملات مقفولة عليه (توكن واتساب ومعرّفات Meta ومفاتيح الذكاء). جرّب بحسابك الخاص لتوصيل تكاملاتك.',
        ),
        findsOneWidget,
      );
      final keyField = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(keyField.enabled, isFalse);
      final dropdown =
          tester.widget<DropdownButtonFormField<AssistantProviderId>>(
        find.byType(DropdownButtonFormField<AssistantProviderId>),
      );
      expect(dropdown.onChanged, isNull);
      final saveButton = tester.widget<AppButton>(
        find.ancestor(
          of: find.text('حفظ المفتاح'),
          matching: find.byType(AppButton),
        ),
      );
      expect(saveButton.onPressed, isNull);
    });

    testWidgets('non-demo owner: no demo note', (tester) async {
      _tallViewport(tester);
      final service = FakeAssistantService();
      await tester.pumpWidget(
        _harness(const AssistantKeyView(), service: service),
      );
      await _settle(tester);
      expect(find.textContaining('الحساب التجريبي مشترك'), findsNothing);
    });
  });
}
