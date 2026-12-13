// اختبارات F3-T10 — إدارة الفريق (عقود v3.6 §9-8).
//
// يغطي: `TeamRepositoryImpl` مرآة الويب حرفيًا (دعوة بالمعرّف/البريد،
// إلغاء الدعوة المعلّقة، الصلاحيات، الإيقاف/إعادة التفعيل، الحذف،
// الحدود) + `FakeTeamRepository` + المساعدات النقية.
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/plan/data/plan_repository_impl.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/data/team_repository_impl.dart';
import 'package:mister/features/team/domain/models/team.dart';

import 'data_layer_test.dart';

const _teacherId = 't1';

Map<String, dynamic> _memberRow({
  String id = 'm1',
  String teacherId = _teacherId,
  String? userId = 'user-2',
  String? invitedEmail,
  String status = 'active',
}) {
  return {
    'id': id,
    'teacher_id': teacherId,
    'user_id': userId,
    'invited_email': invitedEmail,
    'role': 'assistant',
    'permissions': MemberPermissions.defaults.toJson(),
    'status': status,
    'created_at': '2026-11-20T10:00:00Z',
    'updated_at': '2026-11-20T10:00:00Z',
  };
}

/// كاتب نشاط يدوّن متزامنًا (بلا انتظار) — لأن الريبو يستدعيه
/// عبر `unawaited`، فيصل الحدث قبل رجوع الدالة نفسها.
class _RecordingActivityWriter implements ActivityWriter {
  final List<({String teacherId, ActivityEvent event})> logged = [];

  @override
  Future<void> logActivity(String teacherId, ActivityEvent event) async {
    logged.add((teacherId: teacherId, event: event));
  }
}

class _CheckFailingService extends FakeSupabaseService {
  @override
  Future<T?> rpcScalar<T>(
    String name,
    Map<String, dynamic> params, {
    AppError? Function(String? message)? classifyError,
  }) async {
    throw AppError.network();
  }
}

class _InsertFailingService extends FakeSupabaseService {
  _InsertFailingService(this.code);

  final String code;

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    throw AppError.fromPostgresCode(code);
  }
}

class _UpdateFailingService extends FakeSupabaseService {
  _UpdateFailingService(this.code);

  final String code;

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
  }) async {
    throw AppError.fromPostgresCode(code);
  }
}

class _RecordingDeletesService extends FakeSupabaseService {
  final List<({String table, Map<String, Object> filters})> deleteRowCalls =
      [];

  @override
  Future<void> deleteRow(
    String table, {
    required Map<String, Object> filters,
  }) async {
    deleteRowCalls.add((table: table, filters: filters));
  }
}

/// حمولة `effective_entitlements` — `teacher_id` + `limits`
/// مطلوبان في `EffectiveEntitlements.tryParse`؛ و`PlanLimits`
/// يقرأ الحد باسم `max_team_members`.
Map<String, dynamic> _entitlementsJson({int? maxTeamMembers}) {
  return {
    'teacher_id': _teacherId,
    'limits': {'max_team_members': maxTeamMembers},
  };
}

TeamRepositoryImpl _impl(
  FakeSupabaseService service, {
  _RecordingActivityWriter? writer,
}) {
  return TeamRepositoryImpl(
    service,
    PlanRepositoryImpl(service),
    writer ?? _RecordingActivityWriter(),
  );
}

