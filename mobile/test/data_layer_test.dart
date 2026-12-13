import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/app_database.dart';
import 'package:mister/core/data/local_cache.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:mister/features/groups/data/groups_repository_impl.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/data/schedule_repository_impl.dart';
import 'package:mister/features/students/data/students_repository_impl.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// خدمة وهمية: صفوف جاهزة + تسجيل النداءات + خطأ عند الطلب.
class FakeSupabaseService implements SupabaseService {
  @override
  String? get currentUserId => 'user-1';

  final Map<String, List<Map<String, dynamic>>> tables = {};
  final List<({String table, Map<String, dynamic> values})> inserts = [];
  final List<({String name, Map<String, dynamic> params})> rpcCalls = [];
  String? lastRangeColumn;
  Object? lastRangeFrom;
  Object? lastRangeTo;
  Object? errorToThrow;

  void _maybeThrow() {
    final e = errorToThrow;
    if (e != null) throw e;
  }

  /// مطابقة فلاتر المساواة كما يفعل PostgREST (الخدمة الحقيقية
  /// ترشّح خادميًا؛ الـFake كان يرجع الجدول كاملًا بلا ترشيح فكانت
  /// قراءات المرور الثاني في الاستيراد تلتقط أول صف بلا تمييز).
  bool _matches(
    Map<String, dynamic> row,
    Map<String, Object> filters,
  ) =>
      filters.entries.every((entry) {
        final value = row[entry.key];
        return value == entry.value;
      });

  List<Map<String, dynamic>> _filtered(
    String table,
    Map<String, Object> filters,
  ) =>
      (tables[table] ?? const [])
          .where((row) => _matches(row, filters))
          .toList();

  @override
  Future<List<Map<String, dynamic>>> select(String table,
      {required String columns, required Map<String, Object> filters,}) async {
    _maybeThrow();
    return _filtered(table, filters);
  }

  @override
  Future<List<Map<String, dynamic>>> selectUnordered(String table,
      {required String columns, required Map<String, Object> filters,}) async {
    _maybeThrow();
    return _filtered(table, filters);
  }

  @override
  Future<List<Map<String, dynamic>>> selectRange(String table,
      {required String columns,
      required Map<String, Object> filters,
      required String rangeColumn,
      required Object from,
      required Object to,}) async {
    _maybeThrow();
    lastRangeColumn = rangeColumn;
    lastRangeFrom = from;
    lastRangeTo = to;
    return _filtered(table, filters)
        .where((row) {
          final value = row[rangeColumn]?.toString() ?? '';
          return value.compareTo(from.toString()) >= 0 &&
              value.compareTo(to.toString()) <= 0;
        })
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> selectIn(String table,
      {required String columns,
      required Map<String, Object> filters,
      required String inColumn,
      required List<Object> inValues,}) async {
    _maybeThrow();
    return _filtered(table, filters)
        .where((r) => inValues.contains(r[inColumn]))
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> selectPaged(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int from,
    required int to,
  }) async {
    _maybeThrow();
    final rows = _filtered(table, filters);
    rows.sort(
      (a, b) => (a[orderColumn]?.toString() ?? '')
          .compareTo(b[orderColumn]?.toString() ?? ''),
    );
    if (from >= rows.length) return const [];
    final end = to >= rows.length ? rows.length - 1 : to;
    return rows.sublist(from, end + 1);
  }

  @override
  Future<int> countExact(
    String table, {
    required Map<String, Object> filters,
  }) async {
    _maybeThrow();
    return _filtered(table, filters).length;
  }

  @override
  Future<List<Map<String, dynamic>>> selectDesc(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int limit,
  }) async {
    _maybeThrow();
    final rows = _filtered(table, filters);
    rows.sort(
      (a, b) => (b[orderColumn]?.toString() ?? '')
          .compareTo(a[orderColumn]?.toString() ?? ''),
    );
    return rows.take(limit).toList();
  }

