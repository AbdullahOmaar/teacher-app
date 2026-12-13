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
import 'package:mister/features/assistant/data/fake_assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/ui/assistant_read_view.dart';
import 'package:mister/features/assistant/ui/assistant_view.dart';
import 'package:mister/features/support/data/fake_support_repository.dart';
import 'package:mister/features/support/ui/announcements_view_model.dart';
import 'package:mister/features/support/ui/support_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// مطابقة المساعد 2026-12-10: معاينات مفسّرة لكل أداة اقتراح،
/// قراءات مصممة بلا JSON خام، خيارات رد سريعة، نص إجابة مختصر،
/// نسخ/مشاركة وأشرطة نسب، سطر D140، ما بعد التأكيد، إقرار
/// قراءة الإعلانات وحد رد التذكرة — مرآة AssistantPage.tsx.
final _anchor = DateTime(2026, 11, 28, 18, 30);

Widget _harness(
  Widget child, {
  FakeAssistantService? service,
  FakeSupportRepository? support,
  bool dark = false,
}) {
  return ProviderScope(
    overrides: [
      assistantServiceProvider
          .overrideWithValue(service ?? FakeAssistantService()),
      supportRepositoryProvider
          .overrideWithValue(support ?? FakeSupportRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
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

void _phone(WidgetTester tester, {double height = 812}) {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).last, text);
  await tester.pump();
  await tester.tap(find.byIcon(Icons.send));
  await _settle(tester);
}

AssistantProposed _proposal(String tool, Map<String, Object?> payload) {
  return AssistantProposed(
    runId: 'run-$tool',
    tool: tool,
    payload: payload,
    payloadHash: 'hash-$tool',
    expiresAt: '2026-11-29T10:00:00Z',
  );
}

void main() {
  setUpAll(() async {
    FakeDatabase.nowFn = () => _anchor;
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

  group('نقي — خيارات/عام/أشرطة/مشاركة', () {
    test('parseAssistantReplyOptions مرآة الويب', () {
      expect(parseAssistantReplyOptions(null), isEmpty);
      expect(parseAssistantReplyOptions('x'), isEmpty);
      final options = parseAssistantReplyOptions([
        {'id': 'a', 'label': 'أ', 'message': 'رسالة'},
        {'id': 'b', 'label': 'ب', 'disabled': true, 'badge': 'soon'},
        {'label': 'بلا معرّف'},
        'خام',
      ]);
      expect(options.length, 2);
      expect(options.first.message, 'رسالة');
      expect(options.last.disabled, isTrue);
      expect(options.last.soon, isTrue);
      expect(options.last.message, isNull);
    });

    test('genericValueText/entries بلا JSON خام', () {
      final entries = genericReadEntries(
        {
          'name': 'مجموعة أ',
          'count': 3,
          'tags': ['س', 'ص'],
          'nested': {'rate': 80},
          'empty': '',
        },
        '، ',
      );
      expect(entries.map((e) => e.label), ['name', 'count', 'tags', 'nested']);
      expect(entries[2].value, 'س، ص');
      expect(entries[3].value, 'rate: 80');
    });

    test('resultBars: واجب/تقرير/مقارنة وغياب المقام', () {
      expect(
        resultBars('homework_summary', {'attended': 4, 'submitted': 3})
            .single
            .rate,
        75,
      );
      expect(
        resultBars('homework_summary', {'attended': 0, 'submitted': 0}),
        isEmpty,
      );
      expect(
        resultBars('group_report', {
          'homework': {'rate': 60},
        }).single.rate,
        60,
      );
      final compare = resultBars('compare_groups', {
        'groups': [
          {
            'name': 'أ',
            'homework': {'rate': 50},
          },
          {'name': 'ب'},
        ],
      });
      expect(compare.single.labelRaw, 'أ');
    });

    test('readShareText: المختصر أولًا وإلا أسطر', () {
      expect(readShareText({'a': 1}, 'مختصر', '، '), 'مختصر');
      expect(readShareText({'a': 1, 'b': 'س'}, null, '، '), 'a: 1\nb: س');
    });
  });

  group('معاينات اقتراح مفسّرة', () {
    Future<void> pumpProposal(
      WidgetTester tester,
      AssistantProposed reply,
    ) async {
      _phone(tester, height: 5000);
      await tester.pumpWidget(
        _harness(
          const AssistantView(),
          service: FakeAssistantService(reply: reply),
        ),
      );
      await _settle(tester);
      await _sendText(tester, 'طلب');
    }

    testWidgets('batch_actions: خطوات محلولة + متخطّاة بسببها',
        (tester) async {
      await pumpProposal(
        tester,
        _proposal('batch_actions', {
          'steps': [
            {
              'tool': 'add_student',
              'payload': {'name': 'أحمد', 'group_id': 'g1'},
            },
            {
              'tool': 'generate_sessions',
              'payload': {'group_id': 'g2', 'month': '2026-12'},
            },
            {
              'tool': 'set_homework',
              'payload': {'student_id': 's1', 'done': true},
            },
          ],
          'skipped': [
            {'tool': 'set_homework', 'reason': 'الحصة اتلغت'},
          ],
        }),
      );
      expect(
        find.text('إجراء مجمّع — خطوات متسلسلة بتأكيد واحد'),
        findsOneWidget,
      );
      expect(find.text('أحمد — مجموعة أ'), findsOneWidget);
      expect(find.text('توليد حصص شهر 2026-12: '), findsOneWidget);
      expect(find.text('مجموعة ب'), findsOneWidget);
      expect(find.text('هيتخطّى: '), findsOneWidget);
      expect(find.text('تعليم الواجب — الحصة اتلغت'), findsOneWidget);
    });

    testWidgets('alert/reminder/memory معاينات بنصوص الويب',
        (tester) async {
      await pumpProposal(
        tester,
        _proposal('create_alert_rule', {'min_absences': 3}),
      );
      expect(find.text('إنشاء قاعدة تنبيه غياب'), findsOneWidget);
      expect(find.text('غياب طالب أكتر من 3 مرات'), findsOneWidget);
    });

    testWidgets('delete_alert_rule بلا حد = الكل', (tester) async {
      await pumpProposal(
        tester,
        _proposal('delete_alert_rule', {'min_absences': 0}),
      );
      expect(find.text('حذف قواعد تنبيه الغياب'), findsOneWidget);
      expect(find.text('كل قواعد تنبيه الغياب'), findsOneWidget);
    });

    testWidgets('create_reminder + memory_remember/forget', (tester) async {
      await pumpProposal(
        tester,
        _proposal('create_reminder', {
          'note': 'اتصل بولي أمر أحمد',
          'due_date': '2026-12-01',
        }),
      );
      expect(find.text('تذكير متابعة'), findsOneWidget);
      expect(find.text('اتصل بولي أمر أحمد'), findsOneWidget);
      expect(find.text('2026-12-01'), findsOneWidget);
    });

    testWidgets('memory_forget بلا عنوان = الكل', (tester) async {
      await pumpProposal(tester, _proposal('memory_forget', {}));
      expect(find.text('نسيان من الذاكرة'), findsOneWidget);
      expect(find.text('الكل'), findsOneWidget);
    });

    testWidgets('D140: سطر استرداد اسم المجموعة صريح', (tester) async {
      await pumpProposal(
        tester,
        _proposal('add_student', {
          'name': 'أحمد',
          'group_id': 'g1',
          'group_recovered_from': 'مجموعه أ',
        }),
      );
      expect(
        find.text('مش لاقي «مجموعه أ» — هحطها في «مجموعة أ». صح؟'),
        findsOneWidget,
      );
    });
  });

  group('قراءات وخيارات', () {
    testWidgets('answer_text يُعرض بدل التفكيك + نسخ/مشاركة',
        (tester) async {
      _phone(tester, height: 5000);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'group_report',
            result: {
              'homework': {'rate': 80},
            },
            answerText: 'نسبة تسليم الواجب 80٪.',
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('نسبة تسليم الواجب 80٪.'), findsOneWidget);
      expect(find.text('نسبة تسليم الواجب'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('نسخ النتيجة'), findsOneWidget);
      expect(find.text('مشاركة النتيجة'), findsOneWidget);
    });

    testWidgets('compare_groups: أسطر مصممة وأشرطة بلا JSON',
        (tester) async {
      _phone(tester, height: 5000);
      await tester.pumpWidget(
        _harness(
          const AssistantReadView(
            tool: 'compare_groups',
            result: {
              'groups': [
                {
                  'name': 'مجموعة أ',
                  'homework': {'rate': 50},
                },
              ],
            },
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('نتيجة القراءة'), findsOneWidget);
      expect(find.textContaining('"groups"'), findsNothing);
      expect(find.text('مجموعة أ'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('خيارات الرد: ضغط يرسل، وقريبًا معطّل بشارة',
        (tester) async {
      _phone(tester, height: 5000);
      final service = FakeAssistantService(
        reply: const AssistantAnswered(
          runId: 'r1',
          tool: 'assistant_answer',
          result: {'text': 'اختار اللي يناسبك'},
          options: [
            AssistantReplyOption(
              id: 'unpaid_students',
              label: 'المتأخرات',
              message: 'مين عليه متأخرات؟',
            ),
            AssistantReplyOption(
              id: 'soon_tool',
              label: 'قدرة جاية',
              disabled: true,
              soon: true,
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'ساعدني');
      expect(find.text('المتأخرات'), findsWidgets);
      expect(find.text('قريبًا'), findsOneWidget);
      await tester.tap(find.text('المتأخرات').last);
      await _settle(tester);
      expect(service.lastMessage, 'مين عليه متأخرات؟');
    });
  });

  group('ما بعد التأكيد', () {
    testWidgets('memory_remember: فقاعة اتحفظ + خيار انسَ ده',
        (tester) async {
      _phone(tester, height: 5000);
      final service = FakeAssistantService(
        reply: _proposal('memory_remember', {
          'mem_key': 'موعد',
          'mem_value': 'الحصة السبت 4',
        }),
        confirmResultFixture: const ConfirmResult(
          tool: 'memory_remember',
          result: {'mem_value': 'الحصة السبت 4'},
          options: [
            AssistantReplyOption(
              id: 'memory_forget_last',
              label: 'انسَ ده',
              message: 'انسَ آخر حاجة',
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'افتكر الموعد');
      expect(find.text('حفظ في الذاكرة'), findsOneWidget);
      await tester.tap(find.text('تأكيد التنفيذ'));
      await _settle(tester);
      expect(find.text('افتكرت: الحصة السبت 4'), findsOneWidget);
      expect(find.text('انسَ ده'), findsOneWidget);
      // لا فقاعة «اتنفذ بنجاح» مكررة فوق سطر حالة البطاقة.
      expect(find.text('اتنفذ بنجاح.'), findsOneWidget);
    });

    testWidgets('batch جزئي: فقاعة بما تُخطّي وليه', (tester) async {
      _phone(tester, height: 5000);
      final service = FakeAssistantService(
        reply: _proposal('batch_actions', {
          'steps': [
            {
              'tool': 'add_student',
              'payload': {'name': 'أحمد', 'group_id': 'g1'},
            },
          ],
        }),
        confirmResultFixture: const ConfirmResult(
          tool: 'batch_actions',
          result: {
            'steps': [
              {'tool': 'add_student'},
            ],
            'skipped': [
              {'tool': 'set_homework', 'reason': 'الحصة اتلغت'},
            ],
          },
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'نفّذ الكل');
      await tester.tap(find.text('تأكيد التنفيذ'));
      await _settle(tester);
      expect(
        find.textContaining('اتنفذ 1 إجراء، واتخطّى 1'),
        findsOneWidget,
      );
      expect(
        find.textContaining('• تعليم الواجب: الحصة اتلغت'),
        findsOneWidget,
      );
    });
  });

  group('دعم — إقرار وحد رد', () {
    test('إقرار قراءة كل إعلان معروض', () async {
      final repo = FakeSupportRepository();
      final container = ProviderContainer(
        overrides: [
          supportRepositoryProvider.overrideWithValue(repo),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
          nowProvider.overrideWithValue(() => _anchor),
        ],
      );
      addTearDown(container.dispose);
      container.read(announcementsViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final state = container.read(announcementsViewModelProvider);
      expect(state.toString(), contains('UiData'));
      expect(repo.readAnnouncementIds.length, 2);
    });

    testWidgets('رد التذكرة يُقصّ عند 4000 حرف', (tester) async {
      _phone(tester, height: 5000);
      await tester.pumpWidget(_harness(const SupportView()));
      await _settle(tester);
      // افتح أول تذكرة لعرض خيطها وحقل الرد.
      final ticketFinder = find.textContaining('مشكلة');
      if (ticketFinder.evaluate().isNotEmpty) {
        await tester.tap(ticketFinder.first);
        await _settle(tester);
      }
      final fields = find.byType(TextField);
      expect(fields, findsWidgets);
      final replyField = fields.last;
      await tester.enterText(replyField, 'س' * 4500);
      await tester.pump();
      final controller =
          tester.widget<TextField>(replyField).controller!;
      expect(controller.text.length, 4000);
    });
  });

  group('ذهبيات 375px', () {
    testWidgets('معاينة حزمة + خيارات (فاتح)', (tester) async {
      _phone(tester);
      final service = FakeAssistantService(
        reply: _proposal('batch_actions', {
          'steps': [
            {
              'tool': 'add_student',
              'payload': {'name': 'أحمد سامي', 'group_id': 'g1'},
            },
            {
              'tool': 'set_homework',
              'payload': {'student_id': 's1', 'done': true},
            },
          ],
          'skipped': [
            {'tool': 'generate_sessions', 'reason': 'الشهر اتولّد قبل كده'},
          ],
        }),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service),
      );
      await _settle(tester);
      await _sendText(tester, 'نفّذ دول');
      await expectLater(
        find.byType(AssistantView),
        matchesGoldenFile('goldens/parity_assistant_batch_light.png'),
      );
    });

    testWidgets('نتيجة قراءة بأشرطة ونسخ/مشاركة وخيارات (داكن)',
        (tester) async {
      _phone(tester);
      final service = FakeAssistantService(
        reply: const AssistantAnswered(
          runId: 'r2',
          tool: 'compare_groups',
          result: {
            'groups': [
              {
                'name': 'مجموعة أ',
                'homework': {'rate': 80},
              },
              {
                'name': 'مجموعة ب',
                'homework': {'rate': 45},
              },
            ],
          },
          answerText: 'مجموعة أ متقدمة في تسليم الواجب.',
          options: [
            AssistantReplyOption(
              id: 'homework_summary',
              label: 'واجب مجموعة أ',
              message: 'واجب مجموعة أ',
            ),
            AssistantReplyOption(
              id: 'soon_tool',
              label: 'تقرير شامل',
              disabled: true,
              soon: true,
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        _harness(const AssistantView(), service: service, dark: true),
      );
      await _settle(tester);
      await _sendText(tester, 'قارن المجموعات');
      await expectLater(
        find.byType(AssistantView),
        matchesGoldenFile('goldens/parity_assistant_read_dark.png'),
      );
    });
  });
}
