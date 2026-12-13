import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/data/auth_repository_impl.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/data/teacher_repository_impl.dart';
import 'package:mister/features/auth/domain/auth_validation.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/auth/ui/account_deleted_view.dart';
import 'package:mister/features/auth/ui/identity_gate.dart';
import 'package:mister/features/auth/ui/login_view.dart';
import 'package:mister/features/auth/ui/onboarding_view.dart';
import 'package:mister/features/profile/data/fake_handle_service.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'f1t5_login_attendance_fakes.dart';

// ---------------------------------------------------------------------------
// وهميات محلية — بوابة/خدمة/ريبو مدرّس قابلة للضبط بلا خادم.
// ---------------------------------------------------------------------------

class _FakeGateway implements AuthGateway {
  bool hasSession = true;
  bool instantSignInOk = true;
  int signUpCalls = 0;
  int signInCalls = 0;
  int verifyCalls = 0;
  int resendCalls = 0;

  @override
  Future<SignUpGatewayResult> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  }) async {
    signUpCalls++;
    return (hasSession: hasSession, userId: 'user-1');
  }

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    if (!instantSignInOk) {
      throw const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_email_not_confirmed',);
    }
  }

  @override
  Future<String?> verifySignUpCode({
    required String email,
    required String code,
  }) async {
    verifyCalls++;
    return 'user-1';
  }

  @override
  Future<void> resendSignUpConfirmation(String email) async => resendCalls++;

  @override
  Future<void> signOut() async {}
  @override
  Future<void> resetPasswordForEmail(String email) async {}
  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async {}
  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async {}
  @override
  Future<void> linkPhone(String phoneE164) async {}
  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async {}
  @override
  Stream<bool> get authStateChanges => const Stream.empty();
  @override
  String? get currentUserId => 'user-1';
  @override
  String? get currentUserEmail => 'teacher@example.com';
  @override
  DateTime? get currentUserCreatedAt => DateTime(2026, 11, 28);
  @override
  Map<String, dynamic>? get currentUserMetadata =>
      {'display_name': 'أحمد محمد', 'phone': '01012345678'};
  @override
  String? get currentUserPhone => null;
}

class _FakeService implements SupabaseService {
  bool canRegister = true;
  bool gateMissing = false;
  int claimed = 0;
  final List<String> rpcNames = [];
  Map<String, dynamic>? profileRow;
  bool profileRpcMissing = false;
  List<Map<String, dynamic>> teachersRows = [];
  final List<Map<String, dynamic>> inserted = [];

  @override
  String? get currentUserId => 'user-1';

  @override
  Future<Map<String, dynamic>?> rpc(
    String name,
    Map<String, dynamic> params,
  ) async {
    rpcNames.add(name);
    if (name == 'claim_teacher_invites') return {'claimed': claimed};
    if (name == 'create_teacher_profile_for_self') {
      if (profileRpcMissing) {
        throw const AppError(
            kind: AppErrorKind.unknown, arbKey: 'common_schema_missing',);
      }
      return profileRow;
    }
    return null;
  }

  @override
  Future<T?> rpcScalar<T>(String name, Map<String, dynamic> params) async {
    rpcNames.add(name);
    if (gateMissing) {
      throw const AppError(
          kind: AppErrorKind.unknown, arbKey: 'common_schema_missing',);
    }
    return canRegister as T;
  }

