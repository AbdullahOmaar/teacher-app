import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/teacher_repository_impl.dart';

/// اختبارات انحدار D132-أ — إقلاع متوازٍ (مرآة إصلاح الويب
/// `6dd0727` في `useCurrentTeacher.ts`): ادّعاء الدعوات وقراءة
/// المملوكة وقراءة العضويات تنطلق معًا في حلّ الهوية؛ فشل الادّعاء
/// غير قاتل ويُعاد عند الحلّ التالي؛ `claimed > 0` يعيد قراءة
/// العضويات مرة واحدة؛ والجلسة المستعادة (بلا دخول صريح) تمرّ
/// بالمسار نفسه. صفوف مدرّسي العضويات وحدها تنتظر لأنها معتمدة.

Map<String, dynamic> _teacherRow(String id, String owner) => {
      'id': id,
      'owner_user_id': owner,
      'display_name': 'سنتر $id',
      'avatar_url': null,
      'phone': null,
      'handle': null,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };

Map<String, dynamic> _memberRow(String teacherId) => {
      'id': 'm-$teacherId',
      'teacher_id': teacherId,
      'user_id': 'user-1',
      'invited_email': null,
      'role': 'assistant',
      'permissions': const <String, dynamic>{},
      'status': 'active',
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    };

/// خدمة وهمية تسجّل ترتيب بدء كل عملية وتتحكم في تأخيرها/بوابتها.
class _StartupFakeService implements SupabaseService {
  /// ترتيب بدء العمليات: claim / owned / members / memberTeachers.
  final List<String> started = [];
  int claimCalls = 0;
  int membersReads = 0;
  Object? claimError;
  int claimedResult = 0;
  Duration delay = Duration.zero;

  /// إن وُجدت، كل عملية تنتظرها قبل الرد (لإثبات التوازي).
  Completer<void>? gate;

  /// صفوف العضويات بحسب رقم القراءة (1-based).
  List<Map<String, dynamic>> Function(int read)? membersRowsFor;

  Future<void> _wait() async {
    final g = gate;
    if (g != null) await g.future;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
  }

  @override
  String? get currentUserId => 'user-1';

  @override
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params, {dynamic Function(Object)? classifyError}) async {
    started.add('claim');
    claimCalls++;
    await _wait();
    final e = claimError;
    if (e != null) throw e;
    return {
      'claimed': claimedResult,
      'skipped_duplicates': 0,
      'teacher_ids': const <String>[],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> select(String table,
      {required String columns,
      required Map<String, Object> filters,}) async {
    if (table == 'teachers') {
      started.add('owned');
      await _wait();
      return [_teacherRow('user-1', 'user-1')];
    }
    started.add('members');
    membersReads++;
    final read = membersReads;
    await _wait();
    return membersRowsFor?.call(read) ?? const [];
  }

  @override
  Future<List<Map<String, dynamic>>> selectIn(String table,
      {required String columns,
      required Map<String, Object> filters,
      required String inColumn,
      required List<Object> inValues,}) async {
    started.add('memberTeachers');
    await _wait();
    return [
      for (final id in inValues) _teacherRow(id as String, 'other'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

void main() {
  group('D132-أ — إقلاع متوازٍ في حلّ الهوية', () {
    test('الادّعاء والمملوكة والعضويات تبدأ كلها قبل اكتمال أي منها',
        () async {
      final service = _StartupFakeService()..gate = Completer<void>();
      final repo = TeacherRepositoryImpl(service);

      final future = repo.currentWorkspace();
      // دورات أحداث كافية لانطلاق العمليات الثلاث دون إكمال أي منها.
      await pumpEventQueue();
      expect(service.started, containsAll(['claim', 'owned', 'members']));
      expect(service.started, hasLength(3));

      service.gate!.complete();
      final workspace = await future;
      expect(workspace.id, 'user-1');
    });

    test('قياس: ثلاث جولات 120ms متوازية تنتهي في أقل من جولتين متسلسلتين',
        () async {
      final service = _StartupFakeService()
        ..delay = const Duration(milliseconds: 120);
      final repo = TeacherRepositoryImpl(service);

      final watch = Stopwatch()..start();
      await repo.currentWorkspace();
      watch.stop();
      // التسلسل القديم: ادّعاء ← مملوكة ← عضويات = ‏360ms على الأقل.
      expect(watch.elapsedMilliseconds, lessThan(240));
    });

    test('الجلسة المستعادة تمرّ بالمسار: حلّ بلا دخول صريح يدّعي مرة واحدة',
        () async {
      final service = _StartupFakeService();
      final repo = TeacherRepositoryImpl(service);

      await repo.currentWorkspace();
      expect(service.claimCalls, 1);
      // مرة واحدة لكل uid — الحلّ الثاني لا يعيد الادّعاء.
      await repo.currentWorkspace();
      expect(service.claimCalls, 1);
    });

    test('فشل الادّعاء غير قاتل ويُعاد عند الحلّ التالي', () async {
      final service = _StartupFakeService()
        ..claimError =
            const AppError(kind: AppErrorKind.network, arbKey: 'common_network_error');
      final repo = TeacherRepositoryImpl(service);

      final workspace = await repo.currentWorkspace();
      expect(workspace.id, 'user-1');
      expect(service.claimCalls, 1);

      service.claimError = null;
      await repo.currentWorkspace();
      expect(service.claimCalls, 2);

      // نجح الآن — لا محاولة ثالثة.
      await repo.currentWorkspace();
      expect(service.claimCalls, 2);
    });

    test('claimed > 0 يعيد قراءة العضويات مرة واحدة وتظهر العضوية الجديدة',
        () async {
      final service = _StartupFakeService()
        ..claimedResult = 1
        ..membersRowsFor =
            (read) => read == 1 ? const [] : [_memberRow('host')];
      final repo = TeacherRepositoryImpl(service);

      final workspaces = await repo.listWorkspaces();
      expect(service.membersReads, 2);
      expect(workspaces.map((t) => t.id), containsAll(['user-1', 'host']));
    });

    test('claimed = 0 لا يعيد قراءة العضويات', () async {
      final service = _StartupFakeService()
        ..membersRowsFor = (read) => [_memberRow('host')];
      final repo = TeacherRepositoryImpl(service);

      final workspaces = await repo.listWorkspaces();
      expect(service.membersReads, 1);
      expect(workspaces.map((t) => t.id), containsAll(['user-1', 'host']));
      // صفوف مدرّسي العضويات معتمدة — تبدأ بعد الثلاثة المتوازية.
      expect(service.started.last, 'memberTeachers');
    });
  });
}
