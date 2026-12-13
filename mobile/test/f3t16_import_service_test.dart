import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/students/data/bulk_import_errors.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/data/students_repository_impl.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/import/data/student_import_service.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';

/// خدمة Supabase وهمية مركّزة على ما تلمسه مسارات الاستيراد:
/// `rpc` بسلوك قابل للبرمجة + `insertRow` بسجلّ.
class StubSupabaseService implements SupabaseService {
  @override
  String? get currentUserId => 'user-1';

  final List<({String name, Map<String, dynamic> params})> rpcCalls = [];
  final List<({String table, Map<String, dynamic> values})> inserts = [];

  /// معالج RPC: يرجع الرد أو يرمي — يُضبط لكل اختبار.
  Map<String, dynamic>? Function(String name, Map<String, dynamic> params)?
      rpcHandler;

  @override
  Future<Map<String, dynamic>?> rpc(
    String name,
    Map<String, dynamic> params, {
    AppError? Function(Object error)? classifyError,
  }) async {
    rpcCalls.add((name: name, params: params));
    final handler = rpcHandler;
    if (handler == null) return null;
    return handler(name, params);
  }

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    inserts.add((table: table, values: values));
    return {
      ...values,
      'id': 'new-student-id',
      'public_code': values['public_code'] ?? 'ST-NEW',
      'created_at': '2026-11-28T18:30:00Z',
      'updated_at': '2026-11-28T18:30:00Z',
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} غير مستخدمة هنا');
}

