import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/grades/data/grades_repository_impl.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/homework/data/homework_repository_impl.dart';
import 'package:mister/features/homework/domain/models/homework.dart';

/// خدمة وهمية مسجّلة: جداول في الذاكرة + سجل نداءات للفحص —
/// تتحقق الاختبارات من الاستعلامات والكتابات كما يرسلها التنفيذان
/// الحقيقيان (مرآة homework/api.ts وgrades/api.ts في الويب).
class RecordingService implements SupabaseService {
  @override
  String? get currentUserId => 'user-1';

  final Map<String, List<Map<String, dynamic>>> tables = {};
  final List<String> calls = [];
  final List<Map<String, dynamic>> upsertedRows = [];
  String? lastUpsertConflict;
  final List<({String table, Map<String, Object> filters})> deletes = [];

  bool _matches(Map<String, dynamic> row, Map<String, Object> filters) =>
      filters.entries.every((e) => row[e.key] == e.value);

  List<Map<String, dynamic>> _filtered(
    String table,
    Map<String, Object> filters,
  ) =>
      (tables[table] ?? const [])
          .where((row) => _matches(row, filters))
          .toList();

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async {
    calls.add('select:$table:$columns:$filters');
    return _filtered(table, filters);
  }

  @override
  Future<List<Map<String, dynamic>>> selectIn(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  }) async {
    calls.add('selectIn:$table:$columns:$inColumn:$inValues');
    return _filtered(table, filters)
        .where((row) => inValues.contains(row[inColumn]))
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> selectOrdered(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required List<({String column, bool ascending})> order,
    int? limit,
  }) async {
    calls.add('selectOrdered:$table:$columns:$order:$limit');
    final rows = _filtered(table, filters);
    rows.sort((a, b) {
      for (final o in order) {
        final cmp = (a[o.column]?.toString() ?? '')
            .compareTo(b[o.column]?.toString() ?? '');
        if (cmp != 0) return o.ascending ? cmp : -cmp;
      }
      return 0;
    });
    return limit == null ? rows : rows.take(limit).toList();
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {
    calls.add('upsertRow:$table');
    upsertedRows.add(values);
    lastUpsertConflict = onConflict;
  }

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    required String onConflict,
  }) async {
    calls.add('upsertRows:$table:${rows.length}');
    upsertedRows.addAll(rows);
    lastUpsertConflict = onConflict;
  }

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    calls.add('insertRow:$table');
    return {
      ...values,
      'id': 'new-id',
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
  }) async {
    calls.add('updateRow:$table:$filters');
    return {
      ...values,
      'id': filters['id'],
      'teacher_id': filters['teacher_id'],
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-02T00:00:00Z',
    };
  }

  @override
  Future<void> deleteRow(
    String table, {
    required Map<String, Object> filters,
  }) async {
    calls.add('deleteRow:$table');
    deletes.add((table: table, filters: filters));
    tables[table]?.removeWhere((row) => _matches(row, filters));
  }

  @override
  Future<void> deleteIn(
    String table, {
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  }) async {
    calls.add('deleteIn:$table:$inColumn:$inValues');
    tables[table]?.removeWhere(
      (row) => _matches(row, filters) && inValues.contains(row[inColumn]),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

Map<String, dynamic> sessionRow(String id, String date, String time) => {
      'id': id,
      'teacher_id': 't1',
      'group_id': 'g1',
      'session_date': date,
      'start_time': time,
      'duration_minutes': 90,
      'kind': 'regular',
      'status': 'scheduled',
      'origin_session_id': null,
      'note': null,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };

Map<String, dynamic> assessmentRow(
  String id, {
  String date = '2026-11-20',
  Object max = 20,
  String? groupName = 'مجموعة أ',
}) =>
    {
      'id': id,
      'teacher_id': 't1',
      'group_id': 'g1',
      'title': 'امتحان $id',
      'type': 'exam',
      'assess_date': date,
      'max_score': max,
      'pass_score': 10,
      'created_at': '2026-11-01T00:00:00Z',
      'updated_at': '2026-11-01T00:00:00Z',
      'groups': groupName == null ? null : {'name': groupName},
    };

void main() {
  group('HomeworkRepositoryImpl — مرآة homework/api.ts', () {
    test('groupSessions: ترتيب مركّب تنازلي بحد 24 وأعمدة الويب', () async {
      final service = RecordingService();
      service.tables['sessions'] = [
        sessionRow('s-old', '2026-11-01', '18:00:00'),
        sessionRow('s-am', '2026-11-28', '10:00:00'),
        sessionRow('s-pm', '2026-11-28', '16:00:00'),
        {...sessionRow('s-other', '2026-11-29', '16:00:00'), 'group_id': 'g2'},
      ];
      final repo = HomeworkRepositoryImpl(service);
      final sessions = await repo.groupSessions('t1', 'g1');
      expect(sessions.map((s) => s.id), ['s-pm', 's-am', 's-old']);
      expect(service.calls.single, contains('selectOrdered:sessions'));
      expect(service.calls.single, contains('origin_session_id'));
      expect(service.calls.single, endsWith(':24'));
    });

    test('marks: فارغة بلا استعلام، وغيرها selectIn واحد', () async {
      final service = RecordingService();
      final repo = HomeworkRepositoryImpl(service);
      expect(await repo.marks('t1', const []), isEmpty);
      expect(service.calls, isEmpty);

      service.tables['attendance'] = [
        {
          'teacher_id': 't1',
          'session_id': 's1',
          'student_id': 'st1',
          'status': 'p',
          'homework_done': true,
        },
        {
          'teacher_id': 't1',
          'session_id': 's9',
          'student_id': 'st2',
          'status': 'a',
          'homework_done': false,
        },
      ];
      final marks = await repo.marks('t1', ['s1', 's2']);
      expect(marks, hasLength(1));
      expect(marks.single.status, AttendanceStatus.present);
      expect(
          service.calls.single,
          'selectIn:attendance:session_id, student_id, status, '
          'homework_done:session_id:[s1, s2]');
    });

    test('saveMark يحفظ الحالة والنجمة ويبدّل الواجب فقط', () async {
      final service = RecordingService();
      service.tables['attendance'] = [
        {
          'teacher_id': 't1',
          'session_id': 's1',
          'student_id': 'st1',
          'status': 'l',
          'homework_done': false,
          'starred': true,
        },
      ];
      final repo = HomeworkRepositoryImpl(service);
      await repo.saveMark(
        't1',
        const HomeworkMarkInput(
          sessionId: 's1',
          studentId: 'st1',
          homeworkDone: true,
        ),
      );
      expect(service.upsertedRows.single, {
        'teacher_id': 't1',
        'session_id': 's1',
        'student_id': 'st1',
        'status': 'l',
        'homework_done': true,
        'starred': true,
      });
      expect(service.lastUpsertConflict, 'session_id,student_id');
      expect(service.deletes, isEmpty);
    });

    test('saveMark: قيمة فارغة تمامًا تحذف الصف، وبلا صف لا كتابة', () async {
      final service = RecordingService();
      service.tables['attendance'] = [
        {
          'teacher_id': 't1',
          'session_id': 's1',
          'student_id': 'st1',
          'status': null,
          'homework_done': true,
          'starred': false,
        },
      ];
      final repo = HomeworkRepositoryImpl(service);
      await repo.saveMark(
        't1',
        const HomeworkMarkInput(
          sessionId: 's1',
          studentId: 'st1',
          homeworkDone: false,
        ),
      );
      expect(service.deletes.single.table, 'attendance');
      expect(service.upsertedRows, isEmpty);

      // طالب بلا صف وواجب غير مسلّم: لا صف يُنشأ ولا حذف.
      await repo.saveMark(
        't1',
        const HomeworkMarkInput(
          sessionId: 's1',
          studentId: 'st2',
          homeworkDone: false,
        ),
      );
      expect(service.deletes, hasLength(1));
      expect(service.upsertedRows, isEmpty);

      // طالب بلا صف سلّم: يُنشأ صف بحالة فارغة كما في الويب.
      await repo.saveMark(
        't1',
        const HomeworkMarkInput(
          sessionId: 's1',
          studentId: 'st2',
          homeworkDone: true,
        ),
      );
      expect(service.upsertedRows.single['status'], isNull);
      expect(service.upsertedRows.single['homework_done'], isTrue);
    });

    test('summarize: الحاضرون فقط أساس العدّ', () {
      final repo = HomeworkRepositoryImpl(RecordingService());
      HomeworkMark mark(AttendanceStatus? status, bool done) => HomeworkMark(
            sessionId: 's1',
            studentId: 'x',
            status: status,
            homeworkDone: done,
          );
      final summary = repo.summarize([
        mark(AttendanceStatus.present, true),
        mark(AttendanceStatus.late, false),
        mark(AttendanceStatus.makeup, true),
        mark(AttendanceStatus.absent, true),
        mark(null, true),
      ]);
      expect(summary.attended, 3);
      expect(summary.submitted, 2);
      expect(summary.pending, 1);
      expect(summary.rate, 67);
      expect(repo.summarize(const []).rate, isNull);
    });
  });

  group('GradesRepositoryImpl — مرآة grades/api.ts', () {
    test('list: إحصاءات الدرجات والأسئلة واسم المجموعة كالويب', () async {
      final service = RecordingService();
      service.tables['assessments'] = [
        assessmentRow('a1', date: '2026-11-20'),
        assessmentRow('a2', date: '2026-11-25', groupName: null),
      ];
      service.tables['scores'] = [
        {'teacher_id': 't1', 'assessment_id': 'a1', 'score': 10},
        {'teacher_id': 't1', 'assessment_id': 'a1', 'score': '20'},
      ];
      service.tables['assessment_questions'] = [
        {'teacher_id': 't1', 'assessment_id': 'a1'},
        {'teacher_id': 't1', 'assessment_id': 'a1'},
        {'teacher_id': 't1', 'assessment_id': 'a2'},
      ];
      final repo = GradesRepositoryImpl(service);
      final items = await repo.list('t1');
      expect(items.map((a) => a.id), ['a2', 'a1']);
      expect(items[0].groupName, '—');
      expect(items[0].scoredCount, 0);
      expect(items[0].avgPct, isNull);
      expect(items[0].questionsCount, 1);
      expect(items[1].scoredCount, 2);
      expect(items[1].avgPct, 75);
      expect(items[1].questionsCount, 2);
    });

    test('list فارغة: بلا استعلامات إحصاء', () async {
      final service = RecordingService();
      final repo = GradesRepositoryImpl(service);
      expect(await repo.list('t1'), isEmpty);
      expect(service.calls, hasLength(1));
    });

    test('get: غير موجود حالة مصممة، والدرجات تُطبَّع أرقامًا', () async {
      final service = RecordingService();
      final repo = GradesRepositoryImpl(service);
      await expectLater(
        repo.get('t1', 'nope'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'grades_detail_not_found_title',
          ),
        ),
      );

      service.tables['assessments'] = [assessmentRow('a1', max: '20.00')];
      service.tables['scores'] = [
        {
          'teacher_id': 't1',
          'assessment_id': 'a1',
          'student_id': 'st1',
          'score': '18.50',
          'source': 'online_exam',
          'exam_attempt_id': 'att1',
          'created_at': '2026-11-21T00:00:00Z',
          'updated_at': '2026-11-21T00:00:00Z',
        },
      ];
      final detail = await repo.get('t1', 'a1');
      expect(detail.assessment.maxScore, 20);
      expect(detail.groupName, 'مجموعة أ');
      expect(detail.scores.single.score, 18.5);
      expect(detail.scores.single.source, ScoreSource.onlineExam);
    });

    test('create/update: حراس التحقق قبل أي كتابة', () async {
      final service = RecordingService();
      final repo = GradesRepositoryImpl(service);
      AssessmentInput input({double max = 20, double pass = 10}) =>
          AssessmentInput(
            groupId: 'g1',
            title: 'امتحان',
            type: AssessmentType.exam,
            assessDate: '2026-11-20',
            maxScore: max,
            passScore: pass,
          );

      Future<String> keyOf(Future<dynamic> future) async {
        try {
          await future;
          return 'no-throw';
        } on AppError catch (e) {
          return e.arbKey;
        }
      }

      expect(
        await keyOf(repo.create('t1', input(max: 0))),
        'grades_max_score_invalid',
      );
      expect(
        await keyOf(repo.create('t1', input(max: 10001))),
        'grades_max_score_too_large',
      );
      expect(
        await keyOf(repo.create('t1', input(pass: -1))),
        'grades_pass_score_invalid',
      );
      expect(
        await keyOf(repo.create('t1', input(pass: 30))),
        'grades_pass_above_max',
      );
      expect(service.calls.where((c) => c.startsWith('insertRow')), isEmpty);

      final created = await repo.create('t1', input());
      expect(created.id, 'new-id');
      expect(created.maxScore, 20);
    });

    test('update: خفض النهائية تحت أعلى درجة محفوظة مرفوض (MR-D81)', () async {
      final service = RecordingService();
      service.tables['scores'] = [
        {'teacher_id': 't1', 'assessment_id': 'a1', 'score': 18},
        {'teacher_id': 't1', 'assessment_id': 'a1', 'score': 12},
      ];
      final repo = GradesRepositoryImpl(service);
      const input = AssessmentInput(
        groupId: 'g1',
        title: 'امتحان',
        type: AssessmentType.exam,
        assessDate: '2026-11-20',
        maxScore: 15,
        passScore: 7,
      );
      await expectLater(
        repo.update('t1', 'a1', input),
        throwsA(
          isA<AppError>()
              .having(
                (e) => e.arbKey,
                'arbKey',
                'grades_max_below_recorded_score',
              )
              .having((e) => e.params, 'params', {'max': '15', 'top': '18'}),
        ),
      );
      expect(service.calls.where((c) => c.startsWith('updateRow')), isEmpty);

      final updated = await repo.update(
        't1',
        'a1',
        const AssessmentInput(
          groupId: 'g1',
          title: 'امتحان',
          type: AssessmentType.exam,
          assessDate: '2026-11-20',
          maxScore: 20,
          passScore: 10,
        ),
      );
      expect(updated.id, 'a1');
      expect(
        service.calls.where((c) => c.startsWith('updateRow')),
        hasLength(1),
      );
    });

    test('saveScores: فوق النهائية يُرفض قبل أي كتابة', () async {
      final service = RecordingService();
      service.tables['assessments'] = [assessmentRow('a1')];
      final repo = GradesRepositoryImpl(service);
      await expectLater(
        repo.saveScores('t1', 'a1', const [
          ScoreEntry(studentId: 'st1', score: 25),
        ]),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'grades_score_above_max')
              .having((e) => e.params, 'params', {'max': '20'}),
        ),
      );
      expect(service.upsertedRows, isEmpty);
      expect(service.calls.where((c) => c.startsWith('deleteIn')), isEmpty);
    });

    test('saveScores: رفع جماعي واحد + حذف جماعي واحد كالويب', () async {
      final service = RecordingService();
      service.tables['assessments'] = [assessmentRow('a1')];
      final repo = GradesRepositoryImpl(service);
      await repo.saveScores('t1', 'a1', const [
        ScoreEntry(studentId: 'st1', score: 18),
        ScoreEntry(studentId: 'st2', score: null),
        ScoreEntry(studentId: 'st3', score: 0),
      ]);
      expect(
        service.calls.where((c) => c.startsWith('upsertRows')),
        ['upsertRows:scores:2'],
      );
      expect(service.lastUpsertConflict, 'assessment_id,student_id');
      expect(service.upsertedRows.first, {
        'teacher_id': 't1',
        'assessment_id': 'a1',
        'student_id': 'st1',
        'score': 18.0,
        'source': 'manual',
        'exam_attempt_id': null,
      });
      expect(
        service.calls.where((c) => c.startsWith('deleteIn')),
        ['deleteIn:scores:student_id:[st2]'],
      );
    });

    test('delete: بفلترَي المدرس والتقييم', () async {
      final service = RecordingService();
      final repo = GradesRepositoryImpl(service);
      await repo.delete('t1', 'a1');
      expect(service.deletes.single.table, 'assessments');
      expect(service.deletes.single.filters, {'teacher_id': 't1', 'id': 'a1'});
    });
  });

  test('الحقن: المزودان يبنيان التنفيذين الحقيقيين افتراضيًا', () {
    final container = ProviderContainer(
      overrides: [
        supabaseServiceProvider.overrideWithValue(RecordingService()),
      ],
    );
    addTearDown(container.dispose);
    expect(
      container.read(homeworkRepositoryProvider),
      isA<HomeworkRepositoryImpl>(),
    );
    expect(
      container.read(gradesRepositoryProvider),
      isA<GradesRepositoryImpl>(),
    );
  });
}
