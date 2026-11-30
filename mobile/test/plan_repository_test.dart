import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/data/plan_repository_impl.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

/// اختبارات F3-T11 — محلّلات الباقة/الاستحقاقات/الاستخدام (مرآة
/// محلّلات الويب حرفيًا) + `PlanRepositoryImpl` + الوهمي الحتمي.
/// حمولات §13 في التحضير؛ بذور الحدود 0058 (trial ‏50/500/500/1/100).
Map<String, dynamic> _limitsJson({
  int? students = 50,
  int? messages = 500,
  int? storage = 500,
  int? team = 1,
  int? ai = 100,
}) =>
    {
      'max_students': students,
      'max_messages_month': messages,
      'max_storage_mb': storage,
      'max_team_members': team,
      'max_ai_messages_month': ai,
    };

Map<String, dynamic> _subscriptionJson({
  String status = 'active',
  String? planName = 'تجريبي',
}) =>
    {
      'teacher_id': 't1',
      'plan_slug': 'trial',
      'plan_name': planName,
      'is_pilot': false,
      'status': status,
      'trial_ends_at': null,
      'limits': _limitsJson(),
    };

Map<String, dynamic> _entitlementsJson({
  String status = 'active',
  bool withStates = false,
}) =>
    {
      'teacher_id': 't1',
      'plan_slug': 'trial',
      'status': status,
      'trial_ends_at': null,
      'limits': _limitsJson(),
      'features': {
        'personal_page': false,
        'ai_assistant': true,
        'unknown_key': true,
      },
      'settings': {'confirmation_channel': 'mobile'},
      'verification': const <String, dynamic>{},
      'confirmation': const <String, dynamic>{},
      'overrides_applied': ['personal_page'],
      if (withStates) 'states': {'personal_page': 'plan_locked'},
      if (withStates) 'unlock_plans': {'personal_page': 'pro'},
    };

Map<String, dynamic> _usageJson() => {
      'teacher_id': 't1',
      'period_month': '2026-11-01',
      // `remaining`/`at_limit` في الحمولة أرقام قديمة متعمدة —
      // المحلّل يتجاهلهما ويشتق من `limit`/`used` فقط.
      'students': {
        'limit': 50,
        'used': 12,
        'remaining': 999,
        'at_limit': false,
      },
      'messages_month': {
        'limit': 500,
        'used': 500,
        'remaining': 0,
        'at_limit': true,
      },
      'storage_mb': {
        'limit': null,
        'used': 120,
        'remaining': 5,
        'at_limit': true,
      },
      'team_members': {'limit': 1, 'used': 0, 'remaining': 1, 'at_limit': false},
      'ai_messages_month': null,
    };