/// F3-T16 — عقود الاستيراد في طبقة البيانات (v3.10 §9-12 هـ):
/// مقاطع 50 + رجوع قديم من المقطع الأول فقط + نتائج صفًّا صفًّا
/// بلا رمي + ترجمة العلامات + حدّ المسارات الفردية.
void main() {
  const teacherId = 'teacher-1';

  BulkImportRow bulkRow(int n) => BulkImportRow(
        rowNumber: n,
        student: BulkStudentInput(name: 'طالب $n'),
      );

  Map<String, dynamic> okResultsFor(Map<String, dynamic> params) {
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

  const missingRpc = AppError(
    kind: AppErrorKind.unknown,
    arbKey: 'common_schema_missing',
    postgresCode: 'PGRST202',
  );

  group('importStudentsBulk', () {
    test('١٢٠ صفًا ⇒ ٣ نداءات بمقاطع ٥٠/٥٠/٢٠ ونتائج كاملة', () async {
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) => okResultsFor(params);
      final repo = StudentsRepositoryImpl(stub);
      final results = await repo.importStudentsBulk(
        teacherId,
        [for (var i = 1; i <= 120; i++) bulkRow(i)],
      );
      final bulkCalls =
          stub.rpcCalls.where((c) => c.name == 'import_students_bulk');
      expect(bulkCalls.length, 3);
      expect(
        bulkCalls.map((c) => (c.params['p_rows'] as List).length),
        [50, 50, 20],
      );
      expect(results.length, 120);
      expect(results.every((r) => r.ok), isTrue);
      // شكل الحمولة: student/enrollments/public_code لكل صف.
      final firstRow =
          (bulkCalls.first.params['p_rows'] as List).first as Map;
      final studentJson = firstRow['student'] as Map;
      expect(studentJson['name'], 'طالب 1');
      expect(firstRow.containsKey('public_code'), isTrue);
    });

    test('0088 غائبة في المقطع الأول ⇒ رجوع قديم صفًّا صفًّا', () async {
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) {
          if (name == 'import_students_bulk') throw missingRpc;
          if (name == 'check_usage_limit') return {'allowed': true};
          if (name == 'create_student_with_enrollments') {
            return {
              'id': 'legacy-1',
              'teacher_id': teacherId,
              'public_code': 'ST-L1',
              'name': 'طالب',
              'grade': null,
              'school': null,
              'paused': false,
              'phone': null,
              'guardian_name': null,
              'guardian_phone': null,
              'level_note': null,
              'created_at': '2026-11-28T18:30:00Z',
              'updated_at': '2026-11-28T18:30:00Z',
            };
          }
          return null;
        };
      final repo = StudentsRepositoryImpl(stub);
      final results = await repo.importStudentsBulk(
        teacherId,
        [bulkRow(1), bulkRow(2)],
      );
      expect(results.length, 2);
      expect(results.every((r) => r.ok), isTrue);
      expect(
        stub.rpcCalls
            .where((c) => c.name == 'create_student_with_enrollments')
            .length,
        2,
      );
    });

    test('0088 غائبة في مقطع لاحق ⇒ فشل ذلك المقطع وحده', () async {
      var bulkAttempts = 0;
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) {
          if (name == 'import_students_bulk') {
            bulkAttempts++;
            if (bulkAttempts == 2) throw missingRpc;
            return okResultsFor(params);
          }
          return null;
        };
      final repo = StudentsRepositoryImpl(stub);
      final results = await repo.importStudentsBulk(
        teacherId,
        [for (var i = 1; i <= 60; i++) bulkRow(i)],
      );
      expect(results.where((r) => r.ok).length, 50);
      final failed = results.where((r) => !r.ok).toList();
      expect(failed.length, 10);
      expect(failed.first.errorMarker, 'arb:common_schema_missing');
    });

    test('ردّ مشوّه ⇒ المقطع فاشل برسالة عامة والباقي يكمل', () async {
      var bulkAttempts = 0;
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) {
          if (name == 'import_students_bulk') {
            bulkAttempts++;
            if (bulkAttempts == 1) return {'unexpected': true};
            return okResultsFor(params);
          }
          return null;
        };
      final repo = StudentsRepositoryImpl(stub);
      final results = await repo.importStudentsBulk(
        teacherId,
        [for (var i = 1; i <= 60; i++) bulkRow(i)],
      );
      expect(results.where((r) => !r.ok).length, 50);
      expect(
        results.first.errorMarker,
        'arb:students_import_error_fallback',
      );
      expect(results.where((r) => r.ok).length, 10);
    });
  });

  group('assertStudentsLimit (مسارات فردية فقط)', () {
    test('allowed=false من الخادم ⇒ يرمي مفتاح الحدّ', () async {
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) => {'allowed': false};
      final repo = StudentsRepositoryImpl(stub);
      await expectLater(
        repo.assertStudentsLimit(teacherId),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_usage_limit_students_reached',
          ),
        ),
      );
    });

    test('اشتقاق من limit/used عند غياب allowed', () async {
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) => {'limit': 50, 'used': 50};
      final repo = StudentsRepositoryImpl(stub);
      await expectLater(
        repo.assertStudentsLimit(teacherId),
        throwsA(isA<AppError>()),
      );
    });

    test('RPC غائبة ⇒ تخطٍّ صامت بلا رمي', () async {
      final stub = StubSupabaseService()
        ..rpcHandler = (name, params) => throw missingRpc;
      final repo = StudentsRepositoryImpl(stub);
      await repo.assertStudentsLimit(teacherId); // لا يرمي
    });
  });

  group('mapBulkImportRowError', () {
    test('العلامات المعروفة تُترجم، والمجهولة الخام لا تصل للعرض', () {
      expect(
        mapBulkImportRowError('duplicate_code', code: 'ST-1')?.arbKey,
        'students_imp_reason_code_exists',
      );
      expect(
        mapBulkImportRowError('limit_reached')?.arbKey,
        'settings_usage_limit_students_reached',
      );
      expect(
        mapBulkImportRowError('group_full:12')?.arbKey,
        'students_enroll_group_full',
      );
      expect(mapBulkImportRowError('weird_server_text'), isNull);
      expect(
        mapBulkImportRowError('arb:students_enroll_error')?.arbKey,
        'students_enroll_error',
      );
    });
  });

  group('StudentImportService فوق الوهميين', () {
    test('استيراد نصي: صالح يُنشأ، وبلا اسم يُتخطى، وبلا مجموعة ⇒ أول مجموعة (عقد الويب)', () async {
      final students = FakeStudentsRepository();
      final groups = FakeGroupsRepository();
      final service = StudentImportServiceImpl(students, groups);
      final groupList = await groups.list(teacherId);
      final groupName = groupList.first.name;
      final result = await service.quickImport(
        teacherId,
        'طالب جديد, 01012345678, $groupName\n'
        ', 01055554444\n'
        'طالب بلا مجموعة, 01098765432',
        guardianNameFor: (first) => 'ولي أمر $first',
      );
      expect(result.created, 2);
      // عقد الويب: سطر بلا نص مجموعة يسقط على أول مجموعة أيضًا.
      expect(result.enrolled, 2);
      expect(result.skippedLines, 1);
      expect(result.errors, isEmpty);
    });

    test('استيراد ملف: الأخطاء والمستبعد تُتخطى والجاهز يُنشأ', () async {
      final students = FakeStudentsRepository();
      final groups = FakeGroupsRepository();
      final service = StudentImportServiceImpl(students, groups);
      ClassifiedRow classified(
        String name,
        ImportRowStatus status, {
        ImportReason? reason,
      }) =>
          ClassifiedRow(
            row: ParsedStudentRow(rowNumber: 1, name: name),
            status: status,
            reason: reason,
          );
      final result = await service.importFromFile(
        teacherId,
        [
          FileImportItem(
            classified: classified('جاهز واحد', ImportRowStatus.ready),
          ),
          FileImportItem(
            classified: classified(
              'خاطئ',
              ImportRowStatus.error,
              reason: const ImportReason('students_imp_reason_empty_name'),
            ),
          ),
          FileImportItem(
            classified: classified('مكرر', ImportRowStatus.duplicate),
          ),
        ],
        guardianNameFor: (first) => 'ولي أمر $first',
      );
      expect(result.created, 1);
      expect(result.skipped, 2);
      expect(result.failed, 0);
    });
  });
}
