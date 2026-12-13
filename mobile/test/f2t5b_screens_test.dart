// اختبارات دخان شاشات F2-T5b (الخط ب) — وضع البوابات + أداء الامتحان.
// كلها على الـFake Repos بنفس واجهات العقود، وبلا أي خادم.
// ملاحظة: المؤقّت الدوري في شاشة الأداء يمنع pumpAndSettle —
// الضخ هنا بمُدد صريحة فقط.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/portal/data/exams_repository.dart';
import 'package:mister/features/portal/data/fake_exams_repository.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/data/exam_answers_store.dart';
import 'package:mister/features/portal/ui/exam_view.dart';
import 'package:mister/features/portal/ui/portal_mode_view.dart';
import 'package:mister/l10n/app_localizations.dart';

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> delete(String key) async => values.remove(key);
}

List<Override> _portalOverrides({
  _MemoryStore? store,
  ExamsRepository? exams,
  FakePortalAuthService? auth,
}) =>
    [
      portalAuthServiceProvider
          .overrideWithValue(auth ?? FakePortalAuthService()),
      examAnswersStoreProvider.overrideWithValue(
        ExamAnswersStore(store ?? _MemoryStore()),
      ),
      portalRepositoryProvider.overrideWithValue(FakePortalRepository()),
      examsRepositoryProvider.overrideWithValue(exams ?? FakeExamsRepository()),
      portalSessionStoreProvider.overrideWithValue(
        PortalSessionStore(store ?? _MemoryStore()),
      ),
    ];