void main() {
  group('PlanLimits', () {
    test('fromJson يقرأ الخمسة (بذور trial)', () {
      final limits = PlanLimits.fromJson(_limitsJson());
      expect(limits.maxStudents, 50);
      expect(limits.maxMessagesMonth, 500);
      expect(limits.maxStorageMb, 500);
      expect(limits.maxTeamMembers, 1);
      expect(limits.maxAiMessagesMonth, 100);
    });

    test('مفتاح مشوّه ⇒ null لذلك المفتاح فقط', () {
      final limits = PlanLimits.fromJson(
        _limitsJson(students: null)..['max_messages_month'] = 'abc',
      );
      expect(limits.maxStudents, isNull);
      expect(limits.maxMessagesMonth, isNull);
      expect(limits.maxStorageMb, 500);
    });
  });

  group('Subscription.tryParse', () {
    test('حمولة كاملة ⇒ كل الحقول', () {
      final sub = Subscription.tryParse(_subscriptionJson());
      expect(sub, isNotNull);
      expect(sub!.teacherId, 't1');
      expect(sub.planSlug, 'trial');
      expect(sub.planName, 'تجريبي');
      expect(sub.isPilot, isFalse);
      expect(sub.status, 'active');
      expect(sub.trialEndsAt, isNull);
      expect(sub.limits.maxStudents, 50);
    });

    test('حالة مجهولة ⇒ trial', () {
      expect(
        Subscription.tryParse(_subscriptionJson(status: 'weird'))!.status,
        'trial',
      );
    });

    test('planName فارغ ⇒ planSlug', () {
      expect(
        Subscription.tryParse(_subscriptionJson(planName: ''))!.planName,
        'trial',
      );
      expect(
        Subscription.tryParse(_subscriptionJson(planName: null))!.planName,
        'trial',
      );
    });

    test('مشوّه ⇒ null (بلا معلّم / بلا حدود / ليس خريطة)', () {
      final noTeacher = _subscriptionJson()..remove('teacher_id');
      expect(Subscription.tryParse(noTeacher), isNull);
      final noLimits = _subscriptionJson()..remove('limits');
      expect(Subscription.tryParse(noLimits), isNull);
      expect(Subscription.tryParse('not-a-map'), isNull);
      expect(Subscription.tryParse(null), isNull);
    });
  });

  group('EffectiveEntitlements.tryParse', () {
    test('شكل 0059 (بلا states) ⇒ فارغة + statesAvailable=false', () {
      final ent = EffectiveEntitlements.tryParse(_entitlementsJson());
      expect(ent, isNotNull);
      expect(ent!.teacherId, 't1');
      expect(ent.planSlug, 'trial');
      expect(ent.status, 'active');
      expect(ent.personalPage, isFalse);
      expect(ent.features['ai_assistant'], isTrue);
      expect(ent.features.containsKey('unknown_key'), isFalse);
      expect(ent.settings['confirmation_channel'], 'mobile');
      expect(ent.overridesApplied, ['personal_page']);
      expect(ent.states, isEmpty);
      expect(ent.unlockPlans, isEmpty);
      expect(ent.statesAvailable, isFalse);
    });

    test('شكل 0100 (مع states) ⇒ تُقرأ + statesAvailable=true', () {
      final ent = EffectiveEntitlements.tryParse(
        _entitlementsJson(withStates: true),
      );
      expect(ent, isNotNull);
      expect(ent!.states, {'personal_page': 'plan_locked'});
      expect(ent.unlockPlans, {'personal_page': 'pro'});
      expect(ent.statesAvailable, isTrue);
    });

    test('حالة مجهولة ⇒ trial؛ personal_page=true ⇒ مستحق', () {
      final ent = EffectiveEntitlements.tryParse(
        _entitlementsJson(status: 'weird')
          ..['features'] = {'personal_page': true},
      );
      expect(ent!.status, 'trial');
      expect(ent.personalPage, isTrue);
    });

    test('مشوّه ⇒ null (بلا معلّم / بلا حدود / ليس خريطة)', () {
      final noTeacher = _entitlementsJson()..remove('teacher_id');
      expect(EffectiveEntitlements.tryParse(noTeacher), isNull);
      final noLimits = _entitlementsJson()..remove('limits');
      expect(EffectiveEntitlements.tryParse(noLimits), isNull);
      expect(EffectiveEntitlements.tryParse('not-a-map'), isNull);
      expect(EffectiveEntitlements.tryParse(null), isNull);
    });
  });

  group('UsageEntry.fromJson', () {
    test('القيم المشتقة تُحسب من limit/used — الحمولة تُتجاهل', () {
      // حذف صف متزامن في الاستخدام ⇒ `remaining` من القيم الجديدة:
      // الحمولة تقول remaining=999 وat_limit=false، والصحيح 0/true.
      final entry = UsageEntry.fromJson(
        {'limit': 10, 'used': 12, 'remaining': 999, 'at_limit': false},
      );
      expect(entry.limit, 10);
      expect(entry.used, 12);
      expect(entry.remaining, 0);
      expect(entry.atLimit, isTrue);
    });

    test('مشوّه ⇒ {null, 0, null, false}', () {
      final fromString = UsageEntry.fromJson('abc');
      expect(fromString.limit, isNull);
      expect(fromString.used, 0);
      expect(fromString.remaining, isNull);
      expect(fromString.atLimit, isFalse);
      final fromNull = UsageEntry.fromJson(null);
      expect(fromNull.used, 0);
      expect(fromNull.atLimit, isFalse);
    });

    test('بلا حد ⇒ remaining null وatLimit false مهما كان used', () {
      final entry = UsageEntry.fromJson({'limit': null, 'used': 5});
      expect(entry.remaining, isNull);
      expect(entry.atLimit, isFalse);
    });
  });

  group('UsageSummary.tryParse', () {
    test('حمولة كاملة ⇒ الإدخالات الخمسة + المشتقات', () {
      final summary = UsageSummary.tryParse(_usageJson());
      expect(summary, isNotNull);
      expect(summary!.teacherId, 't1');
      expect(summary.periodMonth, DateTime(2026, 11, 1));
      expect(summary.students.remaining, 38);
      expect(summary.students.atLimit, isFalse);
      expect(summary.messagesMonth.remaining, 0);
      expect(summary.messagesMonth.atLimit, isTrue);
      expect(summary.storageMb.remaining, isNull);
      expect(summary.storageMb.atLimit, isFalse);
      expect(summary.teamMembers.remaining, 1);
      // الإدخال المفقود ⇒ بلا حد.
      expect(summary.aiMessagesMonth.limit, isNull);
      expect(summary.aiMessagesMonth.used, 0);
      expect(summary.aiMessagesMonth.atLimit, isFalse);
    });

    test('مشوّه ⇒ null (بلا معلّم / بلا شهر / ليس خريطة)', () {
      final noTeacher = _usageJson()..remove('teacher_id');
      expect(UsageSummary.tryParse(noTeacher), isNull);
      final noMonth = _usageJson()..remove('period_month');
      expect(UsageSummary.tryParse(noMonth), isNull);
      expect(UsageSummary.tryParse('not-a-map'), isNull);
      expect(UsageSummary.tryParse(null), isNull);
    });
  });

  group('PlanRepositoryImpl', () {
    test('الثلاثة يقرؤون RPCs بالأسماء والمعاملات الصحيحة', () async {
      final service = FakeSupabaseService()
        ..rpcResults['my_subscription'] = _subscriptionJson()
        ..rpcResults['effective_entitlements'] = _entitlementsJson()
        ..rpcResults['usage_summary'] = _usageJson();
      final repo = PlanRepositoryImpl(service);
      final sub = await repo.mySubscription('t1');
      expect(sub!.planSlug, 'trial');
      final ent = await repo.myEntitlements('t1');
      expect(ent!.personalPage, isFalse);
      final usage = await repo.usageSummary('t1');
      expect(usage!.students.remaining, 38);
      expect(
        service.rpcCalls.map((c) => c.name),
        ['my_subscription', 'effective_entitlements', 'usage_summary'],
      );
      expect(
        service.rpcCalls.first.params,
        {'p_teacher_id': 't1'},
      );
    });

    test('RPC يرجع null ⇒ null (بلا باقة)', () async {
      final repo = PlanRepositoryImpl(FakeSupabaseService());
      expect(await repo.mySubscription('t1'), isNull);
      expect(await repo.myEntitlements('t1'), isNull);
      expect(await repo.usageSummary('t1'), isNull);
    });

    test('صف RPC مشوّه ⇒ null (بلا استثناء)', () async {
      final service = FakeSupabaseService()
        ..rpcResults['my_subscription'] = {'bogus': true};
      final repo = PlanRepositoryImpl(service);
      expect(await repo.mySubscription('t1'), isNull);
    });

    test('غياب الـRPC (PGRST202) ⇒ null للثلاثة — لا انهيار', () async {
      final service = FakeSupabaseService()
        ..errorToThrow = AppError.fromPostgresCode('PGRST202');
      final repo = PlanRepositoryImpl(service);
      expect(await repo.mySubscription('t1'), isNull);
      expect(await repo.myEntitlements('t1'), isNull);
      expect(await repo.usageSummary('t1'), isNull);
    });

    test('خطأ الشبكة ينتشر (لا يُبتلع مع غياب الـRPC)', () async {
      final service = FakeSupabaseService()
        ..errorToThrow = AppError.network();
      final repo = PlanRepositoryImpl(service);
      await expectLater(
        repo.mySubscription('t1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'common_network_error',
          ),
        ),
      );
    });
  });

  group('FakePlanRepository', () {
    test('الافتراضي: مستحق بلا سلاج؛ بلا اشتراك/استخدام', () async {
      final fake = FakePlanRepository();
      final ent = await fake.myEntitlements('t1');
      expect(ent!.personalPage, isTrue);
      expect(ent.planSlug, isNull);
      expect(await fake.mySubscription('t1'), isNull);
      expect(await fake.usageSummary('t1'), isNull);
    });

    test('personalPage: false ⇒ مسار القفل', () async {
      final fake = FakePlanRepository(personalPage: false);
      expect((await fake.myEntitlements('t1'))!.personalPage, isFalse);
    });
  });
}
