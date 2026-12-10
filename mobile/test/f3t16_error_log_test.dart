import 'package:mister/core/error/app_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/features/error_log/data/client_error_reporter.dart';
import 'package:mister/features/error_log/data/error_log_repository.dart';
import 'package:mister/features/error_log/domain/error_report.dart';

/// خدمة وهمية مركّزة: `rpc` بسجلّ + `selectDesc` بصفوف مضبوطة.
class StubErrorService implements SupabaseService {
  @override
  String? get currentUserId => 'user-1';

  final List<({String name, Map<String, dynamic> params})> rpcCalls = [];
  List<Map<String, dynamic>> descRows = const [];
  Object? errorToThrow;

  @override
  Future<Map<String, dynamic>?> rpc(
    String name,
    Map<String, dynamic> params, {
    AppError? Function(Object error)? classifyError,
  }) async {
    rpcCalls.add((name: name, params: params));
    final e = errorToThrow;
    if (e != null) throw e;
    return null;
  }

  @override
  Future<List<Map<String, dynamic>>> selectDesc(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String orderColumn,
    required int limit,
  }) async {
    final e = errorToThrow;
    if (e != null) throw e;
    return descRows.take(limit).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} غير مستخدمة هنا');
}

/// F3-T16 — سجل أخطاء الإنتاج (عقود v3.10 §9-12 و): تجريد
/// الحمولة + بوابة التكرار + المُرسِل الذي لا يرمي أبدًا +
/// تجميع الأيام + قارئ «مش مفعّل».
void main() {
  group('sanitizeErrorText', () {
    test('يجرّد البريد والروابط والتوكنات ويقصّ الطول', () {
      final out = sanitizeErrorText(
        'فشل عند user@example.com عبر https://x.dev/a?b=1 '
        'بمفتاح abcdefghijklmnopqrstuvwxyz0123456789',
        2000,
      );
      expect(out.contains('user@example.com'), isFalse);
      expect(out.contains('[email]'), isTrue);
      expect(out.contains('https://'), isFalse);
      expect(out.contains('[url]'), isTrue);
      expect(out.contains('[token]'), isTrue);
      final capped = sanitizeErrorText('كلمة أخرى ثالثة ' * 500, 100);
      expect(capped.length, 100);
    });
  });

  group('DedupeGate', () {
    test('نفس المفتاح مرة واحدة داخل النافذة، ثم يُسمح', () {
      final gate = DedupeGate(windowMs: 30000, maxPerSession: 50);
      expect(gate.allow('k', 0), isTrue);
      expect(gate.allow('k', 1000), isFalse);
      expect(gate.allow('other', 1000), isTrue);
      expect(gate.allow('k', 30000), isTrue);
    });

    test('حدّ الجلسة يوقف الكل', () {
      final gate = DedupeGate(windowMs: 0, maxPerSession: 2);
      expect(gate.allow('a', 0), isTrue);
      expect(gate.allow('b', 1), isTrue);
      expect(gate.allow('c', 2), isFalse);
    });
  });

  group('SupabaseClientErrorReporter', () {
    test('قبل السياق يُرسل بمدرّس خالٍ (عقد الويب)، وبعده بالسياق', () async {
      final stub = StubErrorService();
      final reporter = SupabaseClientErrorReporter(
        stub,
        nowMs: () => 1000,
        routeResolver: () => '/students',
      );
      reporter.report(ErrorReportKind.unhandled, Exception('سرّي a@b.co'));
      await Future<void>.delayed(Duration.zero);
      expect(stub.rpcCalls.length, 1);
      expect(stub.rpcCalls.single.params['p_teacher_id'], isNull);

      reporter.setTeacherContext('teacher-1');
      reporter.report(ErrorReportKind.render, Exception('عطل a@b.co'));
      await Future<void>.delayed(Duration.zero);
      expect(stub.rpcCalls.length, 2);
      final call = stub.rpcCalls.last;
      expect(call.name, 'report_client_error');
      expect(call.params['p_teacher_id'], 'teacher-1');
      expect(call.params['p_kind'], 'render');
      expect(call.params['p_message'], contains('[email]'));
      expect(call.params['p_route'], '/students');
      expect(call.params['p_app_version'], isNotEmpty);
    });

    test('فشل الخادم يسقط البلاغ بصمت — لا يرمي أبدًا', () async {
      final stub = StubErrorService()..errorToThrow = Exception('down');
      final reporter = SupabaseClientErrorReporter(stub, nowMs: () => 5);
      reporter.setTeacherContext('teacher-1');
      reporter.report(ErrorReportKind.rejection, Exception('x'));
      await Future<void>.delayed(Duration.zero);
      // الوصول هنا بلا استثناء = النجاح.
    });
  });

  group('bucketErrorDays', () {
    test('يجمع آخر ٧ أيام تنازليًا بعدّ اليوم', () {
      final today = DateTime(2026, 11, 28, 18, 30);
      ErrorLogEntry at(int dayOffset, String msg) => ErrorLogEntry(
            createdAt: DateTime(2026, 11, 28 - dayOffset, 10),
            kind: ErrorReportKind.unhandled,
            message: msg,
          );
      final buckets = bucketErrorDays(
        [at(0, 'a'), at(0, 'b'), at(2, 'c'), at(9, 'خارج النافذة')],
        today,
      );
      expect(buckets.length, 7);
      // ترتيب زمني تصاعدي كما الويب: اليوم هو الأخير.
      expect(buckets.first.date, '2026-11-22');
      expect(buckets.last.date, '2026-11-28');
      expect(buckets.last.count, 2);
      expect(buckets[4].count, 1);
      expect(buckets.fold<int>(0, (s, b) => s + b.count), 3);
    });
  });

  group('ErrorLogRepositoryImpl', () {
    test('صفوف الخادم ⇒ لقطة بيانات بعدّ اليوم والتنبيه', () async {
      final now = DateTime(2026, 11, 28, 18, 30);
      final stub = StubErrorService()
        ..descRows = [
          for (var i = 0; i < 10; i++)
            {
              'created_at': '2026-11-28T10:00:00',
              'kind': 'unhandled',
              'message': 'عطل $i',
            },
          {
            'created_at': '2026-11-27T10:00:00',
            'kind': 'render',
            'message': 'أمس',
          },
        ];
      final repo = ErrorLogRepositoryImpl(stub, now: () => now);
      final snap = await repo.last7Days('teacher-1');
      expect(snap, isA<ErrorLogData>());
      final data = snap as ErrorLogData;
      expect(data.todayCount, 10);
      expect(data.alerting, isTrue);
      expect(data.latestMessage, 'عطل 0');
    });

    test('فشل القراءة (0053 غائبة) ⇒ لقطة «مش مفعّل» مصممة', () async {
      final stub = StubErrorService()..errorToThrow = Exception('missing');
      final repo = ErrorLogRepositoryImpl(stub);
      final snap = await repo.last7Days('teacher-1');
      expect(snap, isA<ErrorLogNotActive>());
    });
  });
}