Widget _harness(Widget child, {List<Override>? overrides}) {
  return ProviderScope(
    overrides: overrides ?? _portalOverrides(),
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

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// ضخ حتى تستقر نداءات الـFake (250ms لكل نداء).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump();
}

/// ريبو امتحانات بموعد نهائي منقضٍ — للتسليم التلقائي عند الصفر:
/// يفوّض كل شيء للـFake ما عدا بدء المحاولة (موعد في الماضي) وعدّ
/// نداءات التسليم (لإثبات «مرة واحدة» بلا تسليم ثانٍ).
class _ExpiredDeadlineExamsRepository implements ExamsRepository {
  _ExpiredDeadlineExamsRepository(this._inner);

  final FakeExamsRepository _inner;
  int submitCalls = 0;

  @override
  Future<OnlineExam?> getForAssessment(
    String teacherId,
    String assessmentId,
  ) =>
      _inner.getForAssessment(teacherId, assessmentId);

  @override
  Future<OnlineExam> create(
    String teacherId,
    String assessmentId,
    String groupId,
  ) =>
      _inner.create(teacherId, assessmentId, groupId);

  @override
  Future<OnlineExam> update(
    String teacherId,
    String examId,
    OnlineExamInput input,
  ) =>
      _inner.update(teacherId, examId, input);

  @override
  Future<void> delete(String teacherId, String examId) =>
      _inner.delete(teacherId, examId);

  @override
  Future<CreatedExamLink> createLink(
    String teacherId,
    String examId,
    String? endsAt,
  ) =>
      _inner.createLink(teacherId, examId, endsAt);

  @override
  Future<List<ExamToken>> tokens(String teacherId, String examId) =>
      _inner.tokens(teacherId, examId);

  @override
  Future<void> revokeToken(String teacherId, String tokenId) =>
      _inner.revokeToken(teacherId, tokenId);

  @override
  Future<List<ExamAttemptItem>> attempts(String teacherId, String examId) =>
      _inner.attempts(teacherId, examId);

  @override
  Future<ExamInfo> info(String rawToken) => _inner.info(rawToken);

  @override
  Future<ExamStartResult> startAttempt(
    String rawToken,
    String studentCode,
  ) async {
    final result = await _inner.startAttempt(rawToken, studentCode);
    return ExamStartResult(
      attemptId: result.attemptId,
      resumed: result.resumed,
      attemptNo: result.attemptNo,
      startedAt: result.startedAt,
      deadlineAt:
          DateTime.now().subtract(const Duration(seconds: 1)).toIso8601String(),
      durationMinutes: result.durationMinutes,
      maxAttempts: result.maxAttempts,
      attemptsUsed: result.attemptsUsed,
      studentName: result.studentName,
      examTitle: result.examTitle,
      allowReview: result.allowReview,
      presentation: result.presentation,
    );
  }

  @override
  Future<ExamStartResult> startAttemptWithAccount(
    String rawToken,
    String sessionToken,
  ) =>
      _inner.startAttemptWithAccount(rawToken, sessionToken);

  @override
  Future<ExamSubmitResult> submitAttempt(
    String rawToken,
    String attemptId,
    ExamAnswers answers,
  ) async {
    submitCalls++;
    return _inner.submitAttempt(rawToken, attemptId, answers);
  }
}

void main() {
  testWidgets('رابط ولي أمر كامل يعرض النظرة + بطاقة تعيين كلمة السر',
      (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.guardian,
          studentId: 'st-1',
          rawToken: 'fake-token',
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('طالب تجريبي'), findsWidgets);
    expect(find.text('92%'), findsOneWidget);
    // الرصيد 300 يظهر مرتين: شارة الموقف المالي + باقي فاتورة نوفمبر.
    expect(find.text('300'), findsWidgets);
    // تسمية الشهر داخل سطر تنبيه الفاتورة (نص مركّب — لا Text مستقل).
    expect(find.textContaining('نوفمبر 2026'), findsOneWidget);
    expect(find.text('تنبيهات الوصول والمغادرة'), findsOneWidget);
    expect(find.text('إثبات دفع'), findsOneWidget);
    expect(find.text('مواعيد الحصص'), findsOneWidget);
    expect(find.text('آخر الدرجات'), findsOneWidget);
    expect(find.text('ملاحظات المدرس'), findsOneWidget);
    expect(find.text('سجل الحضور الأخير'), findsOneWidget);
    expect(find.text('عيّن كلمة سر لدخولك الجاي'), findsOneWidget);
    // اختيار لقطة الإثبات حي (مزامنة الويب) — صف الاختيار بلا «قريبًا».
    expect(find.text('اختار صورة التحويل'), findsOneWidget);
    expect(find.text('قريباً'), findsNothing);
  });

  testWidgets('الدخول بحساب ولي أمر يفتح النظرة مباشرة (طالب واحد)',
      (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(const PortalModeView(role: PortalAccountRole.guardian)),
    );
    await _settle(tester);
    expect(find.text('الدخول بحسابك'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '01012345678');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    // ضخة قبل الضغط: onChanged يعيد البناء ويفعّل الزر (بلاها الزر
    // يفضل معطّلاً والضغط لا يفعل شيئًا).
    await tester.pump();
    await tester.tap(find.text('دخول'));
    await _settle(tester);
    expect(find.text('طالب تجريبي'), findsWidgets);
    expect(find.text('92%'), findsOneWidget);
  });

  testWidgets('جلسة محفوظة تفتح النظرة بلا بطاقة دخول', (tester) async {
    _phoneSize(tester);
    final store = _MemoryStore();
    store.values['portal.session.guardian'] = 'fake-portal-session-token';
    await tester.pumpWidget(
      _harness(
        const PortalModeView(role: PortalAccountRole.guardian),
        overrides: _portalOverrides(store: store),
      ),
    );
    await _settle(tester);
    expect(find.text('الدخول بحسابك'), findsNothing);
    expect(find.text('طالب تجريبي'), findsWidgets);
  });

  testWidgets('رابط ولي أمر بلا معرّف طالب = رسالة رابط غير مكتمل',
      (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.guardian,
          rawToken: 'fake-token',
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('الرابط غير مكتمل'), findsOneWidget);
  });

  testWidgets('رابط طالب يعرض نظرة الطالب بأقسامها', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.student,
          rawToken: 'fake-token',
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('طالب تجريبي'), findsWidgets);
    expect(find.text('حصصي القادمة'), findsOneWidget);
    expect(find.text('واجباتي'), findsOneWidget);
    expect(find.text('درجاتي'), findsOneWidget);
    expect(find.text('نتائج امتحاناتي الإلكترونية'), findsOneWidget);
    expect(find.text('مدفوعاتي وحسابي'), findsOneWidget);
    expect(find.text('1 من 2 حصة'), findsOneWidget);
  });

  testWidgets('تعيين كلمة سر قصيرة يرفضها التحقق العميل', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.guardian,
          studentId: 'st-1',
          rawToken: 'fake-token',
        ),
      ),
    );
    await _settle(tester);
    // بطاقة تعيين كلمة السر أسفل تمرير طويل — أظهرها أولًا وإلا
    // وقع الضغط خارج نافذة العرض ولم يُرسل النموذج.
    await tester.ensureVisible(find.byType(TextField).last);
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'abc');
    await tester.pump();
    await tester.ensureVisible(find.text('تعيين كلمة السر'));
    await tester.pump();
    await tester.tap(find.text('تعيين كلمة السر'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('كلمة السر لازم تكون من 6 لـ 72 حرف.'),
      findsOneWidget,
    );
  });

  testWidgets('مقدمة الامتحان تعرض العنوان وكود الطالب وزر البدء معطّلاً',
      (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(const ExamView(rawToken: 'fake-exam-token')),
    );
    await _settle(tester);
    expect(find.textContaining('اختبار تجريبي'), findsWidgets);
    expect(find.text('ابدأ الامتحان'), findsOneWidget);
    // الزر معطّل والكود فاضي (AppButton = FilledButton داخليًا).
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'ابدأ الامتحان'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('Exam starts through a saved student session', (tester) async {
    _phoneSize(tester);
    final store = _MemoryStore();
    await PortalSessionStore(store).save(
      PortalAccountRole.student,
      'test-student-session',
    );
    final auth = FakePortalAuthService(role: PortalAccountRole.student);
    await tester.pumpWidget(
      _harness(
        const ExamView(rawToken: 'fake-exam-token'),
        overrides: _portalOverrides(store: store, auth: auth),
      ),
    );
    await _settle(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(ExamView)));
    final start = find.text(l10n.exams_page_account_continue('طالب تجريبي'));
    await tester.ensureVisible(start);
    await tester.tap(start);
    await _settle(tester);
    expect(find.textContaining('ما ناتج ٢ + ٢؟'), findsOneWidget);
  });

  testWidgets(
      'Guardian sign-in is rejected for exam entry without saving a student session',
      (tester) async {
    _phoneSize(tester);
    final store = _MemoryStore();
    final auth = FakePortalAuthService();
    await tester.pumpWidget(
      _harness(
        const ExamView(rawToken: 'fake-exam-token'),
        overrides: _portalOverrides(store: store, auth: auth),
      ),
    );
    await _settle(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(ExamView)));
    await tester.ensureVisible(find.byType(TextField).at(1));
    await tester.enterText(find.byType(TextField).at(1), 'guardian-demo');
    await tester.ensureVisible(find.byType(TextField).at(2));
    await tester.enterText(find.byType(TextField).at(2), 'fixture-only');
    await tester.pump();
    final submit = find.text(l10n.portal_login_submit);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await _settle(tester);
    expect(find.text(l10n.exam_error_student_account), findsOneWidget);
    expect(store.values, isEmpty);
    expect(auth.loggedOut, isTrue);
    expect(find.text(l10n.exams_page_start_exam), findsOneWidget);
  });

  testWidgets('Saved answers come back when an attempt resumes',
      (tester) async {
    _phoneSize(tester);
    final store = _MemoryStore();
    await ExamAnswersStore(store).write('att-fake-new', const {'q-2': '٩'});
    await tester.pumpWidget(
      _harness(
        const ExamView(rawToken: 'fake-exam-token'),
        overrides: _portalOverrides(store: store),
      ),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'T-001');
    await tester.pump();
    await tester.tap(find.text('ابدأ الامتحان'));
    await _settle(tester);
    expect(find.text('٩'), findsWidgets);
    await tester.tap(find.text('تسليم الامتحان'));
    await tester.pump();
    await tester.tap(find.text('تسليم الامتحان').last);
    await _settle(tester);
    expect(
      store.values.containsKey(ExamAnswersStore.keyFor('att-fake-new')),
      isFalse,
    );
  });

  testWidgets('تدفق الامتحان كاملاً: بدء ← إجابتان ← تسليم ← نتيجة',
      (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(const ExamView(rawToken: 'fake-exam-token')),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'T-001');
    await tester.pump();
    await tester.tap(find.text('ابدأ الامتحان'));
    await _settle(tester);
    expect(find.textContaining('ما ناتج ٢ + ٢؟'), findsOneWidget);
    expect(find.textContaining('ما ناتج ٣ × ٣؟'), findsOneWidget);
    await tester.tap(find.text('٤'));
    await tester.pump();
    await tester.tap(find.text('٩'));
    await tester.pump();
    await tester.tap(find.text('تسليم الامتحان'));
    await tester.pump();
    expect(
      find.text('تسلّم الامتحان دلوقتي؟ مش هتقدر تعدّل إجاباتك بعد التسليم.'),
      findsOneWidget,
    );
    await tester.tap(find.text('تسليم الامتحان').last);
    await _settle(tester);
    expect(find.text('نتيجتك وصلت'), findsOneWidget);
    expect(find.text('5 من 10'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets(
      'التسليم التلقائي عند الصفر: موعد منقضٍ يسلّم بلا ضغطة ومرة واحدة',
      (tester) async {
    _phoneSize(tester);
    final exams = _ExpiredDeadlineExamsRepository(FakeExamsRepository());
    await tester.pumpWidget(
      _harness(
        const ExamView(rawToken: 'fake-exam-token'),
        overrides: _portalOverrides(exams: exams),
      ),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'T-001');
    await tester.pump();
    await tester.tap(find.text('ابدأ الامتحان'));
    // بدء المحاولة (250ms) ثم المؤقّت الدوري (500ms) يطلق التسليم
    // وحده — بلا أي إجابة وبلا ضغطة «تسليم الامتحان» من المستخدم.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(find.text('نتيجتك وصلت'), findsOneWidget);
    expect(find.text('5 من 10'), findsOneWidget);
    expect(exams.submitCalls, 1);
    // ضخ إضافي: المؤقّت اتلغى عند التسليم فلا تسليم ثانٍ.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(exams.submitCalls, 1);
  });
}
