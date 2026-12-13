import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_repository_impl.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/analytics/data/analytics_repository_impl.dart';
import 'package:mister/features/atrisk/data/at_risk_repository_impl.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/notifications/data/notifications_repository_impl.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';
import 'package:mister/l10n/app_localizations.dart';

/// خدمة وهمية بمعنى PostgREST في الذاكرة (فلاتر قبل الحد/النطاق)
/// + نتائج RPC جاهزة + تسجيل الإدخالات — لاختبار التنفيذات
/// الحقيقية الأربعة (atRisk/activity/analytics/notifications).
class _FakeService implements SupabaseService {
  _FakeService({this.currentUserId = 'teacher-1'});

  @override
  String? currentUserId;

  final Map<String, List<Map<String, dynamic>>> tables = {};
  final Map<String, Map<String, dynamic>> rpcResults = {};
  final List<({String name, Map<String, dynamic> params})> rpcCalls = [];
  final List<({String table, Map<String, dynamic> values})> inserts = [];
  Object? errorToThrow;

  void _maybeThrow() {
    final e = errorToThrow;
    if (e != null) throw e;
  }

  Object? _valueOf(Map<String, dynamic> row, String column) {
    final dot = column.indexOf('.');
    if (dot < 0) return row[column];
    final nested = row[column.substring(0, dot)];
    if (nested is Map) return nested[column.substring(dot + 1)];
    return null;
  }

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
    bool cmp(
      Map<String, dynamic> row,
      Map<String, Object> bounds,
      bool Function(int) ok,
    ) =>
        bounds.entries.every((entry) {
          final value = _valueOf(row, entry.key)?.toString();
          return value != null &&
              ok(value.compareTo(entry.value.toString()));
        });
    var rows = (tables[table] ?? const <Map<String, dynamic>>[])
        .where(
          (row) => filters.entries
              .every((entry) => _valueOf(row, entry.key) == entry.value),
        )
        .where((row) => cmp(row, gteFilters, (c) => c >= 0))
        .where((row) => cmp(row, lteFilters, (c) => c <= 0))
        .where((row) => cmp(row, ltFilters, (c) => c < 0))
        .where((row) => notNullColumns.every((c) => _valueOf(row, c) != null))
        .where((row) {
          if (orIlikeTerm == null || orIlikeColumns.isEmpty) return true;
          final term = orIlikeTerm.toLowerCase();
          return orIlikeColumns.any(
            (c) =>
                _valueOf(row, c)?.toString().toLowerCase().contains(term) ??
                false,
          );
        })
        .toList();
    if (orderBy.isNotEmpty) {
      rows.sort((a, b) {
        for (final order in orderBy) {
          final av = _valueOf(a, order.column)?.toString() ?? '';
          final bv = _valueOf(b, order.column)?.toString() ?? '';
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

  @override
  Future<List<Map<String, dynamic>>> selectPaged(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int from,
    required int to,
  }) =>
      selectFiltered(
        table,
        columns: columns,
        filters: filters,
        orderBy: [(column: orderColumn, ascending: true)],
        rangeFrom: from,
        rangeTo: to,
      );

  @override
  Future<List<Map<String, dynamic>>> selectUnordered(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) =>
      selectFiltered(table, columns: columns, filters: filters);

  @override
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params, {dynamic Function(Object)? classifyError}) async {
    _maybeThrow();
    rpcCalls.add((name: name, params: params));
    return rpcResults[name];
  }

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    _maybeThrow();
    inserts.add((table: table, values: values));
    return {...values, 'id': 'new-id'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

AppLocalizations get _l10n => lookupAppLocalizations(const Locale('ar'));

Map<String, dynamic> _logRow({
  required String id,
  String teacherId = 'teacher-1',
  String? actorId = 'teacher-1',
  String actorRole = 'owner',
  String? actorName = 'المدرس',
  String eventType = 'payment_created',
  String? entityLabel,
  required String createdAt,
}) =>
    {
      'id': id,
      'teacher_id': teacherId,
      'actor_id': actorId,
      'actor_role': actorRole,
      'actor_name': actorName,
      'event_type': eventType,
      'entity_type': 'payment',
      'entity_id': 'e-$id',
      'entity_label': entityLabel,
      'details': <String, dynamic>{},
      'created_at': createdAt,
    };

void main() {
  group('ActivityRepositoryImpl — مرآة fetchActivityLog/Actors', () {
    test('فلاتر خادمية قبل الحد + بحث منظّف + مدى شامل', () async {
      final service = _FakeService()
        ..tables['activity_log'] = [
          // الأحدث لكن نوع مختلف — الحد بعد الترشيح لا قبله.
          _logRow(
            id: '1',
            eventType: 'invoice_created',
            entityLabel: 'أحمد',
            createdAt: '2026-12-10T10:00:00Z',
          ),
          _logRow(
            id: '2',
            entityLabel: 'أحمد محمد',
            createdAt: '2026-12-09T10:00:00Z',
          ),
          _logRow(
            id: '3',
            entityLabel: 'سارة',
            createdAt: '2026-12-08T10:00:00Z',
          ),
          // خارج المدى (قبل fromDate).
          _logRow(
            id: '4',
            entityLabel: 'أحمد قديم',
            createdAt: '2026-11-30T23:59:59Z',
          ),
          // آخر لحظة في toDate — داخل المدى الشامل.
          _logRow(
            id: '5',
            entityLabel: 'أحمد أخير',
            createdAt: '2026-12-10T23:59:59Z',
          ),
        ];
      final repo = ActivityRepositoryImpl(service, _l10n);
      final rows = await repo.list(
        'teacher-1',
        filters: const ActivityFilters(
          eventType: ActivityEventType.paymentCreated,
          fromDate: '2026-12-01',
          toDate: '2026-12-10',
          search: 'أحمد%',
          limit: 1,
        ),
      );
      expect(rows.map((r) => r.id), ['5']);
    });

    test('الفاعلون بلا تكرار والأحدث اسمًا + بديل «مستخدم»', () async {
      final service = _FakeService()
        ..tables['activity_log'] = [
          _logRow(id: '1', actorName: 'الاسم الجديد', createdAt: '2026-12-10T10:00:00Z'),
          _logRow(id: '2', actorName: 'الاسم القديم', createdAt: '2026-12-09T10:00:00Z'),
          _logRow(
            id: '3',
            actorId: 'assistant-1',
            actorRole: 'assistant',
            actorName: null,
            createdAt: '2026-12-08T10:00:00Z',
          ),
          _logRow(id: '4', actorId: null, createdAt: '2026-12-07T10:00:00Z'),
        ];
      final repo = ActivityRepositoryImpl(service, _l10n);
      final actors = await repo.actors('teacher-1');
      expect(actors.length, 2);
      expect(actors.first.name, 'الاسم الجديد');
      expect(actors.last.name, 'مستخدم');
      expect(actors.last.role, ActivityActorRole.assistant);
    });

    test('خطأ عام يتحول لمفتاح السجل والشبكة تبقى كما هي', () async {
      final service = _FakeService()..errorToThrow = AppError.unknown();
      final repo = ActivityRepositoryImpl(service, _l10n);
      await expectLater(
        repo.list('teacher-1'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'activity_page_load_error'),
        ),
      );
      service.errorToThrow = AppError.network();
      await expectLater(
        repo.actors('teacher-1'),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'common_network_error'),
        ),
      );
    });
  });

  group('اشتقاقات atRisk النقية — مرآة الويب', () {
    test('سلسلة الغياب تتخطى غير المُعلَّمة وتقف عند أول حضور', () {
      final base = DateTime(2026, 12, 1, 16);
      SessionMarkInput at(int day, String? mark) =>
          (at: base.add(Duration(days: day)), mark: mark);
      final result = absenceStreakOf([
        at(0, 'a'),
        at(1, 'p'),
        at(2, 'a'),
        at(3, null),
        at(4, 'a'),
        at(5, 'a'),
      ]);
      expect(result.streak, 3);
      expect(result.lastAbsenceAt, base.add(const Duration(days: 5)));
      expect(absenceStreakOf([at(0, 'p')]).streak, 0);
    });

    test('المتأخرات: امتداد ومبلغ وحدث — وتحت العتبة null', () {
      final derived = overdueDerivationOf(
        [
          (invoiceId: 'i1', periodMonth: '2026-10-01', balance: 300),
          (invoiceId: 'i2', periodMonth: '2026-11-01', balance: 200),
        ],
        {'i1': DateTime(2026, 10, 5), 'i2': DateTime(2026, 11, 20)},
        '2026-12-01',
      );
      expect(derived?.monthsSpan, 3);
      expect(derived?.amount, 500);
      // الأحدث: إنشاء i2 (20 نوفمبر) مقابل بداية ديسمبر لشهر نوفمبر.
      expect(derived?.eventAt, DateTime(2026, 12, 1));
      expect(
        overdueDerivationOf(
          [(invoiceId: 'i3', periodMonth: '2026-12-01', balance: 100)],
          const {},
          '2026-12-01',
        ),
        isNull,
      );
    });

    test('إخفاء المتابعة: أحدث من كل الأحداث أو مساوية لها', () {
      final event = DateTime(2026, 12, 5);
      expect(hiddenByFollowup([event], DateTime(2026, 12, 5)), isTrue);
      expect(hiddenByFollowup([event], DateTime(2026, 12, 4)), isFalse);
      expect(hiddenByFollowup([event], null), isFalse);
    });
  });

  group('AtRiskRepositoryImpl — حمولة home_payload', () {
    Map<String, dynamic> payload() => {
          'atrisk': {
            'students': [
              {
                'id': 's1',
                'name': 'أحمد',
                'public_code': 'ST-1',
                'phone': '01110000001',
                'guardian_name': null,
                'guardian_phone': null,
              },
              {
                'id': 's2',
                'name': 'سارة',
                'public_code': 'ST-2',
                'phone': null,
                'guardian_name': 'أم سارة',
                'guardian_phone': '01110000002',
              },
              {
                'id': 's3',
                'name': 'خالد',
                'public_code': 'ST-3',
                'phone': null,
                'guardian_name': null,
                'guardian_phone': null,
              },
            ],
            'groups': [
              {'id': 'g1', 'name': 'مجموعة أ'},
            ],
            'sessions': [
              for (var d = 1; d <= 4; d++)
                {
                  'id': 'sess$d',
                  'group_id': 'g1',
                  'session_date': '2026-12-0$d',
                  'start_time': '16:00:00',
                },
            ],
            'overdue_balances': [
              {
                'invoice_id': 'i1',
                'student_id': 's2',
                'period_month': '2026-10-01',
                'balance': 400,
              },
              {
                'invoice_id': 'i2',
                'student_id': 's1',
                'period_month': '2026-11-01',
                'balance': 150,
              },
            ],
            'enrollments': [
              {'student_id': 's1', 'group_id': 'g1'},
              {'student_id': 's3', 'group_id': 'g1'},
            ],
            'marks': [
              for (var d = 1; d <= 4; d++)
                {'session_id': 'sess$d', 'student_id': 's1', 'status': 'a'},
              for (var d = 1; d <= 4; d++)
                {'session_id': 'sess$d', 'student_id': 's3', 'status': 'a'},
            ],
            'invoice_created': [
              {'id': 'i1', 'created_at': '2026-10-03T10:00:00Z'},
              {'id': 'i2', 'created_at': '2026-11-03T10:00:00Z'},
            ],
            'followups': [
              // خالد تُوبع بعد آخر غياب — مخفي.
              {'student_id': 's3', 'followed_at': '2026-12-05T10:00:00'},
            ],
            'guardian_contacts': [
              {'student_id': 's1', 'name': 'أبو أحمد', 'phone': '01110000009'},
            ],
          },
        };

    test('مالك: سببان لأحمد أولًا، متأخرات سارة، خالد مخفي بالمتابعة',
        () async {
      final service = _FakeService()
        ..rpcResults['home_payload'] = payload();
      final repo = AtRiskRepositoryImpl(
        service,
        _l10n,
        now: () => DateTime(2026, 12, 10, 12),
      );
      final result = await repo.fetch('teacher-1');
      expect(service.rpcCalls.single.name, 'home_payload');
      expect(service.rpcCalls.single.params['p_today'], '2026-12-10');
      expect(result.map((s) => s.studentId), ['s1', 's2']);
      final ahmed = result.first;
      expect(ahmed.reasons.length, 2);
      expect(ahmed.reasons.first.kind, AtRiskReasonKind.absence);
      expect(ahmed.absenceStreak, 4);
      expect(ahmed.reasons.first.groupName, 'مجموعة أ');
      expect(ahmed.overdueAmount, 150);
      expect(ahmed.contactName, 'أبو أحمد');
      expect(result.last.overdueAmount, 400);
      expect(result.last.reasons.single.monthsSpan, 3);
    });

    test('مساعد: سبب المتأخرات لا يُشتق أصلًا', () async {
      final service = _FakeService(currentUserId: 'assistant-1')
        ..rpcResults['home_payload'] = payload();
      final repo = AtRiskRepositoryImpl(
        service,
        _l10n,
        now: () => DateTime(2026, 12, 10, 12),
      );
      final result = await repo.fetch('teacher-1');
      expect(result.map((s) => s.studentId), ['s1']);
      expect(result.single.reasons.single.kind, AtRiskReasonKind.absence);
    });

    test('تسجيل المتابعة إدخال صف بالفاعل من الجلسة', () async {
      final service = _FakeService();
      final repo = AtRiskRepositoryImpl(service, _l10n);
      await repo.markFollowedUp('teacher-1', 's1');
      expect(service.inserts.single.table, 'at_risk_followups');
      expect(service.inserts.single.values['followed_by'], 'teacher-1');
      expect(service.inserts.single.values['note'], isNull);
    });
  });

  group('AnalyticsRepositoryImpl — تجميع الويب', () {
    _FakeService seeded() {
      final service = _FakeService();
      service.tables['monthly_profit'] = [
        {'teacher_id': 'teacher-1', 'month': '2026-12-01', 'collected': 5000},
        {'teacher_id': 'teacher-1', 'month': '2026-11-01', 'collected': 4000},
        {'teacher_id': 'teacher-1', 'month': '2026-10-01', 'collected': 3000},
      ];
      service.tables['attendance'] = [
        {
          'teacher_id': 'teacher-1',
          'status': 'p',
          'student_id': 's1',
          'session_id': 'sess1',
          'sessions': {'session_date': '2026-12-02', 'group_id': 'g1'},
        },
        {
          'teacher_id': 'teacher-1',
          'status': 'a',
          'student_id': 's1',
          'session_id': 'sess2',
          'sessions': {'session_date': '2026-12-03', 'group_id': 'g1'},
        },
        {
          'teacher_id': 'teacher-1',
          'status': 'l',
          'student_id': 's2',
          'session_id': 'sess2',
          'sessions': {'session_date': '2026-12-03', 'group_id': 'g1'},
        },
        // بلا حالة — خارج الاستعلام أصلًا (not status null).
        {
          'teacher_id': 'teacher-1',
          'status': null,
          'student_id': 's2',
          'session_id': 'sess3',
          'sessions': {'session_date': '2026-12-04', 'group_id': 'g1'},
        },
        // خارج المدى.
        {
          'teacher_id': 'teacher-1',
          'status': 'a',
          'student_id': 's1',
          'session_id': 'sess0',
          'sessions': {'session_date': '2026-06-01', 'group_id': 'g1'},
        },
      ];
      service.tables['invoice_balances'] = [
        {
          'teacher_id': 'teacher-1',
          'invoice_id': 'i1',
          'period_month': '2026-11-01',
          'balance': 700,
          'group_id': 'g1',
        },
        {
          'teacher_id': 'teacher-1',
          'invoice_id': 'i2',
          'period_month': '2026-12-01',
          'balance': 300,
          'group_id': 'g2',
        },
        {
          'teacher_id': 'teacher-1',
          'invoice_id': 'i3',
          'period_month': '2026-12-01',
          'balance': 0,
          'group_id': 'g1',
        },
      ];
      service.tables['students'] = [
        {
          'teacher_id': 'teacher-1',
          'id': 's1',
          'name': 'أحمد',
          'created_at': '2026-10-05T10:00:00Z',
          'paused': false,
        },
        {
          'teacher_id': 'teacher-1',
          'id': 's2',
          'name': 'سارة',
          'created_at': '2026-12-01T10:00:00Z',
          'paused': true,
        },
      ];
      service.tables['groups'] = [
        {'teacher_id': 'teacher-1', 'id': 'g1', 'name': 'مجموعة أ'},
        {'teacher_id': 'teacher-1', 'id': 'g2', 'name': 'مجموعة ب'},
      ];
      return service;
    }

    test('ستة أشهر منتهية بـmonthStart بنسب ومتأخرات ورؤى صحيحة', () async {
      final repo = AnalyticsRepositoryImpl(seeded(), _l10n);
      final data = await repo.fetch('teacher-1', monthStart: '2026-12-01');
      expect(data.months.length, 6);
      expect(data.months.first.month, '2026-07-01');
      expect(data.months.last.month, '2026-12-01');
      expect(data.totalCollected, 12000);
      final december = data.months.last;
      expect(december.marked, 3);
      expect(december.attended, 2);
      expect(december.attendanceRate, 66.7);
      expect(december.overdue, 300);
      expect(december.newStudents, 1);
      expect(december.cumulativeStudents, 2);
      expect(data.months[3].attendanceRate, isNull);
      expect(data.currentOverdue, 1000);
      expect(data.activeStudents, 1);
      expect(data.hasAnyData, isTrue);
      expect(data.insights.topOverdueGroup?.name, 'مجموعة أ');
      expect(data.insights.mostAbsentStudent?.name, 'أحمد');
      expect(data.insights.mostAbsentGroup?.absences, 1);
    });

    test('مدرس جديد تمامًا: hasAnyData false ونسبة null', () async {
      final repo = AnalyticsRepositoryImpl(_FakeService(), _l10n);
      final data = await repo.fetch('teacher-1', monthStart: '2026-12-01');
      expect(data.hasAnyData, isFalse);
      expect(data.avgAttendance, isNull);
      expect(data.months.every((m) => m.collected == 0), isTrue);
    });

    test('تصفح الحضور فوق 1000 صف بلا اقتطاع', () async {
      final service = _FakeService();
      service.tables['attendance'] = [
        for (var i = 0; i < 1001; i++)
          {
            'teacher_id': 'teacher-1',
            'status': 'p',
            'student_id': 's${i.toString().padLeft(5, '0')}',
            'session_id': 'sess1',
            'sessions': {'session_date': '2026-12-02', 'group_id': 'g1'},
          },
      ];
      final repo = AnalyticsRepositoryImpl(service, _l10n);
      final data = await repo.fetch('teacher-1', monthStart: '2026-12-01');
      expect(data.months.last.marked, 1001);
      expect(data.months.last.attendanceRate, 100);
    });
  });

  group('NotificationsRepositoryImpl — حمولة alerts_payload', () {
    Map<String, dynamic> payload() => {
          'groups': [
            {'id': 'g1', 'name': 'مجموعة أ'},
            {'id': 'g2', 'name': 'مجموعة ب'},
          ],
          'today_sessions': [
            {
              'id': 'sess1',
              'group_id': 'g1',
              'session_date': '2026-12-10',
              'start_time': '16:00:00',
              'duration_minutes': 60,
              'status': 'scheduled',
              'group_name': 'مجموعة أ',
              'group_room': null,
              'group_created_at': '2026-09-01T10:00:00Z',
            },
            // قبل إنشاء مجموعتها — تُخفى.
            {
              'id': 'sess2',
              'group_id': 'g2',
              'session_date': '2026-12-10',
              'start_time': '18:00:00',
              'duration_minutes': 60,
              'status': 'scheduled',
              'group_name': 'مجموعة ب',
              'group_room': null,
              'group_created_at': '2026-12-11T10:00:00Z',
            },
          ],
          'group_active_counts': {'g1': 5, 'g2': 4},
          'today_marks': [
            {'session_id': 'sess1', 'student_id': 's1', 'status': 'p'},
            {'session_id': 'sess1', 'student_id': 's2', 'status': 'a'},
            {'session_id': 'sess1', 'student_id': 's3', 'status': null},
          ],
          'absence_counts': {'s1': 4, 's2': 3, 's9': 5},
          'contact_students': [
            {
              'id': 's1',
              'name': 'أحمد',
              'public_code': 'ST-1',
              'paused': false,
              'phone': '01110000001',
              'guardian_name': null,
              'guardian_phone': null,
            },
            {
              'id': 's2',
              'name': 'سارة',
              'public_code': 'ST-2',
              'paused': true,
              'phone': null,
              'guardian_name': null,
              'guardian_phone': null,
            },
            {
              'id': 's9',
              'name': 'خالد',
              'public_code': 'ST-9',
              'paused': false,
              'phone': null,
              'guardian_name': 'أبو خالد',
              'guardian_phone': '1110000009',
            },
          ],
          'guardian_contacts': [
            {'student_id': 's1', 'name': 'أبو أحمد', 'phone': '01110000008'},
          ],
          'prepaid_enrollments': [
            {
              'student_id': 's1',
              'group_id': 'g1',
              'prepaid_sessions': 8,
              'group_name': 'مجموعة أ',
              'student_name': 'أحمد',
              'student_public_code': 'ST-1',
              'student_phone': '01110000001',
              'student_guardian_name': null,
              'student_guardian_phone': null,
            },
            {
              'student_id': 's9',
              'group_id': 'g1',
              'prepaid_sessions': 8,
              'group_name': 'مجموعة أ',
              'student_name': 'خالد',
              'student_public_code': 'ST-9',
              'student_phone': null,
              'student_guardian_name': 'أبو خالد',
              'student_guardian_phone': '1110000009',
            },
          ],
          'prepaid_used_counts': [
            {'student_id': 's1', 'group_id': 'g1', 'n': 8},
            {'student_id': 's9', 'group_id': 'g1', 'n': 6},
          ],
          'scores': [
            {
              'student_id': 's1',
              'score': 8,
              'assessment_id': 'a1',
              'assessment_title': 'اختبار الوحدة',
              'assessment_max_score': 20,
              'assessment_group_id': 'g1',
            },
            {
              'student_id': 's9',
              'score': 18,
              'assessment_id': 'a1',
              'assessment_title': 'اختبار الوحدة',
              'assessment_max_score': 20,
              'assessment_group_id': 'g1',
            },
          ],
          'student_balances': [
            {'student_id': 's1', 'balance': 1500},
            {'student_id': 's2', 'balance': 900},
          ],
          'invoice_balances_due': [
            {
              'invoice_id': 'i2',
              'student_id': 's1',
              'group_id': 'g1',
              'period_month': '2026-12-01',
              'total': 1000,
              'paid': 0,
              'balance': 1000,
            },
            {
              'invoice_id': 'i1',
              'student_id': 's1',
              'group_id': 'g1',
              'period_month': '2026-11-01',
              'total': 500,
              'paid': 0,
              'balance': 500,
            },
          ],
          'proof_count': 2,
          'last_export_at': null,
        };

    test('مالك: الأقسام السبعة بالترتيب القانوني ونصوص الويب', () async {
      final service = _FakeService()
        ..rpcResults['alerts_payload'] = payload();
      final repo = NotificationsRepositoryImpl(
        service,
        _l10n,
        now: () => DateTime(2026, 12, 10, 12),
      );
      final alerts = await repo.alerts('teacher-1');
      expect(service.rpcCalls.single.params['p_today'], '2026-12-10');
      expect(
        alerts.map((a) => a.kind),
        [
          AlertKind.att,
          AlertKind.absence,
          AlertKind.absence,
          AlertKind.prepaid,
          AlertKind.prepaid,
          AlertKind.fin,
          AlertKind.grade,
          AlertKind.proof,
          AlertKind.backup,
        ],
      );
      // att: 5 نشطين − 2 مُعلَّمين = 3؛ حصة ما قبل الإنشاء مخفية.
      expect(alerts[0].text, 'مجموعة أ: 3 طالب لسه متسجلش حضورهم');
      expect(alerts[0].to, '/attendance?session=sess1');
      // absence: الأعلى أولًا (خالد 5 ثم أحمد 4) والموقوفة سارة خارجة.
      expect(alerts[1].studentId, 's9');
      expect(alerts[2].studentId, 's1');
      expect(alerts[2].waUrl, startsWith('https://wa.me/201110000008?text='));
      // prepaid: أحمد نفدت فرديًا، خالد باقٍ 2/8 في ملخّص المجموعة.
      expect(alerts[3].studentId, 's1');
      expect(alerts[4].prepaidMembers.single.studentId, 's9');
      expect(alerts[4].prepaidMembers.single.left, 2);
      // رقم خالد بالجزء الوطني وحده — يُسبق بكود الدولة (MR-D82).
      expect(
        alerts[4].prepaidMembers.single.waUrl,
        startsWith('https://wa.me/201110000009?text='),
      );
      // fin: تجميع آلاف وفواتير مرتبة بالأقدم وأقدمها في التفصيل.
      expect(alerts[5].text, 'أحمد عليه 1,500 ج');
      expect(alerts[5].invoices.map((i) => i.invoiceId), ['i1', 'i2']);
      expect(alerts[5].detail, contains('2 فاتورة'));
      // grade: منخفض واحد 8/20 = 40% ونص بلا كسور زائدة.
      expect(alerts[6].lowStudents.single.pct, 40);
      expect(alerts[6].detail, 'أحمد: 8 من 20');
      expect(alerts[7].text, contains('2 إثبات'));
      expect(alerts[8].silent, isTrue);
    });

    test('مساعد: لا fin ولا proof ولا backup', () async {
      final service = _FakeService(currentUserId: 'assistant-1')
        ..rpcResults['alerts_payload'] = payload();
      final repo = NotificationsRepositoryImpl(
        service,
        _l10n,
        now: () => DateTime(2026, 12, 10, 12),
      );
      final alerts = await repo.alerts('teacher-1');
      expect(
        alerts.where(
          (a) =>
              a.kind == AlertKind.fin ||
              a.kind == AlertKind.proof ||
              a.kind == AlertKind.backup,
        ),
        isEmpty,
      );
    });

    test('نسخة احتياطية حديثة: لا تنبيه backup', () async {
      final p = payload()..['last_export_at'] = '2026-12-01T10:00:00Z';
      final service = _FakeService()..rpcResults['alerts_payload'] = p;
      final repo = NotificationsRepositoryImpl(
        service,
        _l10n,
        now: () => DateTime(2026, 12, 10, 12),
      );
      final alerts = await repo.alerts('teacher-1');
      expect(alerts.where((a) => a.kind == AlertKind.backup), isEmpty);
    });

    test('تاريخ القاهرة صيفًا وشتاءً ومناطق الباقة', () {
      // شتاء UTC+2: 22:30 UTC = 00:30 اليوم التالي بالقاهرة.
      expect(cairoDateStr(DateTime.utc(2026, 1, 15, 22, 30)), '2026-01-16');
      // صيف UTC+3: 21:30 UTC = 00:30 اليوم التالي.
      expect(cairoDateStr(DateTime.utc(2026, 7, 15, 21, 30)), '2026-07-16');
      expect(cairoDateStr(DateTime.utc(2026, 7, 15, 20, 30)), '2026-07-15');
      expect(prepaidLeft(8, 10), 0);
      expect(prepaidZone(0, 8), PrepaidZone.urgent);
      expect(prepaidZone(2, 8), PrepaidZone.follow);
      expect(prepaidZone(3, 8), isNull);
    });
  });

  group('مساعدات مشتركة', () {
    test('waLink للجزء الوطني وحده وfmtScore بلا .0', () {
      expect(buildWaLink('1110000009'), 'https://wa.me/201110000009');
      expect(buildWaLink('01110000009'), 'https://wa.me/201110000009');
      expect(fmtScore(20), '20');
      expect(fmtScore(8.5), '8.5');
      expect(fmtScore(8.333), '8.33');
    });
  });

  group('حقن المزودات', () {
    test('المزودات الأربعة تبني التنفيذات الحقيقية افتراضيًا', () {
      final container = ProviderContainer(
        overrides: [
          supabaseServiceProvider.overrideWithValue(_FakeService()),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(atRiskRepositoryProvider),
        isA<AtRiskRepositoryImpl>(),
      );
      expect(
        container.read(activityRepositoryProvider),
        isA<ActivityRepositoryImpl>(),
      );
      expect(
        container.read(analyticsRepositoryProvider),
        isA<AnalyticsRepositoryImpl>(),
      );
      expect(
        container.read(notificationsRepositoryProvider),
        isA<NotificationsRepositoryImpl>(),
      );
    });
  });
}