  @override
  Future<List<Map<String, dynamic>>> selectUnordered(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async =>
      teachersRows;

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    inserted.add(values);
    final row = <String, dynamic>{
      'id': values['id'],
      'owner_user_id': values['owner_user_id'],
      'display_name': values['display_name'],
      'avatar_url': null,
      'phone': values['phone'],
      'handle': null,
      'account_activated': false,
      'deleted_at': null,
      'created_at': '2026-11-28T00:00:00Z',
      'updated_at': '2026-11-28T00:00:00Z',
    };
    teachersRows = [row];
    return row;
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

class _FakeTeacherRepo implements TeacherRepository {
  int ensureCalls = 0;
  String? ensuredName;
  Teacher? workspace;
  DateTime? deletedAt;
  final List<String> pendingSaved = [];

  Teacher get _teacher =>
      workspace ??
      Teacher(
        id: 'user-1',
        ownerUserId: 'user-1',
        displayName: 'أحمد محمد',
        createdAt: DateTime(2026, 11, 28),
        updatedAt: DateTime(2026, 11, 28),
      );

  @override
  Future<Teacher> ensureOwnProfile({
    required String displayName,
    String? phone,
    String? handle,
  }) async {
    ensureCalls++;
    ensuredName = displayName;
    return _teacher;
  }

  @override
  Future<DateTime?> accountDeletedAt() async => deletedAt;

  @override
  Future<void> savePendingHandle(String teacherId, String handle) async =>
      pendingSaved.add('$teacherId|$handle');

  @override
  Future<void> applyPendingHandleIfActivated(Teacher teacher) async {}

  @override
  Future<Teacher> currentWorkspace() async => _teacher;
  @override
  Future<List<Teacher>> listWorkspaces() async => [_teacher];
  @override
  Future<void> switchWorkspace(String teacherId) async {}
  @override
  Future<List<TeacherMember>> listMembers(String teacherId) async => const [];
  @override
  Future<Teacher> createAccountProfile({required String displayName}) async =>
      _teacher;
  @override
  Stream<String> get workspaceChanged => const Stream.empty();
  @override
  Future<Teacher?> managedCentre() async => _teacher;
}

Widget _harness(Widget child, {List<Override> overrides = const []}) {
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

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('دوال صافية — مرآة الويب', () {
    test('validateEmailFieldKey: فارغ/باطل/سليم', () {
      expect(validateEmailFieldKey('  '), 'auth_err_email_required');
      expect(validateEmailFieldKey('abc'), 'auth_auth_api_invalid_email');
      expect(validateEmailFieldKey('a@b.co'), isNull);
    });

    test('signUpNextStep: جلسة أو دخول فوري = دخول، غير ذلك كود', () {
      expect(
        signUpNextStep(hasSession: true, instantSignInOk: false),
        SignUpNextStep.enter,
      );
      expect(
        signUpNextStep(hasSession: false, instantSignInOk: true),
        SignUpNextStep.enter,
      );
      expect(
        signUpNextStep(hasSession: false, instantSignInOk: false),
        SignUpNextStep.code,
      );
    });

    test('onboardingPrefill: أولوية الاسم والهاتف', () {
      final a = onboardingPrefill(
        userMetadata: {'full_name': 'Google Name', 'phone': '0100'},
      );
      expect(a.displayName, 'Google Name');
      expect(a.phone, '0100');
      final b = onboardingPrefill(
        userMetadata: {'display_name': 'أحمد', 'name': 'X'},
        userPhone: '+2010',
      );
      expect(b.displayName, 'أحمد');
      expect(b.phone, '+2010');
    });

    test('transliterateArabic + handleCandidates من اسم عربي', () {
      expect(transliterateArabic('أحمد'), 'ahmd');
      final candidates = handleCandidates('أحمد محمد', null, 6);
      expect(candidates.first, 'ahmd_mhmd');
      expect(candidates.length, lessThanOrEqualTo(6));
      expect(candidates.every(isValidHandle), isTrue);
    });
  });

  group('AuthRepositoryImpl — تدفق إنشاء الحساب', () {
    test('بوابة دعوة رافضة: لا حساب يُنشأ أصلًا', () async {
      final gateway = _FakeGateway();
      final service = _FakeService()..canRegister = false;
      final repo = AuthRepositoryImpl(
        gateway,
        service,
        teacherRepository: _FakeTeacherRepo(),
      );
      await expectLater(
        repo.signUpWithEmail(
          email: 'a@b.co',
          password: 'password1',
          displayName: 'أحمد',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'auth_registration_invite_only',
          ),
        ),
      );
      expect(gateway.signUpCalls, 0);
    });

    test('بوابة غائبة (قبل 0057) = مسموح + جلسة فورية تنشئ الملف',
        () async {
      final gateway = _FakeGateway();
      final service = _FakeService()..gateMissing = true;
      final teachers = _FakeTeacherRepo();
      final repo = AuthRepositoryImpl(
        gateway,
        service,
        teacherRepository: teachers,
      );
      final outcome = await repo.signUpWithEmail(
        email: 'a@b.co',
        password: 'password1',
        displayName: 'أحمد',
      );
      expect(outcome, SignUpOutcome.entered);
      expect(teachers.ensureCalls, 1);
    });

    test('دعوة مُدّعاة = مساعد ينضم بلا ملف خاص', () async {
      final gateway = _FakeGateway();
      final service = _FakeService()..claimed = 1;
      final teachers = _FakeTeacherRepo();
      final repo = AuthRepositoryImpl(
        gateway,
        service,
        teacherRepository: teachers,
      );
      final outcome = await repo.signUpWithEmail(
        email: 'a@b.co',
        password: 'password1',
        displayName: 'أحمد',
      );
      expect(outcome, SignUpOutcome.entered);
      expect(teachers.ensureCalls, 0);
    });

    test('بلا جلسة وفشل الدخول الفوري = شاشة كود، والتأكيد يكمل العقد',
        () async {
      final gateway = _FakeGateway()
        ..hasSession = false
        ..instantSignInOk = false;
      final service = _FakeService();
      final teachers = _FakeTeacherRepo();
      final repo = AuthRepositoryImpl(
        gateway,
        service,
        teacherRepository: teachers,
      );
      final outcome = await repo.signUpWithEmail(
        email: 'a@b.co',
        password: 'password1',
        displayName: 'أحمد',
      );
      expect(outcome, SignUpOutcome.needsCode);
      expect(teachers.ensureCalls, 0);
      await repo.confirmSignUpCode(
        email: 'a@b.co',
        code: '123456',
        displayName: 'أحمد',
      );
      expect(gateway.verifyCalls, 1);
      expect(teachers.ensureCalls, 1);
      await repo.resendSignUpConfirmation('a@b.co');
      expect(gateway.resendCalls, 1);
    });
  });

  group('TeacherRepositoryImpl — ensureOwnProfile/حذف/معلّق', () {
    test('RPC البوابة يرجع الصف + اسم مولّد عند غيابه', () async {
      final service = _FakeService()
        ..profileRow = {
          'id': 'user-1',
          'owner_user_id': 'user-1',
          'display_name': 'أحمد محمد',
          'avatar_url': null,
          'phone': null,
          'handle': null,
          'account_activated': false,
          'deleted_at': null,
          'created_at': '2026-11-28T00:00:00Z',
          'updated_at': '2026-11-28T00:00:00Z',
        };
      final handles = FakeHandleService();
      final repo = TeacherRepositoryImpl(service, handleService: handles);
      final teacher = await repo.ensureOwnProfile(displayName: 'أحمد محمد');
      expect(teacher.handle, 'ahmd_mhmd');
      expect(handles.claimed['user-1'], 'ahmd_mhmd');
    });

    test('غياب RPC يسقط للمسار القديم insert بمعرّف المستخدم', () async {
      final service = _FakeService()..profileRpcMissing = true;
      final repo = TeacherRepositoryImpl(
        service,
        handleService: FakeHandleService(),
      );
      final teacher = await repo.ensureOwnProfile(
        displayName: 'أحمد',
        phone: '01012345678',
      );
      expect(service.inserted.single['id'], 'user-1');
      expect(teacher.displayName, 'أحمد');
    });

    test('accountDeletedAt متسامحة: خطأ قراءة = null', () async {
      final service = _FakeService()
        ..teachersRows = [
          {'deleted_at': '2026-11-01T00:00:00Z'},
        ];
      final repo = TeacherRepositoryImpl(service);
      expect(await repo.accountDeletedAt(), DateTime.utc(2026, 11, 1));
    });
  });

  group('mapSupabaseError — مفاتيح التسجيل', () {
    test('banned/already registered/weak/registration closed/activation',
        () {
      expect(
        mapSupabaseError(const AuthException('User is banned')).arbKey,
        'auth_err_account_deleted',
      );
      expect(
        mapSupabaseError(const AuthException('User already registered'))
            .arbKey,
        'auth_auth_api_already_registered',
      );
      expect(
        mapSupabaseError(const AuthException('Password should be at least 8'))
            .arbKey,
        'auth_password_too_short',
      );
      expect(
        mapSupabaseError(
          const PostgrestException(message: 'registration closed'),
        ).arbKey,
        'auth_registration_invite_only',
      );
      expect(
        mapSupabaseError(
          const PostgrestException(message: 'account_not_activated'),
        ).arbKey,
        'common_account_not_activated',
      );
    });
  });

  group('ويدجتات — دخول/إنشاء/كود/إكمال/محذوف/بوابة', () {
    testWidgets('تبويبا الدخول والإنشاء + نموذج الإنشاء الكامل',
        (tester) async {
      _phoneSize(tester);
      final auth = FakeAuthRepository();
      await tester.pumpWidget(
        _harness(
          const LoginView(),
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            supabaseConfiguredProvider.overrideWithValue(true),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('تسجيل الدخول'), findsWidgets);
      await tester.tap(find.text('حساب جديد').first);
      await tester.pump();
      expect(find.text('اسم المدرس'), findsOneWidget);
      expect(find.textContaining('بيتولّد تلقائياً'), findsOneWidget);
      expect(find.text('إنشاء الحساب'), findsOneWidget);
    });

    testWidgets('إنشاء يحتاج كودًا يعرض شاشة الكود بعدّادها',
        (tester) async {
      _phoneSize(tester);
      final auth = FakeAuthRepository()
        ..signUpOutcome = SignUpOutcome.needsCode;
      await tester.pumpWidget(
        _harness(
          const LoginView(),
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            supabaseConfiguredProvider.overrideWithValue(true),
          ],
        ),
      );
      await tester.pump();
      await tester.tap(find.text('حساب جديد').first);
      await tester.pump();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'أحمد محمد');
      await tester.enterText(fields.at(2), 'a@b.co');
      await tester.enterText(fields.at(4), 'password1');
      await tester.enterText(fields.at(5), 'password1');
      await tester.ensureVisible(find.text('إنشاء الحساب'));
      await tester.pump();
      await tester.tap(find.text('إنشاء الحساب'));
      await tester.pump();
      await tester.pump();
      expect(find.text('كود التحقق'), findsOneWidget);
      expect(find.textContaining('60'), findsWidgets);
      expect(find.text('تغيير البريد'), findsOneWidget);
      // تصريف عدّاد إعادة الإرسال (60ث) قبل نهاية الاختبار.
      await tester.pump(const Duration(seconds: 61));
    });

    testWidgets('Onboarding: تعبئة من بيانات الحساب + اقتراح اسم',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const OnboardingView(),
          overrides: [
            authGatewayProvider.overrideWithValue(_FakeGateway()),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            teacherRepositoryProvider.overrideWithValue(_FakeTeacherRepo()),
            handleServiceProvider.overrideWithValue(FakeHandleService()),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('أحمد محمد'), findsOneWidget);
      expect(find.text('إنشاء ملف المدرس والبدء'), findsOneWidget);
    });

    testWidgets('حساب محذوف: عنوان + خروج بلا بيانات', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          AccountDeletedView(deletedAt: DateTime(2026, 11, 1)),
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('الحساب ده محذوف'), findsOneWidget);
      expect(find.text('تسجيل الخروج'), findsOneWidget);
    });

    testWidgets('بوابة الهوية: لا ملف = Onboarding، محذوف = شاشة الحذف',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const IdentityGate(child: Text('المحتوى')),
          overrides: [
            authGatewayProvider.overrideWithValue(_FakeGateway()),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            teacherRepositoryProvider.overrideWithValue(_FakeTeacherRepo()),
            handleServiceProvider.overrideWithValue(FakeHandleService()),
            accountDeletedAtProvider.overrideWith((ref) async => null),
            currentTeacherIdProvider
                .overrideWith((ref) async => throw AppError.noTeacher()),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('المحتوى'), findsNothing);
      expect(find.byType(OnboardingView), findsOneWidget);
    });

    testWidgets('بوابة الهوية: محذوف = شاشة الحذف', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const IdentityGate(child: Text('المحتوى')),
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            teacherRepositoryProvider.overrideWithValue(_FakeTeacherRepo()),
            accountDeletedAtProvider
                .overrideWith((ref) async => DateTime(2026, 11, 1)),
            currentTeacherIdProvider.overrideWith((ref) async => 'user-1'),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('الحساب ده محذوف'), findsOneWidget);
    });
  });

  group('ذهبيات 375px', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final loader = FontLoader('IBM Plex Sans Arabic');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(
          rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
        );
      }
      await loader.load();
      final iconsLoader = FontLoader('MaterialIcons');
      iconsLoader
          .addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await iconsLoader.load();
    });

    testWidgets('لقطة إنشاء حساب', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const LoginView(),
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            supabaseConfiguredProvider.overrideWithValue(true),
          ],
        ),
      );
      await tester.pump();
      await tester.tap(find.text('حساب جديد').first);
      await tester.pump();
      await expectLater(
        find.byType(LoginView),
        matchesGoldenFile('goldens/parity_signup_light.png'),
      );
    });

    testWidgets('لقطة إكمال الحساب', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const OnboardingView(),
          overrides: [
            authGatewayProvider.overrideWithValue(_FakeGateway()),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            teacherRepositoryProvider.overrideWithValue(_FakeTeacherRepo()),
            handleServiceProvider.overrideWithValue(FakeHandleService()),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await expectLater(
        find.byType(OnboardingView),
        matchesGoldenFile('goldens/parity_onboarding_light.png'),
      );
    });

    testWidgets('لقطة حساب محذوف', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          AccountDeletedView(deletedAt: DateTime(2026, 11, 1)),
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          ],
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(AccountDeletedView),
        matchesGoldenFile('goldens/parity_account_deleted_light.png'),
      );
    });
  });
}
