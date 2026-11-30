import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/platform_admin/data/device_info_gateway.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository_impl.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

/// مخزن مفاتيح في الذاكرة.
class _MemoryKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async {
    _map[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _map.remove(key);
  }
}

/// بوابة جهاز وهمية — أندرويد افتراضيًا.
class _FakeDeviceInfo implements DeviceInfoGateway {
  _FakeDeviceInfo({
    this.os = DeviceOs.android,
    this.throwError = false,
  });

  final DeviceOs os;
  final bool throwError;

  @override
  Future<DeviceInfoData> info() async {
    if (throwError) throw StateError('no device info');
    return (model: 'Pixel 8', osVersion: '14', os: os);
  }
}

PlatformAdminRepositoryImpl _repo(
  FakeSupabaseService fake, {
  DeviceInfoGateway? deviceInfo,
  http.Client? httpClient,
  SecureKeyValueStore? store,
}) =>
    PlatformAdminRepositoryImpl(
      fake,
      deviceInfo: deviceInfo ?? _FakeDeviceInfo(),
      httpClient: httpClient,
      keyValueStore: store ?? _MemoryKeyValueStore(),
    );

void main() {
  late FakeSupabaseService fake;
  late PlatformAdminRepositoryImpl repo;

  setUp(() {
    fake = FakeSupabaseService();
    repo = _repo(fake);
    AppConfig.webOriginForTest = '';
  });

  tearDown(() {
    AppConfig.webOriginForTest = '';
  });

  group('isPlatformAdmin — fails closed', () {
    test('true when RPC returns true', () async {
      fake.scalarResult = true;
      expect(await repo.isPlatformAdmin(), isTrue);
    });

    test('false when RPC returns null', () async {
      fake.scalarResult = null;
      expect(await repo.isPlatformAdmin(), isFalse);
    });

    test('false on any error (missing RPC included)', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(await repo.isPlatformAdmin(), isFalse);
    });
  });

  group('overview / dashboard / indicators / workspaces', () {
    test('overview parses counts; malformed ⇒ 0', () async {
      fake.rpcResults['platform_overview'] = {
        'teachers_total': 12,
        'teachers_activated': 'bad',
        'students_total': -5,
      };
      final o = await repo.overview();
      expect(o.teachersTotal, 12);
      expect(o.teachersActivated, 0);
      expect(o.studentsTotal, 0);
    });

    test('dashboard null on missing RPC (0090); parsed when present', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(await repo.dashboard(), isNull);
      fake.errorToThrow = null;
      fake.rpcResults['platform_dashboard'] = {
        'teachers_total': 12,
        'teachers_new_this_month': 2,
        'teachers_new_last_month': 1,
        'students_total': 480,
        'students_new_this_month': 30,
        'students_new_last_month': 25,
        'subscriptions_active': 7,
        'subscriptions_new_this_month': 2,
        'subscriptions_new_last_month': 1,
        'monthly_revenue': 9999,
        'growth': <Map<String, dynamic>>[],
      };
      final d = await repo.dashboard();
      expect(d, isNotNull);
      expect(d!.teachersTotal, 12);
      expect(d.monthlyRevenue, isNull);
    });

    test('indicators null on missing RPC; parsed when present', () async {
      fake.errorToThrow = AppError.fromPostgresCode('PGRST202');
      expect(await repo.indicators(), isNull);
      fake.errorToThrow = null;
      fake.rpcResults['platform_indicators'] = {
        'teachers_total': 12,
        'teachers_activated': 9,
        'teachers_new_7d': 2,
        'teachers_new_30d': 5,
        'students_total': 480,
        'subscriptions_by_plan': {'trial': 5},
        'expected_revenue': 1234,
      };
      final ind = await repo.indicators();
      expect(ind, isNotNull);
      expect(ind!.subscriptionsByPlan[PlanSlug.trial], 5);
      expect(ind.expectedRevenue, isNull);
    });

    test('workspaces null on missing RPC; parsed when present', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.workspaces(), isNull);
      fake.errorToThrow = null;
      fake.rpcListResults['platform_workspaces'] = [
        {
          'teacher_id': 't1',
          'display_name': 'أحمد',
          'owner_email': 'a@x.com',
          'created_at': '2026-11-01T00:00:00Z',
          'account_activated': true,
        },
      ];
      final list = await repo.workspaces();
      expect(list, isNotNull);
      expect(list!.first.teacherId, 't1');
    });
  });

  group('teacher writes', () {
    test('setAccountActivated omits empty reason, sends it when present', () async {
      await repo.setAccountActivated('t1', false, '');
      expect(fake.rpcCalls.single.params['p_reason'], isNull);
      fake.rpcCalls.clear();
      await repo.setAccountActivated('t1', true, 'إعادة تفعيل');
      expect(fake.rpcCalls.single.params['p_reason'], 'إعادة تفعيل');
      expect(fake.rpcCalls.single.params['p_activated'], isTrue);
    });

    test('setSubscriptionPlan omits trial end when null', () async {
      await repo.setSubscriptionPlan('t1', PlanSlug.pro, null);
      expect(fake.rpcCalls.single.name, 'platform_set_subscription_plan');
      expect(fake.rpcCalls.single.params['p_plan_slug'], 'pro');
      expect(fake.rpcCalls.single.params.containsKey('p_trial_ends_at'), isFalse);
      fake.rpcCalls.clear();
      await repo.setSubscriptionPlan('t1', PlanSlug.pro, '2027-01-01T00:00:00Z');
      expect(
        fake.rpcCalls.single.params['p_trial_ends_at'],
        '2027-01-01T00:00:00Z',
      );
    });

    test('extendTrial returns the scalar; empty string on null', () async {
      fake.scalarResult = '2027-01-15T00:00:00Z';
      expect(await repo.extendTrial('t1', 30, 'تمديد'), '2027-01-15T00:00:00Z');
      fake.scalarResult = null;
      expect(await repo.extendTrial('t1', 30, ''), '');
    });

    test('activateTeacher pro_trial ⇒ pro + trial end', () async {
      await repo.activateTeacher('t1', ActivationChoice.proTrial, 'قبول');
      final params = fake.rpcCalls.single.params;
      expect(params['p_plan_slug'], 'pro');
      expect(params['p_trial_ends_at'], isNotNull);
      expect(params['p_reason'], 'قبول');
    });

    test('registerTeacher: ok / email_exists / forbidden / failed', () async {
      fake.functionResults['admin-register-teacher'] =
          const FunctionInvokeResult(data: {'teacher_id': 't-new'}, status: 200);
      final ok = await repo.registerTeacher(
        const RegisterTeacherInput(
          displayName: 'مدرس جديد',
          email: 'new@example.com',
          phone: '01001234567',
          password: 'secret',
          choice: ActivationChoice.free,
        ),
      );
      expect(ok, isA<RegisterTeacherOk>());
      expect((ok as RegisterTeacherOk).teacherId, 't-new');
      expect(
        fake.functionCalls.single.body['display_name'],
        'مدرس جديد',
      );

      fake.functionResults['admin-register-teacher'] =
          const FunctionInvokeResult(
        data: <String, dynamic>{},
        status: 400,
        errorCode: 'email_exists',
      );
      expect(
        await repo.registerTeacher(
          const RegisterTeacherInput(
            displayName: 'x',
            email: 'dup@example.com',
            phone: '',
            password: 'secret',
            choice: ActivationChoice.free,
          ),
        ),
        isA<RegisterTeacherEmailExists>(),
      );

      fake.functionResults['admin-register-teacher'] =
          const FunctionInvokeResult(
        data: <String, dynamic>{},
        status: 403,
        errorCode: 'forbidden',
      );
      expect(
        await repo.registerTeacher(
          const RegisterTeacherInput(
            displayName: 'x',
            email: 'y@example.com',
            phone: '',
            password: 'secret',
            choice: ActivationChoice.free,
          ),
        ),
        isA<RegisterTeacherForbidden>(),
      );

      fake.functionResults['admin-register-teacher'] =
          const FunctionInvokeResult(data: <String, dynamic>{}, status: 200);
      expect(
        await repo.registerTeacher(
          const RegisterTeacherInput(
            displayName: 'x',
            email: 'z@example.com',
            phone: '',
            password: 'secret',
            choice: ActivationChoice.free,
          ),
        ),
        isA<RegisterTeacherFailed>(),
      );
    });
  });

  group('overrides', () {
    test('overrides null on missing table; reversed (newest first)', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.overrides('t1'), isNull);
      fake.errorToThrow = null;
      fake.tables['account_overrides'] = [
        {
          'teacher_id': 't1',
          'id': 'ov-old',
          'kind': 'feature',
          'key': 'personal_page',
          'value': true,
          'reason': 'قديم',
          'expires_at': null,
          'created_at': '2026-11-01T00:00:00Z',
        },
        {
          'teacher_id': 't1',
          'id': 'ov-new',
          'kind': 'limit',
          'key': 'max_students',
          'value': 100,
          'reason': 'جديد',
          'expires_at': null,
          'created_at': '2026-11-20T00:00:00Z',
        },
        {
          'teacher_id': 't2',
          'id': 'ov-other',
          'kind': 'feature',
          'key': 'exams',
          'value': true,
          'reason': 'آخر',
          'expires_at': null,
          'created_at': '2026-11-21T00:00:00Z',
        },
      ];
      final rows = await repo.overrides('t1');
      expect(rows!.map((r) => r.id), ['ov-new', 'ov-old']);
    });

    test('setOverride always sends p_reason; omits empty expiry', () async {
      await repo.setOverride(
        const OverrideInput(
          teacherId: 't1',
          kind: OverrideKind.feature,
          key: 'personal_page',
          value: true,
          reason: 'منح',
          expiresAt: null,
        ),
      );
      final params = fake.rpcCalls.single.params;
      expect(params['p_reason'], 'منح');
      expect(params.containsKey('p_expires_at'), isFalse);
      fake.rpcCalls.clear();
      await repo.setOverride(
        const OverrideInput(
          teacherId: 't1',
          kind: OverrideKind.limit,
          key: 'max_students',
          value: 100,
          reason: 'رفع',
          expiresAt: '2027-01-01T00:00:00Z',
        ),
      );
      expect(fake.rpcCalls.single.params['p_expires_at'], '2027-01-01T00:00:00Z');
    });

    test('revokeOverride calls the RPC', () async {
      await repo.revokeOverride('ov-1');
      expect(fake.rpcCalls.single.name, 'revoke_account_override');
      expect(fake.rpcCalls.single.params['p_override_id'], 'ov-1');
    });
  });

  group('plans / feature states / templates', () {
    test('plansAdmin null on missing table; sorted; subscribers from indicators', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.plansAdmin(), isNull);
      fake.errorToThrow = null;
      fake.tables['plans'] = [
        {
          'slug': 'pro',
          'name': 'احترافي',
          'limits': <String, dynamic>{'max_students': 1000},
          'features': <String, dynamic>{},
          'is_pilot': false,
          'is_active': true,
          'sort_order': 2,
        },
        {
          'slug': 'trial',
          'name': 'تجريبي',
          'limits': <String, dynamic>{'max_students': 50},
          'features': <String, dynamic>{},
          'is_pilot': false,
          'is_active': true,
          'sort_order': 0,
        },
      ];
      fake.rpcResults['platform_indicators'] = {
        'teachers_total': 12,
        'teachers_activated': 9,
        'teachers_new_7d': 2,
        'teachers_new_30d': 5,
        'students_total': 480,
        'subscriptions_by_plan': {'trial': 5, 'pro': 2},
      };
      final plans = await repo.plansAdmin();
      expect(plans!.map((p) => p.slug), ['trial', 'pro']);
      expect(plans.first.subscribers, 5);
      expect(plans.last.subscribers, 2);
    });

    test('plansAdmin tolerates missing indicators (counts null)', () async {
      fake.tables['plans'] = [
        {
          'slug': 'trial',
          'name': 'تجريبي',
          'limits': <String, dynamic>{},
          'features': <String, dynamic>{},
          'is_pilot': false,
          'is_active': true,
          'sort_order': 0,
        },
      ];
      // no platform_indicators result ⇒ indicators() returns null.
      final plans = await repo.plansAdmin();
      expect(plans!.length, 1);
      expect(plans.first.subscribers, isNull);
    });

    test('globalFeatureStates null on missing table; sorted by key', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.globalFeatureStates(), isNull);
      fake.errorToThrow = null;
      fake.tables['feature_states'] = [
        {'feature_key': 'team_accounts', 'state': 'hidden', 'reason': null, 'updated_at': null},
        {'feature_key': 'ai_assistant', 'state': 'working', 'reason': null, 'updated_at': null},
      ];
      final states = await repo.globalFeatureStates();
      expect(
        states!.map((s) => s.featureKey),
        [PageFeatureKey.aiAssistant, PageFeatureKey.teamAccounts],
      );
    });

    test('setPlanFeatures / setPlanLimits / setFeatureState send wire values', () async {
      await repo.setPlanFeatures(
        planSlug: PlanSlug.pro,
        features: {PageFeatureKey.aiAssistant: FeatureStateValue.hidden},
        reason: 'إخفاء',
      );
      expect(fake.rpcCalls.single.name, 'set_plan_features');
      expect(
        fake.rpcCalls.single.params['p_features'],
        {'ai_assistant': 'hidden'},
      );
      fake.rpcCalls.clear();
      await repo.setPlanLimits(
        planSlug: PlanSlug.basic,
        limits: {LimitKey.maxStudents: 200, LimitKey.maxTeamMembers: null},
        reason: 'رفع',
      );
      expect(
        fake.rpcCalls.single.params['p_limits'],
        {'max_students': 200, 'max_team_members': null},
      );
      fake.rpcCalls.clear();
      await repo.setFeatureState(
        featureKey: PageFeatureKey.teamAccounts,
        state: FeatureStateValue.planLocked,
        reason: 'قفل',
      );
      expect(fake.rpcCalls.single.params['p_feature_key'], 'team_accounts');
      expect(fake.rpcCalls.single.params['p_state'], 'plan_locked');
    });

    test('roleTemplates null on missing table; parsed when present', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.roleTemplates(), isNull);
      fake.errorToThrow = null;
      fake.tables['role_templates'] = [
        {
          'id': 'tpl1',
          'slug': 'assistant-basic',
          'name': 'مساعد أساسي',
          'description': 'قالب',
          'entitlements': {
            'features': <String, dynamic>{'personal_page': true},
            'limits': <String, dynamic>{},
            'settings': <String, dynamic>{},
          },
          'is_active': true,
          'created_at': '2026-11-20T00:00:00Z',
          'updated_at': '2026-11-20T00:00:00Z',
        },
      ];
      final templates = await repo.roleTemplates();
      expect(templates!.length, 1);
      expect(templates.first.slug, 'assistant-basic');
    });

    test('create/update role template return id; throw on empty id', () async {
      fake.scalarResult = 'tpl-9';
      expect(
        await repo.createRoleTemplate(
          const RoleTemplateInput(
            slug: 'x',
            name: 'قالب',
            description: 'وصف',
            entitlements: TemplateEntitlements.empty(),
          ),
        ),
        'tpl-9',
      );
      expect(
        await repo.updateRoleTemplate(
          const RoleTemplateUpdate(
            templateId: 'tpl-9',
            name: 'قالب محدث',
            description: 'وصف',
            entitlements: TemplateEntitlements.empty(),
            isActive: true,
          ),
        ),
        'tpl-9',
      );
      fake.scalarResult = null;
      await expectLater(
        repo.createRoleTemplate(
          const RoleTemplateInput(
            slug: 'x',
            name: 'قالب',
            description: 'وصف',
            entitlements: TemplateEntitlements.empty(),
          ),
        ),
        throwsA(isA<AppError>()),
      );
    });

    test('applyRoleTemplate: null on missing RPC; [] on non-array; strings only', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(
        await repo.applyRoleTemplate(
          templateId: 'tpl1',
          teacherId: 't1',
          reason: 'تطبيق',
        ),
        isNull,
      );
      fake.errorToThrow = null;
      fake.scalarResult = 'not-a-list';
      expect(
        await repo.applyRoleTemplate(
          templateId: 'tpl1',
          teacherId: 't1',
          reason: 'تطبيق',
        ),
        isEmpty,
      );
      fake.scalarResult = ['ov-1', 42, 'ov-2'];
      expect(
        await repo.applyRoleTemplate(
          templateId: 'tpl1',
          teacherId: 't1',
          reason: 'تطبيق',
          expiresAt: '2027-01-01T00:00:00Z',
        ),
        ['ov-1', 'ov-2'],
      );
      expect(
        fake.rpcCalls.last.params['p_expires_at'],
        '2027-01-01T00:00:00Z',
      );
    });
  });

  group('audit / allowlist / registration', () {
    test('auditLog null on missing RPC; total falls back to rows', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(
        await repo.auditLog(limit: 20, offset: 0),
        isNull,
      );
      fake.errorToThrow = null;
      fake.rpcResults['platform_audit_log_list'] = {
        'total': 0,
        'rows': [
          {
            'id': 'a1',
            'admin_user_id': 'admin-1',
            'action': 'account_activated',
            'created_at': '2026-11-29T10:00:00Z',
          },
        ],
      };
      final page = await repo.auditLog(limit: 20, offset: 0);
      expect(page!.total, 1);
      expect(page.rows.length, 1);
    });

    test('logAudit swallows errors (best-effort)', () async {
      fake.errorToThrow = AppError.unknown();
      await repo.logAudit('device_new', {'device_label': 'x'});
      // No throw — and the call was still attempted.
      expect(fake.rpcCalls, isEmpty); // error thrown before logging the call
    });

    test('allowlist null on missing table; reversed', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.allowlist(), isNull);
      fake.errorToThrow = null;
      fake.tables['teacher_allowlist'] = [
        {
          'id': 'al-old',
          'email': 'old@example.com',
          'phone': null,
          'note': null,
          'created_at': '2026-11-01T00:00:00Z',
        },
        {
          'id': 'al-new',
          'email': 'new@example.com',
          'phone': '01001234567',
          'note': 'دعوة',
          'created_at': '2026-11-20T00:00:00Z',
        },
      ];
      final list = await repo.allowlist();
      expect(list!.map((e) => e.id), ['al-new', 'al-old']);
    });

    test('addAllowlistEntry nulls empty contact; omits empty note', () async {
      await repo.addAllowlistEntry(email: '', phone: '01001234567', note: '');
      final params = fake.rpcCalls.single.params;
      expect(params['p_email'], isNull);
      expect(params['p_phone'], '01001234567');
      expect(params.containsKey('p_note'), isFalse);
    });

    test('removeAllowlistEntry calls the RPC', () async {
      await repo.removeAllowlistEntry('al-1');
      expect(fake.rpcCalls.single.name, 'platform_allowlist_remove');
    });

    test('registrationOpen: true/false/null + missing table ⇒ null', () async {
      fake.tables['platform_settings'] = [
        {'key': 'registration_open', 'value': true},
      ];
      expect(await repo.registrationOpen(), isTrue);
      fake.tables['platform_settings'] = [
        {'key': 'registration_open', 'value': false},
      ];
      expect(await repo.registrationOpen(), isFalse);
      fake.tables['platform_settings'] = [];
      expect(await repo.registrationOpen(), isNull);
      fake.errorToThrow = AppError.fromPostgresCode('42P01');
      expect(await repo.registrationOpen(), isNull);
    });

    test('setRegistrationOpen calls the documented RPC (stale-comment regression)', () async {
      await repo.setRegistrationOpen(false);
      expect(fake.rpcCalls.single.name, 'platform_set_registration_open');
      expect(fake.rpcCalls.single.params['p_open'], isFalse);
    });
  });

  group('announcements / tickets', () {
    test('announcementsAdmin null on missing RPC; parsed when present', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(await repo.announcementsAdmin(), isNull);
      fake.errorToThrow = null;
      fake.rpcListResults['platform_announcements_list'] = [
        {
          'id': 'an1',
          'title': 'تحديث',
          'body': 'نص',
          'kind': 'update',
          'published_at': '2026-11-29T10:00:00Z',
          'created_at': '2026-11-29T09:00:00Z',
        },
      ];
      final list = await repo.announcementsAdmin();
      expect(list!.first.kind, AnnouncementKind.update);
    });

    test('publishAnnouncement returns id; throws on empty id', () async {
      fake.scalarResult = 'an-9';
      expect(
        await repo.publishAnnouncement(
          title: 'عنوان',
          body: 'نص',
          kind: AnnouncementKind.general,
        ),
        'an-9',
      );
      fake.scalarResult = '';
      await expectLater(
        repo.publishAnnouncement(title: 'x', body: 'y', kind: AnnouncementKind.general),
        throwsA(isA<AppError>()),
      );
    });

    test('deleteAnnouncement calls the RPC', () async {
      await repo.deleteAnnouncement('an-1');
      expect(fake.rpcCalls.single.name, 'platform_announcement_delete');
      expect(fake.rpcCalls.single.params['p_id'], 'an-1');
    });

    test('adminTickets null on missing RPC; sends p_status filter', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(await repo.adminTickets(null), isNull);
      fake.errorToThrow = null;
      fake.rpcListResults['platform_support_tickets'] = [
        {
          'id': 'tk1',
          'teacher_id': 't1',
          'subject': 'مشكلة',
          'status': 'new',
          'message_count': 1,
          'created_at': '2026-11-29T09:00:00Z',
          'updated_at': '2026-11-29T10:00:00Z',
        },
      ];
      final list = await repo.adminTickets(TicketStatus.newTicket);
      expect(list!.first.status, TicketStatus.newTicket);
      expect(
        fake.rpcCalls.last.params['p_status'],
        'new',
      );
    });

    test('setTicketStatus sends wire status', () async {
      await repo.setTicketStatus('tk1', TicketStatus.closed);
      expect(fake.rpcCalls.single.params['p_status'], 'closed');
    });
  });

  group('devices', () {
    test('currentDeviceIdentity: hash + label; unknown OS ⇒ null; error ⇒ null', () async {
      final identity = await repo.currentDeviceIdentity();
      expect(identity, isNotNull);
      expect(identity!.hash.length, 64);
      expect(identity.label, 'Pixel 8 / android');
      // Same inputs ⇒ same hash (stable install id in the store).
      expect((await repo.currentDeviceIdentity())!.hash, identity.hash);

      final unknownRepo = _repo(fake, deviceInfo: _FakeDeviceInfo(os: DeviceOs.unknown));
      expect(await unknownRepo.currentDeviceIdentity(), isNull);

      final throwingRepo = _repo(
        fake,
        deviceInfo: _FakeDeviceInfo(throwError: true),
      );
      expect(await throwingRepo.currentDeviceIdentity(), isNull);
    });

    test('registerCurrentDevice: null on missing RPC; throws on malformed', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(
        await repo.registerCurrentDevice(hash: 'h', label: 'l'),
        isNull,
      );
      fake.errorToThrow = null;
      fake.rpcListResults['register_platform_device'] = [
        {'is_new': true, 'device_id': 'd-1'},
      ];
      final result = await repo.registerCurrentDevice(hash: 'h', label: 'l');
      expect(result, isNotNull);
      expect(result!.isNew, isTrue);
      expect(result.deviceId, 'd-1');

      fake.rpcListResults['register_platform_device'] = [];
      await expectLater(
        repo.registerCurrentDevice(hash: 'h', label: 'l'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'platform_admin_device_register_error',
          ),
        ),
      );
      fake.rpcListResults['register_platform_device'] = [
        {'is_new': 'yes', 'device_id': 42},
      ];
      await expectLater(
        repo.registerCurrentDevice(hash: 'h', label: 'l'),
        throwsA(isA<AppError>()),
      );
    });

    test('adminDevices null on missing RPC; parsed when present', () async {
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect(await repo.adminDevices(), isNull);
      fake.errorToThrow = null;
      fake.rpcListResults['list_platform_devices'] = [
        {
          'id': 'd1',
          'device_hash': 'h1',
          'label': 'Pixel 8 / android',
          'trusted': true,
          'first_seen_at': '2026-11-20T00:00:00Z',
          'last_seen_at': '2026-11-30T00:00:00Z',
        },
      ];
      final devices = await repo.adminDevices();
      expect(devices!.length, 1);
      expect(devices.first.trusted, isTrue);
    });

    test('trustDevice / revokeDevice return data === true', () async {
      fake.scalarResult = true;
      expect(await repo.trustDevice('d1'), isTrue);
      expect(await repo.revokeDevice('d1'), isTrue);
      fake.scalarResult = false;
      expect(await repo.trustDevice('d1'), isFalse);
      fake.scalarResult = null;
      expect(await repo.revokeDevice('d1'), isFalse);
    });

    test('ensureCurrentDevice logs device_new only when isNew', () async {
      fake.rpcListResults['register_platform_device'] = [
        {'is_new': true, 'device_id': 'd-1'},
      ];
      final first = await repo.ensureCurrentDevice();
      expect(first, isNotNull);
      expect(first!.isNew, isTrue);
      final logCall = fake.rpcCalls.firstWhere(
        (c) => c.name == 'log_platform_audit',
      );
      expect(logCall.params['p_action'], 'device_new');
      final details = logCall.params['p_details'] as Map<String, dynamic>;
      expect(details['device_label'], 'Pixel 8 / android');
      expect((details['device_hash_prefix'] as String).length, 8);

      fake.rpcCalls.clear();
      fake.rpcListResults['register_platform_device'] = [
        {'is_new': false, 'device_id': 'd-1'},
      ];
      final second = await repo.ensureCurrentDevice();
      expect(second!.isNew, isFalse);
      expect(
        fake.rpcCalls.any((c) => c.name == 'log_platform_audit'),
        isFalse,
      );
    });

    test('ensureCurrentDevice null when identity unavailable', () async {
      final noIdentityRepo = _repo(
        fake,
        deviceInfo: _FakeDeviceInfo(os: DeviceOs.unknown),
      );
      expect(await noIdentityRepo.currentDeviceIdentity(), isNull);
      expect(await noIdentityRepo.ensureCurrentDevice(), isNull);
    });
  });

  group('system status', () {
    test('checkAppHealth: 200 ⇒ ok; 500 ⇒ not ok; throw ⇒ not ok', () async {
      AppConfig.webOriginForTest = 'https://example.invalid';
      final okRepo = _repo(
        fake,
        httpClient: MockClient((_) async => http.Response('', 200)),
      );
      final ok = await okRepo.checkAppHealth();
      expect(ok.ok, isTrue);
      expect(ok.latencyMs, isNotNull);

      final badRepo = _repo(
        fake,
        httpClient: MockClient((_) async => http.Response('', 500)),
      );
      expect((await badRepo.checkAppHealth()).ok, isFalse);

      final throwingRepo = _repo(
        fake,
        httpClient: MockClient((_) async => throw StateError('no net')),
      );
      expect((await throwingRepo.checkAppHealth()).ok, isFalse);
    });

    test('checkAppHealth: empty origin ⇒ ok false, latency null', () async {
      final result = await repo.checkAppHealth();
      expect(result.ok, isFalse);
      expect(result.latencyMs, isNull);
    });

    test('checkDbHealth: ok when overview succeeds; not ok on error', () async {
      fake.rpcResults['platform_overview'] = {
        'teachers_total': 1,
        'teachers_activated': 1,
        'students_total': 1,
      };
      expect((await repo.checkDbHealth()).ok, isTrue);
      fake.errorToThrow = AppError.fromPostgresCode('42883');
      expect((await repo.checkDbHealth()).ok, isFalse);
    });

    test('lastBackupAt: valid date / invalid / missing ⇒ null', () async {
      fake.tables['platform_settings'] = [
        {'key': 'last_backup_at', 'value': '2026-11-30T10:00:00Z'},
      ];
      expect(await repo.lastBackupAt(), '2026-11-30T10:00:00Z');
      fake.tables['platform_settings'] = [
        {'key': 'last_backup_at', 'value': 'garbage'},
      ];
      expect(await repo.lastBackupAt(), isNull);
      fake.tables['platform_settings'] = [];
      expect(await repo.lastBackupAt(), isNull);
    });

    test('systemLinks: demo + booking from origin; empty origin ⇒ all null', () {
      AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev/';
      final links = repo.systemLinks();
      expect(links.production, isNull);
      expect(links.demo, 'https://teacher-app-prod.pages.dev');
      expect(links.booking, 'https://teacher-app-prod.pages.dev/book');
      AppConfig.webOriginForTest = '';
      final empty = repo.systemLinks();
      expect(empty.demo, isNull);
      expect(empty.booking, isNull);
    });
  });

  group('runAllowlistImport (impl)', () {
    test('delegates to addAllowlistEntry per row', () async {
      const parsed = ParsedAllowlistFile(
        fileName: 'allowlist.xlsx',
        headers: ['email', 'phone'],
        rawRows: [
          ['new@example.com', '01002222222'],
          ['bad-email', ''],
        ],
      );
      final summary = await repo.runAllowlistImport(parsed, const []);
      expect(summary.added, 1);
      expect(summary.invalid, 1);
      final addCall = fake.rpcCalls.firstWhere(
        (c) => c.name == 'platform_allowlist_add',
      );
      expect(addCall.params['p_email'], 'new@example.com');
      expect(addCall.params['p_phone'], '01002222222');
    });
  });

  group('FakePlatformAdminRepository', () {
    test('defaults mirror demo: dashboard null, 0100 writes fail designed', () async {
      final fakeRepo = FakePlatformAdminRepository();
      expect(await fakeRepo.isPlatformAdmin(), isTrue);
      expect(await fakeRepo.dashboard(), isNull);
      expect(await fakeRepo.globalFeatureStates(), isNull);
      await expectLater(
        fakeRepo.setPlanFeatures(
          planSlug: PlanSlug.pro,
          features: const {},
          reason: 'x',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_schema_missing',
          ),
        ),
      );
      await expectLater(
        fakeRepo.extendTrial('t1', 30, 'x'),
        throwsA(isA<AppError>()),
      );
      final devices = await fakeRepo.adminDevices();
      expect(devices!.length, 2);
      expect(await fakeRepo.registrationOpen(), isTrue);
    });

    test('isAdmin: false captures the denied path', () async {
      final fakeRepo = FakePlatformAdminRepository(isAdmin: false);
      expect(await fakeRepo.isPlatformAdmin(), isFalse);
    });

    test('runAllowlistImport records imported entries', () async {
      final fakeRepo = FakePlatformAdminRepository();
      const parsed = ParsedAllowlistFile(
        fileName: 'allowlist.xlsx',
        headers: ['email'],
        rawRows: [
          ['imported@example.com'],
        ],
      );
      final summary = await fakeRepo.runAllowlistImport(parsed, const []);
      expect(summary.added, 1);
      expect(fakeRepo.importedEntries.length, 1);
      expect(fakeRepo.importedEntries.first.email, 'imported@example.com');
    });
  });
}
