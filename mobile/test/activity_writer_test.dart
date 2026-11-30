// اختبارات F3-T10 — كاتب سجل النشاط (عقود v3.6 §9-8).
//
// مرآة `logActivity` في الويب (`activity/api.ts:84`): الفاعل من
// الجلسة (دور مالك إن كان معرّف المستخدم = معرّف المدرّس)، والاسم
// من `teachers.display_name` وإلا بريد الجلسة؛ نار-وانسى لا يرمي
// أبدًا؛ بلا جلسة ⇒ لا كتابة.
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';

import 'assistant_test_fakes.dart';
import 'data_layer_test.dart';

void main() {
  test('يكتب صف activity_log بالفاعل المالك والاسم من teachers', () async {
    final service = FakeSupabaseService();
    service.tables['teachers'] = [
      {'id': 'owner-uid', 'display_name': 'أستاذ تجريبي'},
    ];
    final gateway = FakeAuthGateway(
      currentUserId: 'owner-uid',
      currentUserEmail: 'owner@example.com',
    );
    final writer = ActivityWriterImpl(service, gateway);

    // الدور مالك فقط عندما معرّف المستخدم = معرّف المدرّس نفسه
    // (عقد `_resolveActor` — `uid == teacherId`).
    await writer.logActivity(
      'owner-uid',
      const ActivityEvent(
        type: ActivityEventType.memberInvited,
        entityType: 'member',
        entityId: 'm1',
        entityLabel: 'a@ex.com',
        details: {'invited_via': 'email'},
      ),
    );

    final insert = service.inserts.single;
    expect(insert.table, 'activity_log');
    expect(insert.values['teacher_id'], 'owner-uid');
    expect(insert.values['actor_id'], 'owner-uid');
    expect(insert.values['actor_role'], 'owner');
    expect(insert.values['actor_name'], 'أستاذ تجريبي');
    expect(insert.values['event_type'], 'member_invited');
    expect(insert.values['entity_type'], 'member');
    expect(insert.values['entity_id'], 'm1');
    expect(insert.values['entity_label'], 'a@ex.com');
    expect(insert.values['details'], {'invited_via': 'email'});
  });

  test('دور مساعد عندما معرّف المستخدم ≠ معرّف المدرّس', () async {
    final service = FakeSupabaseService();
    final gateway = FakeAuthGateway(
      currentUserId: 'assistant-uid',
      currentUserEmail: 'asst@example.com',
    );
    final writer = ActivityWriterImpl(service, gateway);

    await writer.logActivity(
      'teacher-1',
      const ActivityEvent(
        type: ActivityEventType.memberRemoved,
        entityType: 'member',
        entityId: 'm1',
      ),
    );

    expect(service.inserts.single.values['actor_role'], 'assistant');
    // بلا صف teachers ⇒ الاسم من بريد الجلسة.
    expect(service.inserts.single.values['actor_name'], 'asst@example.com');
  });

  test('لا يرمي أبدًا عندما تفشل الكتابة', () async {
    final service = FakeSupabaseService();
    service.errorToThrow = AppError.network();
    final writer = ActivityWriterImpl(
      service,
      FakeAuthGateway(currentUserId: 'owner-uid'),
    );

    await writer.logActivity(
      'teacher-1',
      const ActivityEvent(
        type: ActivityEventType.memberSuspended,
        entityType: 'member',
        entityId: 'm1',
      ),
    );
    expect(service.inserts, isEmpty);
  });

  test('بلا جلسة ⇒ لا كتابة إطلاقًا', () async {
    final service = FakeSupabaseService();
    final writer = ActivityWriterImpl(
      service,
      FakeAuthGateway(currentUserId: null),
    );

    await writer.logActivity(
      'teacher-1',
      const ActivityEvent(
        type: ActivityEventType.memberInvited,
        entityType: 'member',
        entityId: 'm1',
      ),
    );
    expect(service.inserts, isEmpty);
  });
}
