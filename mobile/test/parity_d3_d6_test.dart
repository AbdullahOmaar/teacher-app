import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/text/text_cleaning.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/enrol/data/enrol_repository_impl.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/enrol/ui/enrol_view.dart';
import 'package:mister/features/enrol/ui/enrol_view_model.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/data/students_repository_impl.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/domain/student_input_rules.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'f3t9_test_fakes.dart';

/// خدمة وهمية مركّزة: تلتقط الكتابات والـRPC لفحص الحمولات.
class _StubService implements SupabaseService {
  @override
  String? get currentUserId => 'user-1';

  final List<({String table, Map<String, dynamic> values})> inserts = [];
  final List<({String table, Map<String, dynamic> values})> updates = [];
  final List<({String table, Map<String, dynamic> values})> upserts = [];
  final List<({String name, Map<String, dynamic> params})> rpcCalls = [];
  final Map<String, List<Map<String, dynamic>>> tables = {};
  String? lastSelectColumns;

  Map<String, dynamic> _row(Map<String, dynamic> values) => {
        ...values,
        'id': values['id'] ?? 'new-id',
        'public_code': values['public_code'] ?? 'ST-NEW',
        'created_at': '2026-11-28T18:30:00Z',
        'updated_at': '2026-11-28T18:30:00Z',
      };

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    inserts.add((table: table, values: values));
    return _row(values);
  }

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object?> filters,
  }) async {
    updates.add((table: table, values: values));
    return _row(values);
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {
    upserts.add((table: table, values: values));
  }

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    required String columns,
    Map<String, Object?> filters = const {},
  }) async {
    lastSelectColumns = columns;
    return tables[table] ?? [];
  }

  @override
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params, {dynamic Function(Object)? classifyError}) async {
    rpcCalls.add((name: name, params: params));
    if (name == 'check_usage_limit') return {'allowed': true};
    if (name == 'create_student_with_enrollments') {
      final student = (params['p_student'] as Map).cast<String, dynamic>();
      return _row({...student, 'teacher_id': params['p_teacher_id']});
    }
    if (name == 'import_students_bulk') {
      final rows = (params['p_rows'] as List).cast<Map<String, dynamic>>();
      return {
        'results': [
          for (final r in rows)
            {
              'row_number': r['row_number'],
              'ok': true,
              'student_id': 's-${r['row_number']}',
              'public_code': 'C-${r['row_number']}',
              'error': null,
            },
        ],
      };
    }
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} غير مستخدمة هنا');
}

