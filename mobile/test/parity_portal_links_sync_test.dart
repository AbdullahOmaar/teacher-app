// اختبارات مزامنة روابط البوابة وإدارة حساب الدخول وبطاقة التقييم
// (فحص مطابقة 2026-12-10): إصلاح teacher_id الميت إنتاجيًا، هاتف
// خام مقصوص، إلغاء محروس بمهلة، ترتيب أحدث أولًا، كتلة الحساب،
// وبطاقة «قيّم مدرّسك» — ذهبيات 375px بساعة مثبّتة وFontLoader.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_repository_impl.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/ui/portal_account_block.dart';
import 'package:mister/features/portal/ui/teacher_rating_card.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'data_layer_test.dart';

Map<String, dynamic> _tokenRow(
  String id,
  String createdAt, {
  String? revokedAt,
}) =>
    {
      'id': id,
      'teacher_id': 't-1',
      'guardian_id': 'g-1',
      'student_id': 'st-1',
      'expires_at': '2027-01-01T00:00:00.000Z',
      'revoked_at': revokedAt,
      'last_used_at': null,
      'created_at': createdAt,
    };

void main() {
  group('normalizePhoneDigits (accounts.ts)', () {
    test('arabic digits + 10-digit national + international prefixes', () {
      expect(normalizePhoneDigits('٠١٠١٢٣٤٥٦٧٨'), '01012345678');
      expect(normalizePhoneDigits('1012345678'), '01012345678');
      expect(normalizePhoneDigits('+20 101 234 5678'), '01012345678');
      expect(normalizePhoneDigits('00201012345678'), '01012345678');
      expect(normalizePhoneDigits('01012345678'), '01012345678');
    });
  });

  group('effectiveGuardianFromStudent (api.ts)', () {
    test('raw trimmed phone, guardian_name first, fallback with first name',
        () {
      final a = effectiveGuardianFromStudent(
        studentName: 'أحمد محمد',
        guardianName: '  أبو أحمد ',
        guardianPhone: ' 0100 123 ',
        phone: '0111',
        fallbackName: (first) => 'ولي أمر $first',
      );
      expect(a.name, 'أبو أحمد');
      expect(a.phone, '0100 123'); // خام مقصوص — بلا تطبيع
      final b = effectiveGuardianFromStudent(
        studentName: 'أحمد محمد',
        guardianName: null,
        guardianPhone: ' ',
        phone: '01112223333',
        fallbackName: (first) => 'ولي أمر $first',
      );
      expect(b.name, 'ولي أمر أحمد');
      expect(b.phone, '01112223333');
      final c = effectiveGuardianFromStudent(
        studentName: 'أحمد',
        guardianName: '',
        guardianPhone: null,
        phone: null,
        fallbackName: (first) => 'ولي أمر $first',
      );
      expect(c.phone, isNull);
    });
  });

  group('createGuardianToken — unlinked guardian (production-dead fix)', () {
    test('upsert guardian_students carries teacher_id; name fetched; '
        'raw phone lookup/insert', () async {
      final service = FakeSupabaseService();
      service.tables['guardian_students'] = [];
      service.tables['students'] = [
        {
          'id': 'st-1',
          'teacher_id': 't-1',
          'name': 'أحمد محمد',
          'guardian_name': null,
          'guardian_phone': '0100 123 4567',
          'phone': null,
        },
      ];
      service.tables['guardians'] = [];
      final repo = PortalRepositoryImpl(service);
      final created = await repo.createGuardianToken('t-1', 'st-1');
      expect(created.rawToken, isNotEmpty);
      final linkUpsert = service.inserts
          .singleWhere((i) => i.table == 'guardian_students');
      expect(linkUpsert.values['teacher_id'], 't-1');
      expect(linkUpsert.values['student_id'], 'st-1');
      expect(service.lastUpsertOnConflict, 'guardian_id,student_id');
      final guardianInsert =
          service.inserts.singleWhere((i) => i.table == 'guardians');
      // بديل الاسم باسم الطالب الأول (name مجلوب فعلًا) والهاتف خام.
      expect(guardianInsert.values['display_name'], 'ولي أمر أحمد');
      expect(guardianInsert.values['phone'], '0100 123 4567');
    });

    test('no guardian phone → web designed error key', () async {
      final service = FakeSupabaseService();
      service.tables['guardian_students'] = [];
      service.tables['students'] = [
        {
          'id': 'st-1',
          'teacher_id': 't-1',
          'name': 'أحمد',
          'guardian_name': null,
          'guardian_phone': null,
          'phone': null,
        },
      ];
      final repo = PortalRepositoryImpl(service);
      await expectLater(
        repo.createGuardianToken('t-1', 'st-1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'portal_api_no_guardian_phone_error',
          ),
        ),
      );
    });
  });

  group('token lists + revoke (tokenLifecycle.ts)', () {
    test('newest first; revoke guarded IS NULL with 8s timeout; '
        'retry does not overwrite revoked_at', () async {
      final service = FakeSupabaseService();
      service.tables['guardian_access_tokens'] = [
        _tokenRow('old', '2026-11-01T00:00:00.000Z'),
        _tokenRow('new', '2026-11-20T00:00:00.000Z'),
        _tokenRow('mid', '2026-11-10T00:00:00.000Z'),
      ];
      final repo = PortalRepositoryImpl(service);
      final tokens = await repo.guardianTokens('t-1', studentId: 'st-1');
      expect(tokens.map((t) => t.id), ['new', 'mid', 'old']);

      await repo.revokeGuardianToken('t-1', 'new');
      final call = service.guardedUpdates.single;
      expect(call.nullColumn, 'revoked_at');
      expect(call.timeout, const Duration(seconds: 8));
      final firstRevokedAt =
          service.tables['guardian_access_tokens']![1]['revoked_at'];
      expect(firstRevokedAt, isNotNull);
      await repo.revokeGuardianToken('t-1', 'new');
      expect(
        service.tables['guardian_access_tokens']![1]['revoked_at'],
        firstRevokedAt,
      );
    });
  });

  group('teacher rating RPCs (profile/api.ts)', () {
    test('fetch parses; schema-missing fetch → null; submit params',
        () async {
      final service = FakeSupabaseService();
      final repo = PortalRepositoryImpl(service);
      service.rpcResults['my_teacher_rating_guardian'] = {
        'stars': 4,
        'comment': 'ممتاز',
      };
      final mine = await repo.myGuardianRating('raw', 'st-1');
      expect(mine?.stars, 4);
      expect(mine?.comment, 'ممتاز');

      service.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'common_schema_missing',
      );
      expect(await repo.myStudentRating('raw'), isNull);
      service.errorToThrow = null;

      await repo.submitStudentRating('raw', stars: 5);
      final call = service.rpcCalls.last;
      expect(call.name, 'submit_teacher_rating_student');
      expect(call.params, {'p_token': 'raw', 'p_stars': 5});
    });
  });

  group('widgets 375px', () {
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
      iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await iconsLoader.load();
    });

    Widget harness(Widget child) => ProviderScope(
          overrides: [
            portalRepositoryProvider
                .overrideWithValue(FakePortalRepository()),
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
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: child,
              ),
            ),
          ),
        );

    void phoneSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(375, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('account block: status, last login, set password, '
        'whatsapp after save', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(
          const PortalAccountBlock(
            teacherId: 't-1',
            role: PortalAccountRole.guardian,
            targetId: 'gdn-1',
            usernameHint: '01012345678',
            phone: '01012345678',
            portalPath: '/portal',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('حساب الدخول'), findsOneWidget);
      expect(find.text('الحساب مفعّل'), findsOneWidget);
      expect(find.text('لسه ما دخلش بحسابه'), findsOneWidget);
      expect(find.text('إيقاف الحساب'), findsOneWidget);
      expect(find.text('تسجيل الخروج من كل الأجهزة'), findsOneWidget);
      await expectLater(
        find.byType(PortalAccountBlock),
        matchesGoldenFile('goldens/parity_portal_account_block_light.png'),
      );

      await tester.enterText(find.byType(TextField), '123');
      await tester.pump();
      expect(
        find.text('كلمة السر لازم تكون من 6 لـ 72 حرف.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'secret12');
      await tester.pump();
      await tester.tap(find.text('إعادة تعيين كلمة السر'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('كلمة السر جاهزة'), findsOneWidget);
      expect(find.text('إرسال البيانات واتساب'), findsOneWidget);
    });

    testWidgets('rating card: stars, submit, thanks', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(
          const TeacherRatingCard(
            mode: PortalAccountRole.guardian,
            rawToken: 'raw',
            studentId: 'st-1',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('قيّم مدرّسك'), findsOneWidget);
      await expectLater(
        find.byType(TeacherRatingCard),
        matchesGoldenFile('goldens/parity_teacher_rating_light.png'),
      );
      await tester.tap(find.byIcon(Icons.star_border).at(4));
      await tester.pump();
      await tester.tap(find.text('إرسال التقييم'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('شكراً — تقييمك اتحفظ.'), findsOneWidget);
    });
  });
}