  /// قراءة مرشّحة مركّبة بمعناها الخادمي في الذاكرة: مساواة +
  /// مقارنات نصية (gte/lte/lt) + ليس خاليًا + بحث ilike بأو +
  /// ترتيب متعدد + حد/نطاق — الفلاتر قبل الحد كما في PostgREST.
  /// العمود المضمّن (`sessions.session_date`) يُقرأ من الخريطة
  /// المتداخلة في الصف الوهمي.
  @override
  Future<List<Map<String, dynamic>>> selectFiltered(
    String table, {
    required String columns,
    Map<String, Object> filters = const {},
    Map<String, Object> gteFilters = const {},
    Map<String, Object> lteFilters = const {},
    Map<String, Object> ltFilters = const {},
    List<String> notNullColumns = const [],
    List<String> orIlikeColumns = const [],
    String? orIlikeTerm,
    List<({String column, bool ascending})> orderBy = const [],
    int? limit,
    int? rangeFrom,
    int? rangeTo,
  }) async {
    _maybeThrow();
    Object? valueOf(Map<String, dynamic> row, String column) {
      final dot = column.indexOf('.');
      if (dot < 0) return row[column];
      final nested = row[column.substring(0, dot)];
      if (nested is Map) return nested[column.substring(dot + 1)];
      return null;
    }

    bool cmp(
      Map<String, dynamic> row,
      Map<String, Object> bounds,
      bool Function(int) ok,
    ) =>
        bounds.entries.every((entry) {
          final value = valueOf(row, entry.key)?.toString();
          if (value == null) return false;
          return ok(value.compareTo(entry.value.toString()));
        });

    var rows = _filtered(table, filters)
        .where((row) => cmp(row, gteFilters, (c) => c >= 0))
        .where((row) => cmp(row, lteFilters, (c) => c <= 0))
        .where((row) => cmp(row, ltFilters, (c) => c < 0))
        .where(
          (row) => notNullColumns.every((c) => valueOf(row, c) != null),
        )
        .where((row) {
          if (orIlikeTerm == null || orIlikeColumns.isEmpty) return true;
          final term = orIlikeTerm.toLowerCase();
          return orIlikeColumns.any(
            (c) =>
                valueOf(row, c)?.toString().toLowerCase().contains(term) ??
                false,
          );
        })
        .toList();
    if (orderBy.isNotEmpty) {
      rows.sort((a, b) {
        for (final order in orderBy) {
          final av = valueOf(a, order.column)?.toString() ?? '';
          final bv = valueOf(b, order.column)?.toString() ?? '';
          final c = order.ascending ? av.compareTo(bv) : bv.compareTo(av);
          if (c != 0) return c;
        }
        return 0;
      });
    }
    if (rangeFrom != null && rangeTo != null) {
      if (rangeFrom >= rows.length) return const [];
      final end = rangeTo >= rows.length ? rows.length - 1 : rangeTo;
      rows = rows.sublist(rangeFrom, end + 1);
    }
    if (limit != null) rows = rows.take(limit).toList();
    return rows;
  }

  /// الحذوفات بنطاق المسجَّلة (table, filters, inColumn, inValues,
  /// rangeColumn, rangeFrom) — لفحص تنظيف التنبيهات في الاستيراد.
  final List<
      ({
        String table,
        Map<String, Object> filters,
        String inColumn,
        List<Object> inValues,
        String rangeColumn,
        Object rangeFrom,
      })> deletes = [];

  @override
  Future<void> deleteRange(
    String table, {
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
    required String rangeColumn,
    required Object rangeFrom,
  }) async {
    _maybeThrow();
    deletes.add(
      (
        table: table,
        filters: filters,
        inColumn: inColumn,
        inValues: inValues,
        rangeColumn: rangeColumn,
        rangeFrom: rangeFrom,
      ),
    );
    final rows = tables[table];
    if (rows == null) return;
    rows.removeWhere(
      (row) =>
          _matches(row, filters) &&
          inValues.contains(row[inColumn]) &&
          (row[rangeColumn]?.toString() ?? '')
                  .compareTo(rangeFrom.toString()) >=
              0,
    );
  }

