// اختبارات انحدار D147 — الرابط المقفول بعد تعيين كلمة سر يوصل
// لباب الدخول بدل «حصلت مشكلة مؤقتة» (مرآة isDeadPortalCredential
// في الويب — كوميت 7d44d54): الأنماط السبعة، تصنيف رسالة PostgREST
// قبل الترجمة المركزية، رسالة الانتهاء + بطاقة الدخول في الواجهة،
// والخطأ المجهول يبقى مؤقتًا قابلًا لإعادة المحاولة.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/data/portal_error_mapper.dart';
import 'package:mister/features/portal/data/portal_repository_impl.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/ui/portal_mode_view.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// ريبو بوابة يرمي خطأ نظرة مهيأً — لمحاكاة الرابط الميت/المجهول.
class _ThrowingPortalRepository extends FakePortalRepository {
  _ThrowingPortalRepository(this.error);

  final AppError error;

  @override
  Future<PortalOverview> overviewByToken(String rawToken, String studentId) =>
      Future.error(error);

  @override
  Future<StudentPortalOverview> studentOverview(String rawToken) =>
      Future.error(error);
}

/// خدمة ترمي خطأ PostgREST خامًا عبر عقد classifyError نفسه الذي
/// تنفذه SupabaseServiceImpl — لإثبات أن الريبو يمرر المصنّف.
class _ThrowingService implements SupabaseService {
  _ThrowingService(this.error);

  final Object error;

  @override
  Future<Map<String, dynamic>?> rpc(
    String name,
    Map<String, dynamic> params, {
    AppError? Function(Object error)? classifyError,
  }) async {
    throw classifyError?.call(error) ?? AppError.unknown();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _harness(
  Widget child, {
  required AppError overviewError,
  bool dark = false,
}) {
  return ProviderScope(
    overrides: [
      portalAuthServiceProvider.overrideWithValue(FakePortalAuthService()),
      portalRepositoryProvider
          .overrideWithValue(_ThrowingPortalRepository(overviewError)),
      portalSessionStoreProvider
          .overrideWithValue(PortalSessionStore(_MemoryStore())),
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
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump();
}

const _deadLinkError = AppError(
  kind: AppErrorKind.auth,
  arbKey: 'portal_link_invalid_error',
);

void main() {
  group('D147 — isDeadPortalCredentialMessage: الأنماط السبعة', () {
    test('كل صيغ رسالة الاعتماد الميت تُصنَّف ميتة', () {
      for (final m in [
        'invalid or expired token',
        'P0001: invalid or expired',
        'not authorized',
        'token not valid',
        'no session',
        'session expired',
        'permission denied for function student_portal_overview_by_token',
        'JWT expired',
      ]) {
        expect(isDeadPortalCredentialMessage(m), isTrue, reason: m);
      }
    });

    test('أخطاء الشبكة والمجهول ليست اعتمادًا ميتًا', () {
      expect(isDeadPortalCredentialMessage('Failed to fetch'), isFalse);
      expect(isDeadPortalCredentialMessage(''), isFalse);
      expect(isDeadPortalCredentialMessage(null), isFalse);
    });
  });

  group('D147 — classifyPortalOverviewError قبل الترجمة المركزية', () {
    test('رسالة PostgREST للاعتماد الميت تُترجم لمفتاح الرابط المنتهي', () {
      final classified = classifyPortalOverviewError(
        const PostgrestException(
          message: 'invalid or expired token',
          code: 'P0001',
        ),
      );
      expect(classified?.arbKey, 'portal_link_invalid_error');
      expect(classified?.kind, AppErrorKind.auth);
    });

    test('رسالة مجهولة أو خطأ غير PostgREST يعيد null للترجمة المركزية',
        () {
      expect(
        classifyPortalOverviewError(
          const PostgrestException(message: 'boom', code: 'XX000'),
        ),
        isNull,
      );
      expect(classifyPortalOverviewError(Exception('net')), isNull);
    });

    test('الريبو يمرر المصنّف: نظرة ولي الأمر والطالب', () async {
      final repo = PortalRepositoryImpl(
        _ThrowingService(
          const PostgrestException(
            message: 'permission denied for function portal_overview_by_token',
            code: '42501',
          ),
        ),
      );
      await expectLater(
        repo.overviewByToken('raw', 'st-1'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'portal_link_invalid_error'),
        ),
      );
      await expectLater(
        repo.studentOverview('raw'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'portal_link_invalid_error'),
        ),
      );
    });
  });

  group('D147 — واجهة الرابط الميت', () {
    testWidgets('رابط ولي أمر ميت: رسالة انتهاء + بطاقة دخول، بلا إعادة محاولة',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const PortalModeView(
            role: PortalAccountRole.guardian,
            studentId: 'st-1',
            rawToken: 'dead-token',
          ),
          overviewError: _deadLinkError,
        ),
      );
      await _settle(tester);
      expect(find.text('الرابط منتهي أو ملغي'), findsOneWidget);
      expect(
        find.textContaining('الرابط بيتقفل تلقائيًا'),
        findsOneWidget,
      );
      expect(find.text('الدخول بحسابك'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsNothing);
    });

    testWidgets('رابط طالب ميت: رسالة انتهاء + بطاقة دخول', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const PortalModeView(
            role: PortalAccountRole.student,
            rawToken: 'dead-token',
          ),
          overviewError: _deadLinkError,
        ),
      );
      await _settle(tester);
      expect(find.text('الرابط منتهي أو ملغي'), findsOneWidget);
      expect(
        find.textContaining('الرابط بيتقفل تلقائيًا'),
        findsOneWidget,
      );
      expect(find.text('الدخول بحسابك'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsNothing);
    });

    testWidgets('خطأ مجهول: مشكلة مؤقتة + إعادة محاولة، بلا بطاقة دخول',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const PortalModeView(
            role: PortalAccountRole.guardian,
            studentId: 'st-1',
            rawToken: 'some-token',
          ),
          overviewError: AppError.unknown(),
        ),
      );
      await _settle(tester);
      expect(find.text('حصلت مشكلة مؤقتة'), findsOneWidget);
      expect(find.text('الرابط سليم. جرّب تاني بعد شوية.'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('الدخول بحسابك'), findsNothing);
    });
  });

  group('D147 — لقطات 375px', () {
    setUpAll(() async {
      // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
      // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة
      // (بلوك FontLoader من screenshots_test.dart حرفيًا).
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

    for (final dark in [false, true]) {
      final suffix = dark ? 'dark' : 'light';
      testWidgets('لقطة رابط ولي أمر ميت ($suffix)', (tester) async {
        _phoneSize(tester);
        const screen = PortalModeView(
          role: PortalAccountRole.guardian,
          studentId: 'st-1',
          rawToken: 'dead-token',
        );
        await tester.pumpWidget(
          _harness(screen, overviewError: _deadLinkError, dark: dark),
        );
        await _settle(tester);
        await expectLater(
          find.byWidget(screen),
          matchesGoldenFile('goldens/d147_dead_link_guardian_$suffix.png'),
        );
      });
    }
  });
}