/// انحدار مزامنة الويب D3 (token_plain للحجز) + D6-أ (تطبيع
/// أسماء الطلاب) — موجة #367.
void main() {
  group('D6-أ — cleanText/stripHtmlTags (مرآة lib/text.ts)', () {
    test('stripHtmlTags ينزع الوسوم ويبقي المحتوى', () {
      expect(stripHtmlTags('<b>أحمد</b> محمد'), 'أحمد محمد');
      expect(stripHtmlTags('<script>x</script>TEST'), 'xTEST');
      expect(stripHtmlTags('اسم عادي'), 'اسم عادي');
    });

    test('cleanText يقصّ ويدمج المسافات', () {
      expect(cleanText('  أحمد   محمد \n علي '), 'أحمد محمد علي');
    });
  });

  group('D6-أ — التطبيع المركزي', () {
    test('normalizeStudentInput: أسماء منزوعة الوسوم + نصوص + هواتف', () {
      final n = normalizeStudentInput(
        const StudentInput(
          name: ' <b>أحمد</b>   محمد ',
          grade: ' الصف  الثالث ',
          school: 'مدرسة   النور',
          phone: '1001234567',
          guardianName: '<i>محمد</i>  علي',
          guardianPhone: '٠١١١٢٣٤٥٦٧٨',
          levelNote: '  ملاحظة   مهمة ',
        ),
      );
      expect(n.name, 'أحمد محمد');
      expect(n.grade, 'الصف الثالث');
      expect(n.school, 'مدرسة النور');
      expect(n.phone, '01001234567');
      expect(n.guardianName, 'محمد علي');
      expect(n.guardianPhone, '01112345678');
      expect(n.levelNote, 'ملاحظة مهمة');
    });

    test('normalizeStudentInput: null تبقى null', () {
      final n = normalizeStudentInput(const StudentInput(name: 'أحمد'));
      expect(n.grade, isNull);
      expect(n.guardianName, isNull);
      expect(n.phone, isNull);
    });

    test('normalizeBulkStudentInput: نفس التطبيع + paused محفوظة', () {
      final n = normalizeBulkStudentInput(
        const BulkStudentInput(
          name: '<b>سارة</b>  خالد',
          guardianName: ' <u>خالد</u> ',
          phone: '1212345678',
          paused: true,
        ),
      );
      expect(n.name, 'سارة خالد');
      expect(n.guardianName, 'خالد');
      expect(n.phone, '01212345678');
      expect(n.paused, isTrue);
    });

    test('impl create/update: الحمولة منظفة', () async {
      final stub = _StubService();
      final repo = StudentsRepositoryImpl(stub);
      await repo.create(
        'teacher-1',
        const StudentInput(name: '<b>أحمد</b>  محمد', guardianName: '<i>علي</i>'),
      );
      expect(stub.inserts.single.values['name'], 'أحمد محمد');
      expect(stub.inserts.single.values['guardian_name'], 'علي');

      await repo.update(
        'teacher-1',
        's-1',
        const StudentInput(name: ' <b>أحمد</b>   محمد '),
      );
      expect(stub.updates.single.values['name'], 'أحمد محمد');
    });

    test('impl createStudentWithEnrollments: p_student منظفة', () async {
      final stub = _StubService();
      final repo = StudentsRepositoryImpl(stub);
      final created = await repo.createStudentWithEnrollments(
        'teacher-1',
        const BulkStudentInput(name: '<b>منى</b>  سامي'),
        const [],
      );
      expect(created.name, 'منى سامي');
      final call = stub.rpcCalls
          .singleWhere((c) => c.name == 'create_student_with_enrollments');
      expect((call.params['p_student'] as Map)['name'], 'منى سامي');
    });

    test('impl importStudentsBulk: حمولة الصف منظفة', () async {
      final stub = _StubService();
      final repo = StudentsRepositoryImpl(stub);
      await repo.importStudentsBulk('teacher-1', const [
        BulkImportRow(
          rowNumber: 1,
          student: BulkStudentInput(
            name: '<b>كريم</b>   وليد',
            guardianName: '<i>وليد</i>',
            phone: '1512345678',
          ),
        ),
      ]);
      final call =
          stub.rpcCalls.singleWhere((c) => c.name == 'import_students_bulk');
      final student =
          ((call.params['p_rows'] as List).first as Map)['student'] as Map;
      expect(student['name'], 'كريم وليد');
      expect(student['guardian_name'], 'وليد');
      expect(student['phone'], '01512345678');
    });

    test('fake: create/createWithEnrollments/import منظفة كالحقيقي',
        () async {
      final db = FakeDatabase.instance;
      final repo = FakeStudentsRepository(db);
      final created = await repo.create(
        FakeDatabase.teacherId,
        const StudentInput(name: '<b>هدى</b>  ناصر'),
      );
      expect(created.name, 'هدى ناصر');

      final atomic = await repo.createStudentWithEnrollments(
        FakeDatabase.teacherId,
        const BulkStudentInput(name: '<b>عمر</b>  فاروق'),
        const [],
      );
      expect(atomic.name, 'عمر فاروق');

      final results = await repo.importStudentsBulk(
        FakeDatabase.teacherId,
        const [
          BulkImportRow(
            rowNumber: 1,
            student: BulkStudentInput(name: '<b>ليلى</b>  حسن'),
          ),
        ],
      );
      expect(results.single.ok, isTrue);
      expect(
        db.students.any((s) => s.name == 'ليلى حسن'),
        isTrue,
      );
    });
  });

  group('D3 — token_plain في طبقة البيانات', () {
    setUpAll(() {
      AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
    });
    tearDownAll(() {
      AppConfig.webOriginForTest = '';
    });

    test('myLink يقرأ token_plain (linkCols تشمله)', () async {
      final stub = _StubService();
      stub.tables['enrolment_links'] = [
        {
          'teacher_id': 'teacher-1',
          'token_plain': 'raw-abc',
          'enabled': true,
          'last_used_at': null,
          'created_at': '2026-11-28T12:30:00Z',
          'updated_at': '2026-11-28T12:30:00Z',
        },
      ];
      final repo = EnrolRepositoryImpl(stub);
      final link = await repo.myLink('teacher-1');
      expect(link!.tokenPlain, 'raw-abc');
      expect(stub.lastSelectColumns, contains('token_plain'));
    });

    test('myLink: صف ما قبل 0111 بلا token_plain ⇒ null', () async {
      final stub = _StubService();
      stub.tables['enrolment_links'] = [
        {
          'teacher_id': 'teacher-1',
          'enabled': true,
          'last_used_at': null,
          'created_at': '2026-11-28T12:30:00Z',
          'updated_at': '2026-11-28T12:30:00Z',
        },
      ];
      final link = await EnrolRepositoryImpl(stub).myLink('teacher-1');
      expect(link!.tokenPlain, isNull);
    });

    test('generateLink يحفظ token_plain الخام في الـupsert', () async {
      final stub = _StubService();
      final generated =
          await EnrolRepositoryImpl(stub).generateLink('teacher-1');
      final values = stub.upserts.single.values;
      final rawToken = generated.link.split('t=').last;
      expect(values['token_plain'], rawToken);
      expect(values['token_hash'], isNot(rawToken));
    });
  });

  group('D3 — اشتقاق الرابط المعروض في الـViewModel', () {
    ProviderContainer containerWith(FakeEnrolRepository enrol) {
      final container = ProviderContainer(
        overrides: [
          enrolRepositoryProvider.overrideWithValue(enrol),
          enrolShareServiceProvider
              .overrideWithValue(FakeEnrolShareService()),
          teacherRepositoryProvider
              .overrideWithValue(FakeTeacherRepository()),
          authGatewayProvider.overrideWithValue(FakeAuthGateway()),
          settingsRepositoryProvider
              .overrideWithValue(FakeSettingsRepository()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 600));

    test('رمز محفوظ + أصل مضبوط ⇒ الرابط ورابط المركز ظاهران عند التحميل',
        () async {
      AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
      addTearDown(() => AppConfig.webOriginForTest = '');
      final container = containerWith(FakeEnrolRepository());
      container.read(enrolViewModelProvider.notifier);
      await settle();
      final state = container.read(enrolViewModelProvider);
      expect(
        state.rawLink,
        'https://teacher-app-prod.pages.dev/book?t=fake-token',
      );
      expect(
        state.centreLink,
        'https://teacher-app-prod.pages.dev/centre?t=fake-token',
      );
      expect(state.hasUnshowableLink, isFalse);
      expect(state.originMissing, isFalse);
    });

    test('رابط ما قبل 0111 ⇒ لا رابط معروض + حالة الملاحظة', () async {
      AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
      addTearDown(() => AppConfig.webOriginForTest = '');
      final enrol = FakeEnrolRepository()
        ..link = EnrolmentLink(
          teacherId: FakeDatabase.teacherId,
          enabled: true,
          lastUsedAt: null,
          createdAt: DateTime.utc(2026, 11, 28, 12, 30),
          updatedAt: DateTime.utc(2026, 11, 28, 12, 30),
        );
      final container = containerWith(enrol);
      container.read(enrolViewModelProvider.notifier);
      await settle();
      final state = container.read(enrolViewModelProvider);
      expect(state.rawLink, isNull);
      expect(state.centreLink, isNull);
      expect(state.hasUnshowableLink, isTrue);
      expect(state.originMissing, isFalse);
    });

    test('رمز محفوظ + أصل فارغ ⇒ حالة أصل غير مضبوط صادقة', () async {
      AppConfig.webOriginForTest = '';
      final container = containerWith(FakeEnrolRepository());
      container.read(enrolViewModelProvider.notifier);
      await settle();
      final state = container.read(enrolViewModelProvider);
      expect(state.rawLink, isNull);
      expect(state.hasUnshowableLink, isFalse);
      expect(state.originMissing, isTrue);
    });
  });

  group('D3 — لقطة 375px', () {
    setUpAll(() async {
      FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
      AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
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

    tearDownAll(() {
      AppConfig.webOriginForTest = '';
    });

    testWidgets('رابط ما قبل 0111 — ملاحظة التجديد الواحد — فاتح',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final enrol = FakeEnrolRepository()
        ..link = EnrolmentLink(
          teacherId: FakeDatabase.teacherId,
          enabled: true,
          lastUsedAt: DateTime.utc(2026, 11, 28, 16, 30),
          createdAt: DateTime.utc(2026, 11, 28, 12, 30),
          updatedAt: DateTime.utc(2026, 11, 28, 16, 30),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            enrolRepositoryProvider.overrideWithValue(enrol),
            enrolShareServiceProvider
                .overrideWithValue(FakeEnrolShareService()),
            teacherRepositoryProvider
                .overrideWithValue(FakeTeacherRepository()),
            authGatewayProvider.overrideWithValue(FakeAuthGateway()),
            settingsRepositoryProvider
                .overrideWithValue(FakeSettingsRepository()),
            currentTeacherIdProvider
                .overrideWith((ref) async => FakeDatabase.teacherId),
            nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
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
            home: const Scaffold(body: EnrolView()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      // الملاحظة ظاهرة والرابط غير معروض (لا ادعاء كاذب).
      expect(find.textContaining('مش هنقدر نعرضه تاني'), findsOneWidget);
      expect(find.textContaining('/book?t='), findsNothing);
      await expectLater(
        find.byType(EnrolView),
        matchesGoldenFile('goldens/parity_d3_enrol_unshowable_light.png'),
      );
    });
  });
}
