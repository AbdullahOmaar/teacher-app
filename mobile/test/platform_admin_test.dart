import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/platform_admin/data/device_info_gateway.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_dashboard.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_devices.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_phone.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_plans.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_states.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_system_status.dart';

/// مخزن مفاتيح في الذاكرة لاختبار معرّف التثبيت.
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

const _ws1 = PlatformWorkspace(
  teacherId: 't1',
  displayName: 'أحمد محمد',
  handle: 'ahmed',
  ownerEmail: 'ahmed@example.com',
  createdAt: '2026-11-01T00:00:00Z',
  accountActivated: true,
  planSlug: 'trial',
  subscriptionStatus: 'trial',
  trialEndsAt: '2026-12-01T00:00:00Z',
  studentsCount: 42,
  lastActivityAt: '2026-11-29T10:00:00Z',
);

const _ws2 = PlatformWorkspace(
  teacherId: 't2',
  displayName: 'سارة علي',
  handle: 'sara',
  ownerEmail: 'sara@example.com',
  createdAt: '2026-10-15T00:00:00Z',
  accountActivated: false,
  planSlug: null,
  subscriptionStatus: null,
  trialEndsAt: null,
  studentsCount: 0,
  lastActivityAt: null,
);

void main() {
  group('adminGateState', () {
    test('sessionLoading ⇒ loading', () {
      expect(
        adminGateState(
          sessionLoading: true,
          hasSession: false,
          adminPending: false,
          isAdmin: false,
        ),
        AdminGateState.loading,
      );
    });

    test('no session ⇒ signedOut', () {
      expect(
        adminGateState(
          sessionLoading: false,
          hasSession: false,
          adminPending: false,
          isAdmin: false,
        ),
        AdminGateState.signedOut,
      );
    });

    test('adminPending ⇒ loading', () {
      expect(
        adminGateState(
          sessionLoading: false,
          hasSession: true,
          adminPending: true,
          isAdmin: false,
        ),
        AdminGateState.loading,
      );
    });

    test('not admin ⇒ denied', () {
      expect(
        adminGateState(
          sessionLoading: false,
          hasSession: true,
          adminPending: false,
          isAdmin: false,
        ),
        AdminGateState.denied,
      );
    });

    test('admin ⇒ allowed', () {
      expect(
        adminGateState(
          sessionLoading: false,
          hasSession: true,
          adminPending: false,
          isAdmin: true,
        ),
        AdminGateState.allowed,
      );
    });
  });

  group('panelSectionState', () {
    test('loading first, then coming-soon, then error, then ready', () {
      expect(
        panelSectionState(pending: true, missing: true, failed: true),
        PanelSectionState.loading,
      );
      expect(
        panelSectionState(pending: false, missing: true, failed: true),
        PanelSectionState.comingSoon,
      );
      expect(
        panelSectionState(pending: false, missing: false, failed: true),
        PanelSectionState.error,
      );
      expect(
        panelSectionState(pending: false, missing: false, failed: false),
        PanelSectionState.ready,
      );
    });

    test(
        'whatsapp section is coming-soon only while 0119 is missing '
        '(no registered number is a ready designed state)', () {
      expect(
        whatsappSectionState(pending: true, failed: false, missing: true),
        PanelSectionState.loading,
      );
      expect(
        whatsappSectionState(pending: false, failed: false, missing: true),
        PanelSectionState.comingSoon,
      );
      expect(
        whatsappSectionState(pending: false, failed: true, missing: false),
        PanelSectionState.error,
      );
      expect(
        whatsappSectionState(pending: false, failed: false, missing: false),
        PanelSectionState.ready,
      );
    });
  });

  group('isOverrideActive', () {
    test('null expiry ⇒ active (permanent)', () {
      expect(isOverrideActive(expiresAt: null), isTrue);
    });

    test('future expiry ⇒ active', () {
      expect(isOverrideActive(expiresAt: '2999-01-01T00:00:00Z'), isTrue);
    });

    test('past expiry ⇒ inactive', () {
      expect(isOverrideActive(expiresAt: '2000-01-01T00:00:00Z'), isFalse);
    });

    test('invalid date ⇒ inactive (NaN comparison in web)', () {
      expect(isOverrideActive(expiresAt: 'not-a-date'), isFalse);
    });
  });

  group('activationPlan', () {
    test('free/pro/center ⇒ direct plan, no trial end', () {
      expect(activationPlan(ActivationChoice.free).planSlug, 'free');
      expect(activationPlan(ActivationChoice.free).trialEndsAt, isNull);
      expect(activationPlan(ActivationChoice.pro).planSlug, 'pro');
      expect(activationPlan(ActivationChoice.pro).trialEndsAt, isNull);
      expect(activationPlan(ActivationChoice.center).planSlug, 'center');
      expect(activationPlan(ActivationChoice.center).trialEndsAt, isNull);
    });

    test('pro_trial ⇒ pro + 30 days from now', () {
      final now = DateTime.utc(2026, 11, 30, 12);
      final plan = activationPlan(ActivationChoice.proTrial, now);
      expect(plan.planSlug, 'pro');
      expect(
        DateTime.parse(plan.trialEndsAt!),
        DateTime.utc(2026, 12, 30, 12),
      );
    });
  });

  group('momChange', () {
    test('equal ⇒ flat/0', () {
      final c = momChange(5, 5);
      expect(c.direction, MomChangeDirection.flat);
      expect(c.pct, 0);
    });

    test('up from zero ⇒ up with null pct (no division by zero)', () {
      final c = momChange(3, 0);
      expect(c.direction, MomChangeDirection.up);
      expect(c.pct, isNull);
    });

    test('up normal ⇒ positive pct', () {
      final c = momChange(15, 10);
      expect(c.direction, MomChangeDirection.up);
      expect(c.pct, 50);
    });

    test('down ⇒ positive pct', () {
      final c = momChange(5, 10);
      expect(c.direction, MomChangeDirection.down);
      expect(c.pct, 50);
    });
  });

  group('growthPolyline', () {
    test('empty ⇒ empty line/area, max 1', () {
      final p = growthPolyline(const [], 100, 40, 4);
      expect(p.line, '');
      expect(p.area, '');
      expect(p.max, 1);
    });

    test('two days ⇒ exact JS-style points', () {
      final p = growthPolyline(
        const [
          GrowthDay(day: '2026-11-29', newCount: 0, cumulative: 0),
          GrowthDay(day: '2026-11-30', newCount: 10, cumulative: 10),
        ],
        100,
        40,
        4,
      );
      expect(p.max, 10);
      expect(p.line, '4,36 96,4');
      expect(p.area, '4,36 4,36 96,4 96,36');
    });

    test('single day ⇒ horizontally extended point', () {
      final p = growthPolyline(
        const [GrowthDay(day: '2026-11-30', newCount: 5, cumulative: 5)],
        100,
        40,
        4,
      );
      expect(p.line, '50,4');
      expect(p.area, '4,36 50,4 50,36');
    });
  });

  group('workspace derivations', () {
    test('pendingActivations: unactivated only, oldest first', () {
      final pending = pendingActivations([_ws1, _ws2]);
      expect(pending.map((w) => w.teacherId), ['t2']);
    });

    test('latestRegistrants: newest first, limit clamped at 0', () {
      expect(
        latestRegistrants([_ws1, _ws2], 1).map((w) => w.teacherId),
        ['t1'],
      );
      expect(latestRegistrants([_ws1, _ws2], 0), isEmpty);
      expect(latestRegistrants([_ws1, _ws2], -3), isEmpty);
    });

    test('filterWorkspaces: empty query returns list as-is', () {
      expect(filterWorkspaces([_ws1, _ws2], ''), [_ws1, _ws2]);
      expect(filterWorkspaces([_ws1, _ws2], '  '), [_ws1, _ws2]);
    });

    test('filterWorkspaces: matches name/handle/email, case-insensitive', () {
      expect(
        filterWorkspaces([_ws1, _ws2], 'أحمد').map((w) => w.teacherId),
        ['t1'],
      );
      expect(
        filterWorkspaces([_ws1, _ws2], 'SARA').map((w) => w.teacherId),
        ['t2'],
      );
      expect(
        filterWorkspaces([_ws1, _ws2], 'example.com').length,
        2,
      );
      expect(filterWorkspaces([_ws1, _ws2], 'zzz'), isEmpty);
    });
  });

  group('trialExtensionBase', () {
    test('null/invalid/past ⇒ now', () {
      final now = DateTime.utc(2026, 11, 30);
      expect(trialExtensionBase(null, now), now);
      expect(trialExtensionBase('garbage', now), now);
      expect(trialExtensionBase('2026-01-01T00:00:00Z', now), now);
    });

    test('future end ⇒ the end itself', () {
      final now = DateTime.utc(2026, 11, 30);
      final end = DateTime.utc(2026, 12, 15);
      expect(
        trialExtensionBase('2026-12-15T00:00:00Z', now),
        end,
      );
    });
  });

  group('parsers', () {
    test('PlatformOverview: null ⇒ zeros; malformed ⇒ 0', () {
      expect(PlatformOverview.parse(null).teachersTotal, 0);
      final o = PlatformOverview.parse({
        'teachers_total': 12,
        'teachers_activated': 'bad',
        'students_total': -5,
      });
      expect(o.teachersTotal, 12);
      expect(o.teachersActivated, 0);
      expect(o.studentsTotal, 0);
    });

    test('PlatformDashboard: monthlyRevenue forced null; bad growth rows filtered', () {
      final d = PlatformDashboard.parse({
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
        'growth': [
          {'day': '2026-11-30', 'new_count': 1, 'cumulative': 5},
          {'day': 'bad-date', 'new_count': 1, 'cumulative': 9},
          {'day': '2026-11-29', 'new_count': 0, 'cumulative': 'x'},
        ],
      });
      expect(d.monthlyRevenue, isNull);
      expect(d.teachersTotal, 12);
      expect(d.teachersNewThisMonth, 2);
      expect(d.subscriptionsActive, 7);
      // bad day filtered; malformed cumulative coerces to 0 (row kept).
      expect(d.growth.length, 2);
      expect(d.growth.first.day, '2026-11-30');
      expect(d.growth.last.cumulative, 0);
    });

    test('PlatformIndicators: 6 plan keys; unknown ignored; revenue null', () {
      final ind = PlatformIndicators.parse({
        'teachers_total': 12,
        'teachers_activated': 9,
        'teachers_new_7d': 2,
        'teachers_new_30d': 5,
        'students_total': 480,
        'subscriptions_by_plan': {
          'trial': 5,
          'basic': 4,
          'unknown_plan': 99,
        },
        'expected_revenue': 1234,
      });
      expect(ind.subscriptionsByPlan[PlanSlug.trial], 5);
      expect(ind.subscriptionsByPlan[PlanSlug.basic], 4);
      expect(ind.subscriptionsByPlan[PlanSlug.pro], 0);
      expect(ind.subscriptionsByPlan.length, 6);
      expect(ind.expectedRevenue, isNull);
    });

    test('PlatformWorkspace.parseList skips rows without teacher_id', () {
      final list = PlatformWorkspace.parseList([
        {
          'teacher_id': 't1',
          'display_name': 'أحمد',
          'owner_email': 'a@x.com',
          'created_at': '2026-11-01T00:00:00Z',
          'account_activated': true,
        },
        {'display_name': 'بلا معرّف'},
      ]);
      expect(list.length, 1);
      expect(list.first.teacherId, 't1');
    });

    test('AccountOverrideRow.tryParse: null on malformed id/kind/key/value', () {
      expect(AccountOverrideRow.tryParse(null), isNull);
      expect(
        AccountOverrideRow.tryParse({'id': 'x', 'kind': 'feature'}),
        isNull,
      );
      final row = AccountOverrideRow.tryParse({
        'id': 'ov1',
        'kind': 'feature',
        'key': 'personal_page',
        'value': true,
        'reason': 'تجربة',
        'expires_at': null,
        'created_at': '2026-11-20T00:00:00Z',
      });
      expect(row, isNotNull);
      expect(row!.kind, OverrideKind.feature);
      expect(row.value, true);
    });

    test('AuditLogPage.parse: total 0 falls back to rows.length', () {
      final page = AuditLogPage.parse({
        'total': 0,
        'rows': [
          {
            'id': 'a1',
            'admin_user_id': 'admin-1',
            'action': 'account_activated',
            'created_at': '2026-11-29T10:00:00Z',
          },
        ],
      });
      expect(page.total, 1);
      expect(page.rows.first.action, 'account_activated');
      expect(AuditLogRow.tryParse({'id': 'x'}), isNull);
    });

    test('PlanDefinition.tryParse: null on missing slug; name defaults to slug', () {
      expect(PlanDefinition.tryParse({'name': 'x'}, null), isNull);
      final p = PlanDefinition.tryParse(
        {
          'slug': 'trial',
          'limits': {'max_students': 50},
          'features': {'ai_assistant': 'hidden'},
          'sort_order': 2,
        },
        7,
      );
      expect(p, isNotNull);
      expect(p!.name, 'trial');
      expect(p.limits.maxStudents, 50);
      expect(p.features[PageFeatureKey.aiAssistant], FeatureStateValue.hidden);
      expect(p.subscribers, 7);
      expect(p.sortOrder, 2);
    });

    test('GlobalFeatureState.tryParse: null on unknown key/invalid state', () {
      expect(
        GlobalFeatureState.tryParse({
          'feature_key': 'nope',
          'state': 'working',
        }),
        isNull,
      );
      expect(
        GlobalFeatureState.tryParse({
          'feature_key': 'ai_assistant',
          'state': 'bogus',
        }),
        isNull,
      );
      expect(
        GlobalFeatureState.tryParse({
          'feature_key': 'ai_assistant',
          'state': 'hidden',
          'reason': 'إخفاء',
        })?.state,
        FeatureStateValue.hidden,
      );
    });

    test('RoleTemplate.tryParse: null on bad slug or blank name', () {
      expect(
        RoleTemplate.tryParse(<String, dynamic>{
          'id': '1',
          'slug': 'Bad Slug!',
          'name': 'x',
          'entitlements': <String, dynamic>{},
        }),
        isNull,
      );
      expect(
        RoleTemplate.tryParse(<String, dynamic>{
          'id': '1',
          'slug': 'ok-slug',
          'name': '  ',
          'entitlements': <String, dynamic>{},
        }),
        isNull,
      );
      final t = RoleTemplate.tryParse({
        'id': '1',
        'slug': 'assistant-basic',
        'name': 'مساعد أساسي',
        'description': 'قالب',
        'entitlements': {
          'features': {'personal_page': true, 'unknown_key': true},
          'limits': {'max_students': 50, 'max_students_x': 1},
          'settings': {'confirmation_channel': 'whatsapp'},
        },
        'is_active': true,
        'created_at': '2026-11-20T00:00:00Z',
        'updated_at': '2026-11-20T00:00:00Z',
      });
      expect(t, isNotNull);
      expect(t!.entitlements.features[FeatureKey.personalPage], true);
      expect(t.entitlements.features.length, 1);
      expect(t.entitlements.limits[LimitKey.maxStudents], 50);
      expect(
        t.entitlements.settings[SettingKey.confirmationChannel],
        'whatsapp',
      );
    });
  });

  group('plan builders', () {
    test('parsePlanFeatures: only known keys with valid states', () {
      final parsed = parsePlanFeatures({
        'ai_assistant': 'hidden',
        'team_accounts': 'bogus',
        'unknown_key': 'working',
      });
      expect(parsed, {PageFeatureKey.aiAssistant: FeatureStateValue.hidden});
    });

    test('resolvePlanFeatureState defaults to working', () {
      expect(
        resolvePlanFeatureState(const {}, PageFeatureKey.aiAssistant),
        FeatureStateValue.working,
      );
    });

    test('buildPlanFeaturesPayload keeps non-working only', () {
      final draft = featureStateDraft({
        PageFeatureKey.aiAssistant: FeatureStateValue.hidden,
        PageFeatureKey.teamAccounts: FeatureStateValue.planLocked,
      });
      final payload = buildPlanFeaturesPayload(draft);
      expect(payload.length, 2);
      expect(payload[PageFeatureKey.aiAssistant], FeatureStateValue.hidden);
      expect(payload[PageFeatureKey.teamAccounts], FeatureStateValue.planLocked);
    });

    test('buildPlanLimitsPayload maps to snake_case keys', () {
      final payload = buildPlanLimitsPayload(
        const PlanLimits(
          maxStudents: 50,
          maxMessagesMonth: 500,
          maxStorageMb: 500,
          maxTeamMembers: 1,
          maxAiMessagesMonth: 100,
        ),
      );
      expect(payload, {
        'max_students': 50,
        'max_messages_month': 500,
        'max_storage_mb': 500,
        'max_team_members': 1,
        'max_ai_messages_month': 100,
      });
    });

    test('diffFeatureStates returns changed keys only', () {
      final saved = featureStateDraft(const {});
      final draft = featureStateDraft({
        PageFeatureKey.aiAssistant: FeatureStateValue.hidden,
      });
      final diff = diffFeatureStates(saved, draft);
      expect(diff.length, 1);
      expect(diff.first.featureKey, PageFeatureKey.aiAssistant);
      expect(diff.first.state, FeatureStateValue.hidden);
      expect(diffFeatureStates(saved, saved), isEmpty);
    });

    test('globalFeatureStateDraft fills missing keys with working', () {
      final draft = globalFeatureStateDraft([
        const GlobalFeatureState(
          featureKey: PageFeatureKey.aiAssistant,
          state: FeatureStateValue.hidden,
          reason: '',
          updatedAt: '',
        ),
      ]);
      expect(draft.length, PageFeatureKey.values.length);
      expect(draft[PageFeatureKey.aiAssistant], FeatureStateValue.hidden);
      expect(draft[PageFeatureKey.teamAccounts], FeatureStateValue.working);
    });
  });

  group('template entitlements', () {
    test('build drops unknown keys and invalid values', () {
      final ent = TemplateEntitlements.build(
        features: {'personal_page': true, 'unknown': true, 'exams': 'yes'},
        limits: {
          'max_students': 50,
          'max_messages_month': -3,
          'max_storage_mb': 1.5,
        },
        settings: {
          'confirmation_channel': 'whatsapp',
          'other_setting': 'x',
        },
      );
      expect(ent.features, {FeatureKey.personalPage: true});
      expect(ent.limits[LimitKey.maxStudents], 50);
      expect(ent.limits.containsKey(LimitKey.maxMessagesMonth), isFalse);
      expect(ent.limits.containsKey(LimitKey.maxStorageMb), isFalse);
      expect(
        ent.settings[SettingKey.confirmationChannel],
        'whatsapp',
      );
    });

    test('isEmpty / fromRaw / toJson round-trip', () {
      expect(const TemplateEntitlements.empty().isEmpty, isTrue);
      expect(TemplateEntitlements.fromRaw(null).isEmpty, isTrue);
      expect(TemplateEntitlements.fromRaw('nope').isEmpty, isTrue);
      final ent = TemplateEntitlements.build(
        features: const {'personal_page': true},
        limits: const {'max_students': 10},
        settings: const {'confirmation_channel': 'email'},
      );
      expect(ent.isEmpty, isFalse);
      expect(ent.toJson()['features'], {'personal_page': true});
      // build يملأ كل مفاتيح الحدود الغائبة بـ null (خريطة كاملة).
      expect(ent.toJson()['limits'], {
        'max_students': 10,
        'max_messages_month': null,
        'max_storage_mb': null,
        'max_team_members': null,
        'max_ai_messages_month': null,
      });
    });
  });

  group('phone', () {
    test('normalizeEgyptianPhone: +20/0020/0-prefix/10-digit forms', () {
      expect(normalizeEgyptianPhone('+201001234567'), '+201001234567');
      expect(normalizeEgyptianPhone('00201001234567'), '+201001234567');
      expect(normalizeEgyptianPhone('201001234567'), '+201001234567');
      expect(normalizeEgyptianPhone('01001234567'), '+201001234567');
      expect(normalizeEgyptianPhone('1001234567'), '+201001234567');
      expect(normalizeEgyptianPhone('0100123456'), isNull);
      expect(normalizeEgyptianPhone('123'), isNull);
      expect(normalizeEgyptianPhone(''), isNull);
    });

    test('normalizeEgyptianPhone converts Arabic-Indic digits first', () {
      expect(normalizeEgyptianPhone('٠١٠٠١٢٣٤٥٦٧'), '+201001234567');
    });

    test('isValidEgyptianMobile', () {
      expect(isValidEgyptianMobile('01001234567'), isTrue);
      expect(isValidEgyptianMobile('01512345678'), isTrue);
      expect(isValidEgyptianMobile('0111234567'), isFalse);
    });
  });

  group('devices (pure)', () {
    test('normalizeUserAgent: brands path — sorted, not-brands excluded', () {
      expect(
        normalizeUserAgent('ignored', [
          (brand: 'Google Chrome', version: '120'),
          (brand: 'Not A Brand', version: '99'),
          (brand: 'Chromium', version: '120'),
        ]),
        'chromium|google chrome',
      );
    });

    test('normalizeUserAgent: raw tokens — digits dropped, deduped', () {
      expect(
        normalizeUserAgent(
          'Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) '
          'AppleWebKit/605.1.15',
        ),
        'mozilla iphone cpu os like mac x applewebkit',
      );
    });

    test('normalizeUserAgent: empty ⇒ unknown', () {
      expect(normalizeUserAgent(''), 'unknown');
      expect(normalizeUserAgent('12345'), 'unknown');
    });

    test('buildDeviceIdentity: edge first, windows from tokens', () {
      final id = buildDeviceIdentity(
        const DeviceIdentityInput(
          userAgent:
              'Mozilla/5.0 (Windows NT 10.0) AppleWebKit/537.36 '
              'Chrome/120 Safari/537.36 Edg/120',
        ),
      );
      expect(id.browser, DeviceBrowser.edge);
      expect(id.os, DeviceOs.windows);
      expect(id.normalized, contains('edg'));
    });

    test('buildDeviceIdentity: platform overrides tokens for OS', () {
      final id = buildDeviceIdentity(
        const DeviceIdentityInput(
          userAgent: 'Mozilla/5.0 Chrome/120',
          platform: 'iPhone',
        ),
      );
      expect(id.os, DeviceOs.ios);
    });

    test('deviceLabelFor + hasUntrustedDevice', () {
      final id = buildDeviceIdentity(
        const DeviceIdentityInput(userAgent: 'Chrome/120 Safari/537'),
      );
      expect(deviceLabelFor(id), 'chrome / unknown');
      expect(
        hasUntrustedDevice(const [
          AdminDevice(
            id: 'd1',
            deviceHash: 'h1',
            label: 'Chrome / windows',
            trusted: true,
            firstSeenAt: '2026-11-20T00:00:00Z',
            lastSeenAt: '2026-11-30T00:00:00Z',
          ),
          AdminDevice(
            id: 'd2',
            deviceHash: 'h2',
            label: 'Safari / ios',
            trusted: false,
            firstSeenAt: '2026-11-29T00:00:00Z',
            lastSeenAt: '2026-11-29T00:00:00Z',
          ),
        ]),
        isTrue,
      );
      expect(hasUntrustedDevice(null), isFalse);
      expect(hasUntrustedDevice(const []), isFalse);
    });
  });

  group('device fingerprint (gateway helpers)', () {
    test('readOrCreateInstallId is stable and 32 hex chars', () async {
      final store = _MemoryKeyValueStore();
      final first = await readOrCreateInstallId(store);
      expect(first.length, 32);
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(first), isTrue);
      expect(await readOrCreateInstallId(store), first);
    });

    test('deviceFingerprintHash is SHA-256 hex (known vector)', () {
      expect(
        deviceFingerprintHash('test'),
        '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
      );
      final h1 = deviceFingerprintHash(
        deviceFingerprintInput(
          model: 'Pixel 8',
          osVersion: '14',
          installId: 'abc',
        ),
      );
      expect(h1.length, 64);
      expect(
        deviceFingerprintHash(
          deviceFingerprintInput(
            model: 'Pixel 8',
            osVersion: '14',
            installId: 'abc',
          ),
        ),
        h1,
      );
      expect(
        deviceFingerprintHash(
          deviceFingerprintInput(
            model: 'Pixel 9',
            osVersion: '14',
            installId: 'abc',
          ),
        ),
        isNot(h1),
      );
    });

    test('mobileDeviceLabel is model / os-wire', () {
      expect(
        mobileDeviceLabel(model: 'Pixel 8', os: DeviceOs.android),
        'Pixel 8 / android',
      );
    });
  });

  group('system status (pure)', () {
    test('resolveProductionUrl: trims, requires http(s), strips slashes', () {
      expect(
        resolveProductionUrl('  https://x.example.com///  '),
        'https://x.example.com',
      );
      expect(resolveProductionUrl(''), isNull);
      expect(resolveProductionUrl('ftp://x.example.com'), isNull);
      expect(resolveProductionUrl('example.com'), isNull);
    });

    test('buildSystemLinks: booking = origin + /book', () {
      final links = buildSystemLinks('https://teacher-app-prod.pages.dev/', null);
      expect(links.demo, 'https://teacher-app-prod.pages.dev');
      expect(links.booking, 'https://teacher-app-prod.pages.dev/book');
      expect(links.production, isNull);
      // الأصل الفارغ لا يُمرَّر أبدًا (التنفيذ يرجع null قبله —
      // انظر systemLinks في التنفيذ)؛ فلا توقّع هنا لحالة الفراغ.
    });

    test('parseBackupValue: valid date only', () {
      expect(parseBackupValue('2026-11-30T10:00:00Z'), '2026-11-30T10:00:00Z');
      expect(parseBackupValue(''), isNull);
      expect(parseBackupValue('not-a-date'), isNull);
      expect(parseBackupValue(null), isNull);
      expect(parseBackupValue(123), isNull);
    });
  });

  group('excel (pure)', () {
    test('normalizeAllowlistPhone: 0020/20/10-digit forms; empty ⇒ empty string', () {
      expect(normalizeAllowlistPhone('00201001234567'), '01001234567');
      expect(normalizeAllowlistPhone('201001234567'), '01001234567');
      expect(normalizeAllowlistPhone('1001234567'), '01001234567');
      expect(normalizeAllowlistPhone('01001234567'), '01001234567');
      expect(normalizeAllowlistPhone(''), '');
      expect(normalizeAllowlistPhone('abc'), '');
    });

    test('isValidAllowlistEmail uses INVITE_EMAIL_RE', () {
      expect(isValidAllowlistEmail('a@b.com'), isTrue);
      expect(isValidAllowlistEmail('a@b'), isFalse);
      expect(isValidAllowlistEmail('a b@c.com'), isFalse);
    });

    test('normalizeHeader strips decorations and collapses whitespace', () {
      expect(normalizeHeader('  «البريد» الإلكتروني  '), 'البريد الإلكتروني');
      expect(normalizeHeader('#Email*'), 'email');
      expect(normalizeHeader('Phone   Number'), 'phone number');
    });

    test('autoMapAllowlistHeaders: first column wins per field', () {
      final map = autoMapAllowlistHeaders([
        'الاسم',
        'البريد الإلكتروني',
        'رقم الهاتف',
        'ملاحظة',
        'Email',
      ]);
      expect(map, [
        null,
        AllowlistImportField.email,
        AllowlistImportField.phone,
        AllowlistImportField.note,
        null, // 'Email' duplicates the email column — first wins
      ]);
    });

    test('validateAllowlistRow: no-contact / bad email / bad phone / valid', () {
      const mapping = [
        AllowlistImportField.email,
        AllowlistImportField.phone,
        AllowlistImportField.note,
      ];
      final noContact = validateAllowlistRow(['', '', ''], mapping);
      expect(noContact.ok, isFalse);
      expect(noContact.entry, isNull);
      expect(noContact.reason, AllowlistRowInvalidReason.noContact);
      final badEmail = validateAllowlistRow(['not-an-email', '', ''], mapping);
      expect(badEmail.ok, isFalse);
      expect(badEmail.reason, AllowlistRowInvalidReason.badEmail);
      final badPhone = validateAllowlistRow(['', '123', ''], mapping);
      expect(badPhone.ok, isFalse);
      expect(badPhone.reason, AllowlistRowInvalidReason.badPhone);
      final valid = validateAllowlistRow(
        ['Teacher@Example.com', '201001234567', '  دعوة  '],
        mapping,
      );
      expect(valid.ok, isTrue);
      expect(valid.reason, isNull);
      expect(valid.entry!.email, 'teacher@example.com');
      expect(valid.entry!.phone, '01001234567');
      expect(valid.entry!.note, 'دعوة');
    });

    test('runAllowlistImport: added/duplicate/invalid/failed + empty rows skipped', () async {
      final existing = [
        const AllowlistEntry(
          id: 'al1',
          email: 'old@example.com',
          phone: '01001111111',
          note: null,
          createdAt: '2026-11-20T00:00:00Z',
        ),
      ];
      const parsed = ParsedAllowlistFile(
        fileName: 'allowlist.xlsx',
        headers: ['email', 'phone', 'note'],
        rawRows: [
          // row 2: new
          ['new@example.com', '01002222222', ''],
          // row 3: duplicate of existing (email)
          ['OLD@example.com', '', ''],
          // row 4: duplicate within batch (phone)
          ['', '01002222222', ''],
          // row 5: invalid email
          ['bad-email', '', ''],
          // row 6: fully empty — skipped silently
          ['', '', ''],
          // row 7: fails on insert
          ['fail@example.com', '', ''],
        ],
      );
      Future<void> addEntry({
        required String email,
        required String phone,
        required String note,
      }) async {
        if (email == 'fail@example.com') {
          throw AppError.fromPostgresCode('23503');
        }
      }

      final summary = await runAllowlistImport(parsed, existing, addEntry);
      // 5 rows processed (row 6 skipped silently); added rows get no detail.
      expect(
        summary.added + summary.duplicates + summary.invalid + summary.failed,
        5,
      );
      expect(summary.added, 1);
      expect(summary.duplicates, 2);
      expect(summary.invalid, 1);
      expect(summary.failed, 1);
      expect(summary.details.length, 4);
      expect(summary.details[0].row, 3);
      expect(summary.details[0].status, AllowlistImportRowStatus.duplicate);
      expect(summary.details[1].row, 4);
      expect(summary.details[1].status, AllowlistImportRowStatus.duplicate);
      expect(summary.details[2].row, 5);
      expect(summary.details[2].status, AllowlistImportRowStatus.invalid);
      expect(
        summary.details[2].reason,
        AllowlistRowInvalidReason.badEmail,
      );
      expect(summary.details[3].row, 7);
      expect(summary.details[3].status, AllowlistImportRowStatus.failed);
    });

    test('runAllowlistImport: 23505 ⇒ duplicate (not failed)', () async {
      const parsed = ParsedAllowlistFile(
        fileName: 'allowlist.xlsx',
        headers: ['email'],
        rawRows: [
          ['race@example.com'],
        ],
      );
      Future<void> addEntry({
        required String email,
        required String phone,
        required String note,
      }) async {
        throw AppError.fromPostgresCode('23505');
      }

      final summary = await runAllowlistImport(parsed, const [], addEntry);
      expect(summary.added, 0);
      expect(summary.duplicates, 1);
      expect(summary.failed, 0);
    });

    test('runAllowlistImport: never throws', () async {
      const parsed = ParsedAllowlistFile(
        fileName: 'allowlist.xlsx',
        headers: ['email'],
        rawRows: [
          ['x@example.com'],
        ],
      );
      Future<void> addEntry({
        required String email,
        required String phone,
        required String note,
      }) async {
        throw StateError('boom');
      }

      final summary = await runAllowlistImport(parsed, const [], addEntry);
      expect(summary.failed, 1);
    });

    test('todayStamp is YYYY-MM-DD', () {
      expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(todayStamp()), isTrue);
    });

    test('formatExportDate: ar-EG day/month/year, — on empty/invalid', () {
      expect(formatExportDate('2026-11-30T10:00:00Z'), '٣٠/١١/٢٠٢٦');
      expect(formatExportDate(''), '—');
      expect(formatExportDate('not-a-date'), '—');
    });
  });
}