  @override
  @override
  Future<void> upsertRow(String table, Map<String, dynamic> values,
      {required String onConflict,}) async {
    _maybeThrow();
    inserts.add((table: table, values: values));
    lastUpsertOnConflict = onConflict;
  }

  /// آخر قيمة `onConflict` في upsert — لفحص إبطال الرابط القديم
  /// عند التوليد (upsert على `teacher_id` — F3-T9).
  String? lastUpsertOnConflict;

  @override
  Future<Map<String, dynamic>> insertRow(
      String table, Map<String, dynamic> values,) async {
    _maybeThrow();
    inserts.add((table: table, values: values));
    return {
      ...values,
      'id': 'new-id',
      'public_code': 'ST-1',
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };
  }

  /// التحديثات المسجَّلة (table, values, filters) — لفحص إبطال الروابط.
  final List<
      ({
        String table,
        Map<String, dynamic> values,
        Map<String, Object> filters,
      })> updates = [];

  @override
  Future<Map<String, dynamic>> updateRow(
      String table, Map<String, dynamic> values,
      {required Map<String, Object> filters,}) async {
    _maybeThrow();
    updates.add((table: table, values: values, filters: filters));
    return {...values, 'id': filters['id']};
  }

  @override
  Future<void> deleteRow(String table,
          {required Map<String, Object> filters,}) async =>
      _maybeThrow();

  /// الحذوفات بشرط IS NULL المسجَّلة (table, filters, nullColumn) —
  /// لفحص إلغاء الدعوة المعلّقة (F3-T10): تُنفَّذ فعلًا على الجدول
  /// الوهمي (خلاف `deleteRow` القائم الذي يسجّل فقط).
  final List<
      ({
        String table,
        Map<String, Object> filters,
        String nullColumn,
      })> nullDeletes = [];

  @override
  Future<void> deleteRowIsNull(
    String table, {
    required Map<String, Object> filters,
    required String nullColumn,
  }) async {
    _maybeThrow();
    nullDeletes.add(
      (table: table, filters: filters, nullColumn: nullColumn),
    );
    final rows = tables[table];
    if (rows == null) return;
    rows.removeWhere(
      (row) => _matches(row, filters) && row[nullColumn] == null,
    );
  }

  /// التحديثات المحروسة بـ IS NULL المسجَّلة — لفحص إلغاء رابط
  /// بوابة (حارس revoked_at + مهلة 8 ثوانٍ): تُنفَّذ فعلًا على
  /// الجدول الوهمي فلا تُكتب فوق قيمة قائمة.
  final List<
      ({
        String table,
        Map<String, dynamic> values,
        Map<String, Object> filters,
        String nullColumn,
        Duration? timeout,
      })> guardedUpdates = [];