void main() {
  group('TeamLimits.resolve — مرآة teamLimits.ts', () {
    test('حدّ null ⇒ atLimit false', () {
      final limits = TeamLimits.resolve(used: 3, maxTeamMembers: null);
      expect(limits.used, 3);
      expect(limits.limit, isNull);
      expect(limits.atLimit, isFalse);
    });

    test('used >= limit ⇒ atLimit true', () {
      expect(
        TeamLimits.resolve(used: 5, maxTeamMembers: 5).atLimit,
        isTrue,
      );
      expect(
        TeamLimits.resolve(used: 6, maxTeamMembers: 5).atLimit,
        isTrue,
      );
      expect(
        TeamLimits.resolve(used: 4, maxTeamMembers: 5).atLimit,
        isFalse,
      );
    });
  });

  group('InviteInput والمساعدات النقية', () {
    test('byId يملأ userId فقط، وbyEmail يملأ email فقط', () {
      final byId = InviteInput.byId(
        userId: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
        permissions: MemberPermissions.defaults,
      );
      expect(byId.userId, isNotNull);
      expect(byId.email, isNull);
      expect(byId.isById, isTrue);

      final byEmail = InviteInput.byEmail(
        email: 'New@Example.com',
        permissions: MemberPermissions.defaults,
      );
      expect(byEmail.email, 'New@Example.com');
      expect(byEmail.userId, isNull);
      expect(byEmail.isById, isFalse);
    });

    test('normalizeInviteEmail — قصّ + صغير', () {
      expect(
        normalizeInviteEmail('  New@Example.COM '),
        'new@example.com',
      );
    });

    test('inviteEmailRe — مرآة INVITE_EMAIL_RE', () {
      expect(inviteEmailRe.hasMatch('a@b.co'), isTrue);
      expect(inviteEmailRe.hasMatch('a@b'), isFalse);
      expect(inviteEmailRe.hasMatch('a b@c.co'), isFalse);
      expect(inviteEmailRe.hasMatch('@b.co'), isFalse);
    });

    test('uuidRe — مرآة UUID_RE', () {
      expect(
        uuidRe.hasMatch('aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'),
        isTrue,
      );
      expect(
        uuidRe.hasMatch('AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE'),
        isTrue,
      );
      expect(uuidRe.hasMatch('not-a-uuid'), isFalse);
      expect(uuidRe.hasMatch('aaaaaaaa-bbbb-cccc-dddd'), isFalse);
    });

    test('shortId — أول 8 … آخر 4', () {
      expect(shortId('aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'), 'aaaaaaaa…eeee');
      expect(shortId('abc'), 'abc');
    });
  });

  group('TeamRepositoryImpl — الأعضاء والحدود', () {
    test('members يرجع الصفوف الممزّقة', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [
        _memberRow(id: 'm1', userId: 'user-2'),
        _memberRow(id: 'm2', userId: null, invitedEmail: 'p@ex.com', status: 'invited'),
      ];
      final repo = _impl(service);

      final members = await repo.members(_teacherId);
      expect(members.map((m) => m.id), ['m1', 'm2']);
      expect(members.first.role, MemberRole.assistant);
      expect(members.last.status, MemberStatus.invited);
    });

    test('limits — used يعدّ كل الصفوف (فعّال+معلّق+موقوف)', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [
        _memberRow(id: 'm1', status: 'active'),
        _memberRow(id: 'm2', userId: null, invitedEmail: 'p@ex.com', status: 'invited'),
        _memberRow(id: 'm3', userId: 'user-9', status: 'suspended'),
      ];
      service.rpcResults['effective_entitlements'] = _entitlementsJson(maxTeamMembers: 1);
      final repo = _impl(service);

      final limits = await repo.limits(_teacherId);
      expect(limits?.used, 3);
      expect(limits?.limit, 1);
      expect(limits?.atLimit, isTrue);
    });

    test('limits — استحقاقات null ⇒ null (إخفاء السطر)', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [_memberRow()];
      // بلا rpcResults ⇒ effective_entitlements يرجع null ⇒
      // myEntitlements يرجع null.
      final repo = _impl(service);

      expect(await repo.limits(_teacherId), isNull);
    });

    test('limits — حدّ null ⇒ atLimit false', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [_memberRow()];
      service.rpcResults['effective_entitlements'] = _entitlementsJson(maxTeamMembers: null);
      final repo = _impl(service);

      final limits = await repo.limits(_teacherId);
      expect(limits?.used, 1);
      expect(limits?.limit, isNull);
      expect(limits?.atLimit, isFalse);
    });
  });

  group('TeamRepositoryImpl — الدعوة بالمعرّف', () {
    const uuid = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

    test('نجاح: فحص الحساب + إدراج + حدث member_invited', () async {
      final service = FakeSupabaseService();
      service.scalarResult = true;
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      // `invite` ترجع void — النتيجة تُقرأ من الإدراج المسجَّل.
      await repo.invite(
        _teacherId,
        InviteInput.byId(userId: uuid, permissions: MemberPermissions.defaults),
      );

      final insert = service.inserts.single;
      expect(insert.table, 'teacher_members');
      expect(insert.values['user_id'], uuid);
      expect(insert.values['role'], 'assistant');
      expect(insert.values['status'], 'active');
      expect((insert.values['permissions'] as Map<String, dynamic>)['can_view_money'], isFalse);

      final event = writer.logged.single;
      expect(event.teacherId, _teacherId);
      expect(event.event.type, ActivityEventType.memberInvited);
      expect(event.event.entityType, 'teacher_member');
      expect(event.event.entityId, 'new-id');
      expect(event.event.entityLabel, uuid);
      expect(event.event.details, {'invited_via': 'user_id', 'member_user_id': uuid});
    });

    test('الحساب غير موجود ⇒ auth_auth_api_assistant_id_not_found', () async {
      final service = FakeSupabaseService();
      service.scalarResult = false;
      final repo = _impl(service);

      await expectLater(
        repo.invite(_teacherId, InviteInput.byId(userId: uuid, permissions: MemberPermissions.defaults)),
        throwsA(
          predicate<AppError>(
            (e) => e.arbKey == 'auth_auth_api_assistant_id_not_found',
          ),
        ),
      );
      expect(service.inserts, isEmpty);
    });

    test('فشل الفحص (شبكة) ⇒ يكمل — 23503 هو الضمان', () async {
      final service = _CheckFailingService();
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.invite(
        _teacherId,
        InviteInput.byId(userId: uuid, permissions: MemberPermissions.defaults),
      );
      expect(service.inserts.single.values['user_id'], uuid);
      expect(writer.logged, hasLength(1));
    });

    test('23505 عند الإدراج ⇒ already-added، و23503 ⇒ id-not-found', () async {
      for (final (code, key) in [
        ('23505', 'auth_auth_api_assistant_already_added'),
        ('23503', 'auth_auth_api_assistant_id_not_found'),
      ]) {
        final service = _InsertFailingService(code);
        service.scalarResult = true;
        final repo = _impl(service);

        await expectLater(
          repo.invite(
            _teacherId,
            InviteInput.byId(userId: uuid, permissions: MemberPermissions.defaults),
          ),
          throwsA(predicate<AppError>((e) => e.arbKey == key)),
        );
      }
    });
  });

  group('TeamRepositoryImpl — الدعوة بالبريد', () {
    test('نجاح: تطبيع البريد + إدراج معلّقة + حدث email', () async {
      final service = FakeSupabaseService();
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.invite(
        _teacherId,
        InviteInput.byEmail(email: '  New@Example.COM ', permissions: MemberPermissions.defaults),
      );

      final insert = service.inserts.single;
      expect(insert.values['user_id'], isNull);
      expect(insert.values['invited_email'], 'new@example.com');
      expect(insert.values['status'], 'invited');

      final event = writer.logged.single;
      expect(event.event.type, ActivityEventType.memberInvited);
      expect(event.event.details, {
        'invited_via': 'email',
        'invited_email': 'new@example.com',
      });
      expect(event.event.entityLabel, 'new@example.com');
    });

    test('صيغة بريد خاطئة ⇒ invite_email_invalid قبل أي استعلام', () async {
      final service = FakeSupabaseService();
      final repo = _impl(service);

      await expectLater(
        repo.invite(
          _teacherId,
          InviteInput.byEmail(email: 'not-an-email', permissions: MemberPermissions.defaults),
        ),
        throwsA(
          predicate<AppError>(
            (e) => e.arbKey == 'auth_auth_api_invite_email_invalid',
          ),
        ),
      );
      expect(service.inserts, isEmpty);
    });

    test('بريد لعضو حالي ⇒ already-member؛ ولمعلّقة ⇒ pending-long', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [
        _memberRow(id: 'm1', userId: 'user-2', invitedEmail: 'member@ex.com'),
        _memberRow(
          id: 'm2',
          userId: null,
          invitedEmail: 'pending@ex.com',
          status: 'invited',
        ),
      ];
      final repo = _impl(service);

      await expectLater(
        repo.invite(
          _teacherId,
          InviteInput.byEmail(email: 'member@ex.com', permissions: MemberPermissions.defaults),
        ),
        throwsA(
          predicate<AppError>(
            (e) => e.arbKey == 'auth_auth_api_assistant_already_member',
          ),
        ),
      );
      await expectLater(
        repo.invite(
          _teacherId,
          InviteInput.byEmail(email: 'pending@ex.com', permissions: MemberPermissions.defaults),
        ),
        throwsA(
          predicate<AppError>(
            (e) => e.arbKey == 'auth_auth_api_invite_pending_long',
          ),
        ),
      );
    });

    test('23505 عند الإدراج ⇒ pending-short', () async {
      final service = _InsertFailingService('23505');
      final repo = _impl(service);

      await expectLater(
        repo.invite(
          _teacherId,
          InviteInput.byEmail(email: 'fresh@ex.com', permissions: MemberPermissions.defaults),
        ),
        throwsA(
          predicate<AppError>(
            (e) => e.arbKey == 'auth_auth_api_invite_pending_short',
          ),
        ),
      );
    });
  });

  group('TeamRepositoryImpl — الإلغاء والصلاحيات والإيقاف والحذف', () {
    test('cancelInvite يحذف المعلّقة بشرط user_id null ويسجّل الحدث', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [
        _memberRow(id: 'm1', userId: null, invitedEmail: 'p@ex.com', status: 'invited'),
        _memberRow(id: 'm2', userId: 'user-2'),
      ];
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.cancelInvite(_teacherId, 'm1');

      expect(service.nullDeletes.single.table, 'teacher_members');
      expect(service.nullDeletes.single.nullColumn, 'user_id');
      expect(service.nullDeletes.single.filters['id'], 'm1');
      expect(service.tables['teacher_members']!.map((r) => r['id']), ['m2']);

      final event = writer.logged.single;
      expect(event.event.type, ActivityEventType.memberInviteCancelled);
      expect(event.event.entityLabel, 'p@ex.com');
      expect(event.event.details, {'invited_email': 'p@ex.com'});
    });

    test('cancelInvite لا يمسّ عضوًا مدّعاة — والحدث يُسجَّل كما الويب', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [
        _memberRow(id: 'm1', userId: 'user-2'),
      ];
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.cancelInvite(_teacherId, 'm1');
      // الحذف بشرط user_id null لا يطال الصف المدّعاة.
      expect(service.tables['teacher_members'], hasLength(1));
      // التنفيذ لا يفحص عدد الصفوف (مرآة الويب) فيسجّل الحدث؛
      // والتسمية من `invited_email` وحده (null للمدّعاة —
      // مرآة `beforeRow?.invited_email ?? null` في الويب).
      expect(writer.logged.single.event.type, ActivityEventType.memberInviteCancelled);
      expect(writer.logged.single.event.entityLabel, isNull);
      expect(writer.logged.single.event.details, isEmpty);
    });

    test('setPermissions يحدّث الصلاحيات ويسجّل الحدث بالتفاصيل', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [_memberRow(id: 'm1')];
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      final perms = MemberPermissions.defaults.copyWith(canManageStudents: false);
      await repo.setPermissions(_teacherId, 'm1', perms);

      final update = service.updates.single;
      expect((update.values['permissions'] as Map<String, dynamic>)['can_manage_students'], isFalse);
      expect((update.values['permissions'] as Map<String, dynamic>)['can_view_money'], isFalse);
      expect(update.filters['id'], 'm1');

      final event = writer.logged.single;
      expect(event.event.type, ActivityEventType.memberPermissionsUpdated);
      expect(event.event.details['permissions'], perms.toJson());
    });

    test('setSuspended — إيقاف بحارس status=active + حدث', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [_memberRow(id: 'm1', status: 'active')];
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.setSuspended(_teacherId, 'm1', true);

      final update = service.updates.single;
      expect(update.values['status'], 'suspended');
      expect(update.filters['status'], 'active');
      expect(writer.logged.single.event.type, ActivityEventType.memberSuspended);
    });

    test('setSuspended — إعادة تفعيل بحارس status=suspended + حدث', () async {
      final service = FakeSupabaseService();
      service.tables['teacher_members'] = [_memberRow(id: 'm1', status: 'suspended')];
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.setSuspended(_teacherId, 'm1', false);

      expect(service.updates.single.values['status'], 'active');
      expect(service.updates.single.filters['status'], 'suspended');
      expect(writer.logged.single.event.type, ActivityEventType.memberReactivated);
    });

    test('setSuspended — 0 صف (PGRST116) ⇒ يكمل ويسجّل الحدث كما الويب', () async {
      final service = _UpdateFailingService('PGRST116');
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.setSuspended(_teacherId, 'm1', true);
      expect(writer.logged.single.event.type, ActivityEventType.memberSuspended);
    });

    test('remove يحذف أي صف ويسجّل الحدث بالتسمية', () async {
      final service = _RecordingDeletesService();
      service.tables['teacher_members'] = [_memberRow(id: 'm1', userId: 'user-2')];
      final writer = _RecordingActivityWriter();
      final repo = _impl(service, writer: writer);

      await repo.remove(_teacherId, 'm1');

      expect(service.deleteRowCalls.single.table, 'teacher_members');
      expect(service.deleteRowCalls.single.filters['id'], 'm1');

      final event = writer.logged.single;
      expect(event.event.type, ActivityEventType.memberRemoved);
      expect(event.event.entityLabel, 'user-2');
      expect(event.event.details, {'member_user_id': 'user-2'});
    });
  });

  group('FakeTeamRepository', () {
    test('بذرة حتمية: عضو + معلّقة، وحدود 2 من 5', () async {
      final fake = FakeTeamRepository();
      final members = await fake.members('any');
      expect(members, hasLength(2));
      expect(members.first.status, MemberStatus.active);
      expect(members.last.status, MemberStatus.invited);

      final limits = await fake.limits('any');
      expect(limits?.used, 2);
      expect(limits?.limit, 5);
      expect(limits?.atLimit, isFalse);
    });

    test('entitlementsMissing ⇒ limits null', () async {
      final fake = FakeTeamRepository(entitlementsMissing: true);
      expect(await fake.limits('any'), isNull);
    });

    test('invite/cancel/suspend/remove تتحرّك في الذاكرة', () async {
      final fake = FakeTeamRepository();

      await fake.invite(
        'any',
        InviteInput.byId(userId: 'bbbbbbbb-cccc-dddd-eeee-ffffffffffff', permissions: MemberPermissions.defaults),
      );
      final afterInvite = await fake.members('any');
      expect(afterInvite.length, 3);
      expect(afterInvite.last.status, MemberStatus.active);
      expect(
        afterInvite.last.userId,
        'bbbbbbbb-cccc-dddd-eeee-ffffffffffff',
      );

      await fake.cancelInvite('any', 'm-pending-1');
      final afterCancel = await fake.members('any');
      expect(afterCancel.length, 2);
      expect(afterCancel.any((m) => m.id == 'm-pending-1'), isFalse);

      await fake.setSuspended('any', 'm-active-1', true);
      expect(
        (await fake.members('any')).firstWhere((m) => m.id == 'm-active-1').status,
        MemberStatus.suspended,
      );

      await fake.remove('any', 'm-active-1');
      expect((await fake.members('any')).length, 1);
    });

    test('empty ⇒ بلا صفوف', () async {
      final fake = FakeTeamRepository.empty();
      expect(await fake.members('any'), isEmpty);
      expect((await fake.limits('any'))?.used, 0);
    });
  });
}
