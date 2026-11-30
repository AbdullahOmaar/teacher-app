import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/teacher_repository_impl.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/auth/domain/workspace_selection.dart';

import 'auth_lock_test.dart' show MemoryStore;
import 'data_layer_test.dart' show FakeSupabaseService;

/// اختبارات F3-T11 — دلتا المراكز (§9-9 v3.4):
/// `pickActiveTeacher` النقي (سيناريو 46) + `pickManagedCentre`
/// النقي + حفظ التبديل آمنًا + حدث تغيير مساحة العمل + تكافؤ
/// الإنشاء + حالة «no-teacher» المصممة.
Teacher _teacher({
  required String id,
  String ownerUserId = 'user-1',
  DateTime? createdAt,
}) =>
    Teacher(
      id: id,
      ownerUserId: ownerUserId,
      displayName: 'سنتر $id',
      createdAt: createdAt ?? DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

TeacherMember _member({
  required String teacherId,
  MemberStatus status = MemberStatus.active,
  DateTime? createdAt,
}) =>
    TeacherMember(
      id: 'm-$teacherId',
      teacherId: teacherId,
      userId: 'user-1',
      role: MemberRole.assistant,
      permissions: const MemberPermissions(),
      status: status,
      createdAt: createdAt ?? DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Map<String, dynamic> _teacherRow({
  required String id,
  required String owner,
  String createdAt = '2026-01-01T00:00:00Z',
}) =>
    {
      'id': id,
      'owner_user_id': owner,
      'display_name': 'سنتر $id',
      'avatar_url': null,
      'phone': null,
      'handle': null,
      'created_at': createdAt,
      'updated_at': createdAt,
    };

Map<String, dynamic> _memberRow({
  required String teacherId,
  String status = 'active',
  String createdAt = '2026-01-01T00:00:00Z',
}) =>
    {
      'id': 'm-$teacherId',
      'teacher_id': teacherId,
      'user_id': 'user-1',
      'invited_email': null,
      'role': 'assistant',
      'permissions': const <String, dynamic>{},
      'status': status,
      'created_at': createdAt,
      'updated_at': createdAt,
    };

void main() {
  group('pickActiveTeacher — القاعدة الأربع', () {
    final owned = [_teacher(id: 'own', createdAt: DateTime(2026, 1, 2))];
    final host = _teacher(
      id: 'host',
      ownerUserId: 'other',
      createdAt: DateTime(2026, 1, 1),
    );
    final memberships = [_member(teacherId: 'host')];

    test('الاختيار المحفوظ الصالح يفوز (مملوك)', () {
      expect(
        pickActiveTeacher(
          owned: owned,
          memberTeachers: [host],
          memberships: memberships,
          userId: 'user-1',
          savedTeacherId: 'own',
        )!
            .id,
        'own',
      );
    });

    test('الاختيار المحفوظ الصالح يفوز (عضوية)', () {
      expect(
        pickActiveTeacher(
          owned: owned,
          memberTeachers: [host],
          memberships: memberships,
          userId: 'user-1',
          savedTeacherId: 'host',
        )!
            .id,
        'host',
      );
    });

    test('سيناريو 46: أول عضوية نشطة قبل السنتر المملوك', () {
      // مساعد له سنتر خاص فارغ يفتح على سنتر المالك افتراضيًا،
      // لا على سنتره الفارغ.
      expect(
        pickActiveTeacher(
          owned: owned,
          memberTeachers: [host],
          memberships: memberships,
          userId: 'user-1',
        )!
            .id,
        'host',
      );
    });

    test('اختيار محفوظ قديم ⇒ أول عضوية نشطة', () {
      expect(
        pickActiveTeacher(
          owned: owned,
          memberTeachers: [host],
          memberships: memberships,
          userId: 'user-1',
          savedTeacherId: 'gone',
        )!
            .id,
        'host',
      );
    });

    test('بلا عضويات ⇒ المملوك الأساسي (id == uid) ثم الأقدم', () {
      final primary = _teacher(id: 'user-1', createdAt: DateTime(2026, 2, 1));
      final older = _teacher(id: 'older', createdAt: DateTime(2026, 1, 1));
      expect(
        pickActiveTeacher(
          owned: [primary, older],
          memberTeachers: const [],
          memberships: const [],
          userId: 'user-1',
        )!
            .id,
        'user-1',
      );
      expect(
        pickActiveTeacher(
          owned: [older, _teacher(id: 'newer', createdAt: DateTime(2026, 3, 1))],
          memberTeachers: const [],
          memberships: const [],
          userId: 'user-1',
        )!
            .id,
        'older',
      );
    });

    test('بلا شيء ⇒ null', () {
      expect(
        pickActiveTeacher(
          owned: const [],
          memberTeachers: const [],
          memberships: const [],
          userId: 'user-1',
        ),
        isNull,
      );
    });

    test('عضوية بلا صف مدرّس مقروء (RLS) تُتخطى', () {
      expect(
        pickActiveTeacher(
          owned: owned,
          memberTeachers: const [],
          memberships: memberships,
          userId: 'user-1',
        )!
            .id,
        'own',
      );
    });

    test('عضوية غير نشطة تُتجاهل', () {
      expect(
        pickActiveTeacher(
          owned: owned,
          memberTeachers: [host],
          memberships: [_member(teacherId: 'host', status: MemberStatus.invited)],
          userId: 'user-1',
        )!
            .id,
        'own',
      );
    });
  });

  group('pickManagedCentre', () {
    final owned = [_teacher(id: 'user-1', createdAt: DateTime(2026, 1, 2))];
    final host = _teacher(
      id: 'host',
      ownerUserId: 'other',
      createdAt: DateTime(2026, 1, 1),
    );

    test('النشط المالك ⇒ هو المُدار', () {
      expect(
        pickManagedCentre(
          activeTeacher: owned.first,
          owned: owned,
          userId: 'user-1',
        )!
            .id,
        'user-1',
      );
    });

    test('النشط مساعد ⇒ المملوك الأساسي', () {
      expect(
        pickManagedCentre(
          activeTeacher: host,
          owned: owned,
          userId: 'user-1',
        )!
            .id,
        'user-1',
      );
    });

    test('بلا نشط وبلا مملوك ⇒ null', () {
      expect(
        pickManagedCentre(
          activeTeacher: null,
          owned: const [],
          userId: 'user-1',
        ),
        isNull,
      );
    });
  });

  group('TeacherRepositoryImpl — دلتا المراكز', () {
    FakeSupabaseService seeded({
      bool withMembership = true,
    }) {
      final service = FakeSupabaseService();
      // المملوك الأساسي معرّفه هو معرّف المستخدم نفسه (id == uid —
      // مخطط teachers: صف المدرّس معرّفه هو auth uid).
      service.tables['teachers'] = [
        _teacherRow(id: 'user-1', owner: 'user-1', createdAt: '2026-01-01T00:00:00Z'),
        _teacherRow(id: 'host', owner: 'other', createdAt: '2026-01-02T00:00:00Z'),
      ];
      service.tables['teacher_members'] = withMembership
          ? [_memberRow(teacherId: 'host', createdAt: '2026-01-03T00:00:00Z')]
          : <Map<String, dynamic>>[];
      return service;
    }

    test('سيناريو 46 عبر الريبو: العضوية أولًا رغم وجود سنتر مملوك', () async {
      final repo = TeacherRepositoryImpl(seeded());
      expect((await repo.currentWorkspace()).id, 'host');
    });

    test('بلا مساحات ⇒ حالة no-teacher المصممة (لا AppError.unknown)', () async {
      final service = FakeSupabaseService();
      service.tables['teachers'] = <Map<String, dynamic>>[];
      service.tables['teacher_members'] = <Map<String, dynamic>>[];
      final repo = TeacherRepositoryImpl(service);
      await expectLater(
        repo.currentWorkspace(),
        throwsA(
          isA<AppError>().having(
            (e) => e.kind,
            'kind',
            AppErrorKind.noTeacher,
          ),
        ),
      );
    });

    test('switchWorkspace يحفظ آمنًا + يبث الحدث + يُستعاد باردًا', () async {
      final service = seeded();
      final store = MemoryStore();
      final repo = TeacherRepositoryImpl(service, store: store);
      final firstEvent = repo.workspaceChanged.first;
      await repo.switchWorkspace('user-1');
      expect(await firstEvent, 'user-1');
      expect(await store.read('teacher-app-active-teacher'), 'user-1');
      // إقلاع بارد: نسخة جديدة من نفس المخزن تقرأ الاختيار.
      final cold = TeacherRepositoryImpl(service, store: store);
      expect((await cold.currentWorkspace()).id, 'user-1');
    });

    test('createAccountProfile ينشئ المدرّس + upsert صف teacher_settings', () async {
      final service = FakeSupabaseService();
      final repo = TeacherRepositoryImpl(service);
      await repo.createAccountProfile(displayName: 'سنتر جديد');
      expect(service.inserts, hasLength(2));
      expect(service.inserts[0].table, 'teachers');
      expect(service.inserts[0].values, {
        'owner_user_id': 'user-1',
        'display_name': 'سنتر جديد',
      });
      expect(service.inserts[1].table, 'teacher_settings');
      expect(service.inserts[1].values, {'teacher_id': 'new-id'});
    });

    test('managedCentre: مساعد نشط ⇒ المملوك الأساسي', () async {
      final repo = TeacherRepositoryImpl(seeded());
      expect((await repo.managedCentre())!.id, 'user-1');
    });

    test('managedCentre: مالك نشط ⇒ هو نفسه؛ وبلا مساحات ⇒ null', () async {
      final repo = TeacherRepositoryImpl(seeded(withMembership: false));
      expect((await repo.managedCentre())!.id, 'user-1');
      final emptyService = FakeSupabaseService();
      emptyService.tables['teachers'] = <Map<String, dynamic>>[];
      emptyService.tables['teacher_members'] = <Map<String, dynamic>>[];
      final emptyRepo = TeacherRepositoryImpl(emptyService);
      expect(await emptyRepo.managedCentre(), isNull);
    });
  });
}