  @override
  Future<void> updateRowIsNull(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
    required String nullColumn,
    Duration? timeout,
  }) async {
    _maybeThrow();
    guardedUpdates.add((
      table: table,
      values: values,
      filters: filters,
      nullColumn: nullColumn,
      timeout: timeout,
    ),);
    for (final row in tables[table] ?? const <Map<String, dynamic>>[]) {
      if (_matches(row, filters) && row[nullColumn] == null) {
        row.addAll(values);
      }
    }
  }

  /// نتائج RPC الجاهزة حسب الاسم (لاختبارات البوابات/الامتحانات).
  final Map<String, Map<String, dynamic>> rpcResults = {};
  final Map<String, List<Map<String, dynamic>>> rpcListResults = {};

  /// خطأ يُرمى من uploadBytes فقط (لفحص تعويض فشل رفع الإثبات).
  Object? uploadErrorToThrow;

  @override
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params,
      {AppError? Function(Object error)? classifyError,}) async {
    _maybeThrow();
    rpcCalls.add((name: name, params: params));
    return rpcResults[name];
  }

  @override
  Future<List<Map<String, dynamic>>> rpcList(
      String name, Map<String, dynamic> params,
      {AppError? Function(Object error)? classifyError,}) async {
    _maybeThrow();
    rpcCalls.add((name: name, params: params));
    return rpcListResults[name] ?? const [];
  }

  /// قيمة قياسية يرجعها rpcScalar في الاختبارات (مثل رقم إيصال).
  Object? scalarResult = '2026-0001';

  @override
  Future<T?> rpcScalar<T>(
    String name,
    Map<String, dynamic> params, {
    AppError? Function(String? message)? classifyError,
  }) async {
    _maybeThrow();
    rpcCalls.add((name: name, params: params));
    final result = scalarResult;
    if (result is T) return result;
    return null;
  }

  /// نتائج استدعاء دوال الحافة الجاهزة حسب الاسم (لاختبارات المساعد).
  final Map<String, FunctionInvokeResult> functionResults = {};
  final List<({String name, Map<String, dynamic> body})> functionCalls = [];

  @override
  Future<FunctionInvokeResult> invokeFunction(
      String name, Map<String, dynamic> body,) async {
    _maybeThrow();
    functionCalls.add((name: name, body: body));
    return functionResults[name] ??
        const FunctionInvokeResult(data: <String, dynamic>{}, status: 200);
  }

  @override
  Future<String> createSignedUrl(
      String bucket, String path, int expiresInSeconds,) async {
    _maybeThrow();
    return 'https://example.invalid/$bucket/$path';
  }

  /// آخر رفع مسجَّل (bucket, path, bytes, contentType) — لفحص الإثباتات.
  ({String bucket, String path, List<int> bytes, String contentType})?
      lastUpload;

  @override
  Future<void> uploadBytes(
    String bucket,
    String path,
    List<int> bytes,
    String contentType, {
    bool upsert = false,
  }) async {
    _maybeThrow();
    final uploadError = uploadErrorToThrow;
    if (uploadError != null) throw uploadError;
    lastUpload =
        (bucket: bucket, path: path, bytes: bytes, contentType: contentType);
  }

  @override
  Future<void> removeStorageFiles(String bucket, List<String> paths) async {
    _maybeThrow();
  }
}

Map<String, dynamic> studentRow({String id = 's1', bool? paused}) => {
      'id': id,
      'teacher_id': 't1',
      'public_code': 'ST-$id',
      'name': 'طالب $id',
      'grade': 'الصف الأول',
      'school': null,
      if (paused != null) 'paused': paused,
      'phone': null,
      'guardian_name': null,
      'guardian_phone': null,
      'level_note': null,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };

void main() {
  group('StudentsRepository', () {
    test('list maps rows; missing paused defaults to false', () async {
      final fake = FakeSupabaseService();
      fake.tables['students'] = [
        studentRow(),
        studentRow(id: 's2', paused: true),
      ];
      final repo = StudentsRepositoryImpl(fake);
      final students = await repo.list('t1');
      expect(students, hasLength(2));
      expect(students.first.paused, isFalse);
      expect(students.last.paused, isTrue);
      expect(students.first.publicCode, 'ST-s1');
    });

    test('balances maps the student_balances view rows', () async {
      final fake = FakeSupabaseService();
      fake.tables['student_balances'] = [
        {'teacher_id': 't1', 'student_id': 's1', 'balance': -50},
        {'teacher_id': 't1', 'student_id': 's2', 'balance': 100.5},
      ];
      final repo = StudentsRepositoryImpl(fake);
      final balances = await repo.balances('t1');
      expect(balances, {'s1': -50.0, 's2': 100.5});
    });

    test('create never sends public_code (server trigger owns it)', () async {
      final fake = FakeSupabaseService();
      final repo = StudentsRepositoryImpl(fake);
      final created = await repo.create('t1', const StudentInput(name: 'جديد'));
      expect(created.publicCode, 'ST-1');
      expect(fake.inserts.single.values.containsKey('public_code'), isFalse);
      expect(fake.inserts.single.values['teacher_id'], 't1');
    });
  });

  group('GroupsRepository', () {
    test('billing_type maps db snake_case to enum and back', () async {
      final fake = FakeSupabaseService();
      fake.tables['groups'] = [
        {
          'id': 'g1',
          'teacher_id': 't1',
          'name': 'مجموعة',
          'billing_type': 'per_session_attended',
          'price': 100,
          'days': [6, 1],
          'start_time': '17:00',
          'duration_minutes': 90,
          'room': null,
          'capacity': null,
          'assistant_name': null,
          'links': <String>[],
          'archived_at': null,
          'created_at': '2026-01-01T00:00:00Z',
          'updated_at': '2026-01-01T00:00:00Z',
        },
      ];
      final repo = GroupsRepositoryImpl(fake);
      final groups = await repo.list('t1');
      expect(groups.single.billingType, BillingType.perSessionAttended);
      expect(groups.single.days, [6, 1]);
      expect(Group.billingToDb(BillingType.weeklyPackage), 'weekly_package');
    });
  });

  group('ScheduleRepository', () {
    test('sessionsInRange queries session_date range with formatted dates',
        () async {
      final fake = FakeSupabaseService();
      final repo = ScheduleRepositoryImpl(fake);
      await repo.sessionsInRange(
          't1', DateTime(2026, 11, 1), DateTime(2026, 11, 30),);
      expect(fake.lastRangeColumn, 'session_date');
      expect(fake.lastRangeFrom, '2026-11-01');
      expect(fake.lastRangeTo, '2026-11-30');
    });

    test('generateTeacherSessions calls the server RPC with p_teacher_id',
        () async {
      final fake = FakeSupabaseService();
      final repo = ScheduleRepositoryImpl(fake);
      await repo.generateTeacherSessions('t1');
      expect(fake.rpcCalls.single.name, 'generate_teacher_sessions');
      expect(fake.rpcCalls.single.params, {'p_teacher_id': 't1'});
    });
  });

  group('Error mapping (contracts §5)', () {
    test(
        'Postgrest 23505 → duplicate; 42501 → no permission; unknown → fallback',
        () {
      expect(
          mapSupabaseError(
                  const PostgrestException(message: 'x', code: '23505'),)
              .arbKey,
          'common_duplicate_entry',);
      expect(
          mapSupabaseError(
                  const PostgrestException(message: 'x', code: '42501'),)
              .arbKey,
          'common_no_permission',);
      expect(
          mapSupabaseError(const PostgrestException(
                  message: 'raw secret text', code: 'XX999',),)
              .arbKey,
          'common_unexpected_error',);
    });

    test('Auth invalid credentials maps to its key — never the raw message',
        () {
      final err =
          mapSupabaseError(const AuthException('Invalid login credentials'));
      expect(err.arbKey, 'auth_invalid_credentials');
      expect(err.kind, AppErrorKind.auth);
    });

    test('repository propagates AppError from the service', () async {
      final fake = FakeSupabaseService()
        ..errorToThrow = const AppError(
            kind: AppErrorKind.conflict, arbKey: 'common_duplicate_entry',);
      final repo = StudentsRepositoryImpl(fake);
      await expectLater(repo.list('t1'), throwsA(isA<AppError>()));
    });
  });

  group('LocalCache (Drift, in-memory)', () {
    test('put/get roundtrip keeps full row payload; replace clears stale rows',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final cache = LocalCache(db);
      await cache.putAll('student', 't1', [studentRow(), studentRow(id: 's2')]);
      var rows = await cache.getAll('student', 't1');
      expect(rows, hasLength(2));
      expect(rows.first['public_code'], 'ST-s1');

      await cache.replaceAll('student', 't1', [studentRow(id: 's9')]);
      rows = await cache.getAll('student', 't1');
      expect(rows, hasLength(1));
      expect(rows.single['id'], 's9');

      final other = await cache.getAll('student', 't2');
      expect(other, isEmpty);
    });
  });
}
