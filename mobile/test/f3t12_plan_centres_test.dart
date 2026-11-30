import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';
import 'package:mister/features/plan/ui/plan_view.dart';
import 'package:mister/features/plan/ui/plan_view_model.dart';
import 'package:mister/features/settings/ui/centres_view_model.dart';

import 'assistant_test_fakes.dart';

/// اشتراك تجريبي حيّ البنية (حدود الديمو 50/500/500/1/100).
Subscription _trialSubscription() => Subscription(
      teacherId: 'fake-teacher',
      planSlug: 'trial',
      planName: 'تجريبي',
      isPilot: false,
      status: 'trial',
      trialEndsAt: DateTime(2026, 12, 28, 18, 30),
      limits: const PlanLimits(
        maxStudents: 50,
        maxMessagesMonth: 500,
        maxStorageMb: 500,
        maxTeamMembers: 1,
        maxAiMessagesMonth: 100,
      ),
    );

UsageSummary _usage({int studentsUsed = 12, int teamUsed = 0}) =>
    UsageSummary(
      teacherId: 'fake-teacher',
      periodMonth: DateTime(2026, 11, 1),
      students: UsageEntry(
        limit: 50,
        used: studentsUsed,
        remaining: 50 - studentsUsed,
        atLimit: studentsUsed >= 50,
      ),
      messagesMonth: const UsageEntry(
        limit: 500,
        used: 120,
        remaining: 380,
        atLimit: false,
      ),
      storageMb: const UsageEntry(
        limit: 500,
        used: 80,
        remaining: 420,
        atLimit: false,
      ),
      teamMembers: UsageEntry(
        limit: 1,
        used: teamUsed,
        remaining: 1 - teamUsed,
        atLimit: teamUsed >= 1,
      ),
      aiMessagesMonth: const UsageEntry(
        limit: 100,
        used: 4,
        remaining: 96,
        atLimit: false,
      ),
    );

/// ريبو باقة يرمي `common_schema_missing` من كل استدعاء
/// (مهاجرات 0058/0059/0062 غير مطبّقة).
class _SchemaMissingPlanRepository implements PlanRepository {
  AppError get _error => AppError.fromPostgresCode('PGRST202');

  @override
  Future<Subscription?> mySubscription(String teacherId) async =>
      throw _error;

  @override
  Future<EffectiveEntitlements?> myEntitlements(String teacherId) async =>
      throw _error;

  @override
  Future<UsageSummary?> usageSummary(String teacherId) async => throw _error;
}

List<Override> _planOverrides({
  PlanRepository? plan,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) => [
      planRepositoryProvider.overrideWithValue(
        plan ?? FakePlanRepository(),
      ),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
    ];

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  group('formatPlanNumber — أرقام لاتينية بتجميع إنجليزي', () {
    test('صفر ووحدات بلا فاصلة', () {
      expect(formatPlanNumber(0), '0');
      expect(formatPlanNumber(7), '7');
      expect(formatPlanNumber(999), '999');
    });

    test('تجميع كل 3 أرقام', () {
      expect(formatPlanNumber(1000), '1,000');
      expect(formatPlanNumber(50000), '50,000');
      expect(formatPlanNumber(1234567), '1,234,567');
    });
  });

  group('shortCentreId — مرآة helpers.ts', () {
    test('قصير كما هو', () {
      expect(shortCentreId('abc'), 'abc');
      expect(shortCentreId('123456789012'), '123456789012');
    });

    test('uuid كامل ⇒ أول 8 + … + آخر 4', () {
      expect(
        shortCentreId('a8cfc920-dd1d-4191-8ac0-fec303b0d5bd'),
        'a8cfc920…d5bd',
      );
    });
  });

  group('inNewAccountGraceWindow — نافذة السماح 45ث', () {
    final now = DateTime(2026, 11, 28, 18, 30);

    test('بلا تاريخ ⇒ خارج النافذة', () {
      expect(
        inNewAccountGraceWindow(createdAt: null, now: now),
        isFalse,
      );
    });

    test('داخل النافذة ⇒ true', () {
      expect(
        inNewAccountGraceWindow(
          createdAt: now.subtract(const Duration(seconds: 10)),
          now: now,
        ),
        isTrue,
      );
      expect(
        inNewAccountGraceWindow(
          createdAt: now.subtract(const Duration(seconds: 44)),
          now: now,
        ),
        isTrue,
      );
    });

    test('عند الحد وبعده ⇒ false', () {
      expect(
        inNewAccountGraceWindow(
          createdAt: now.subtract(const Duration(seconds: 45)),
          now: now,
        ),
        isFalse,
      );
      expect(
        inNewAccountGraceWindow(
          createdAt: now.subtract(const Duration(minutes: 5)),
          now: now,
        ),
        isFalse,
      );
    });

    test('تاريخ مستقبلي (انزياح ساعة) ⇒ false', () {
      expect(
        inNewAccountGraceWindow(
          createdAt: now.add(const Duration(seconds: 5)),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('currentTeacherIdProvider — نافذة السماح', () {
    test('مساحة موجودة: ترجع المعرّف فورًا', () async {
      final container = ProviderContainer(overrides: _planOverrides());
      addTearDown(container.dispose);
      expect(
        await container.read(currentTeacherIdProvider.future),
        'fake-teacher',
      );
    });

    test('خارج النافذة: noTeacher فورًا بلا إعادة', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(
            errorToThrow: AppError.noTeacher(),
          ),
          auth: FakeAuthGateway(
            currentUserCreatedAt:
                DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        ),
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(currentTeacherIdProvider.future),
        throwsA(
          isA<AppError>().having(
            (AppError e) => e.kind,
            'kind',
            AppErrorKind.noTeacher,
          ),
        ),
      );
    });

    test('داخل النافذة: إعادة محاولة ثم نجاح', () async {
      // بلا fake_async: الحساب عُمره 44ث عند أول قراءة (داخل
      // النافذة) فيفشل، وبعد استطلاع 1.2ث ينجح — زمن حقيقي ~1.2ث.
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(failCurrentWorkspaceTimes: 1),
          auth: FakeAuthGateway(
            currentUserCreatedAt:
                DateTime.now().subtract(const Duration(seconds: 44)),
          ),
        ),
      );
      addTearDown(container.dispose);
      expect(
        await container.read(currentTeacherIdProvider.future),
        'fake-teacher',
      );
    });
  });

  group('PlanViewModel', () {
    test('مالك + اشتراك تجريبي + استخدام: حدود واستخدام وعند الحد', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          plan: FakePlanRepository(
            subscription: _trialSubscription(),
            usage: _usage(teamUsed: 1),
            overridesApplied: const ['demo-override'],
          ),
        ),
      );
      addTearDown(container.dispose);
      container.read(planViewModelProvider.notifier);
      await _settle();
      final state = container.read(planViewModelProvider);
      expect(state, isA<UiData<PlanData>>());
      final data = (state as UiData<PlanData>).value;
      expect(data.isOwner, isTrue);
      expect(data.subscription?.planName, 'تجريبي');
      expect(data.subscription?.status, 'trial');
      expect(data.limits.maxStudents, 50);
      expect(data.limits.maxTeamMembers, 1);
      expect(data.usage?.students.used, 12);
      expect(data.anyAtLimit, isTrue);
      expect(data.hasOverride, isTrue);
    });

    test('مالك بلا اشتراك ⇒ حالة «لا باقة» (subscription null)', () async {
      final container = ProviderContainer(overrides: _planOverrides());
      addTearDown(container.dispose);
      container.read(planViewModelProvider.notifier);
      await _settle();
      final state = container.read(planViewModelProvider);
      expect(state, isA<UiData<PlanData>>());
      final data = (state as UiData<PlanData>).value;
      expect(data.isOwner, isTrue);
      expect(data.subscription, isNull);
    });

    test('غير المالك ⇒ مالك فقط بلا أي استدعاء للباقة', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          plan: FakePlanRepository(subscription: _trialSubscription()),
          auth: FakeAuthGateway(currentUserId: 'other-uid'),
        ),
      );
      addTearDown(container.dispose);
      container.read(planViewModelProvider.notifier);
      await _settle();
      final state = container.read(planViewModelProvider);
      expect(state, isA<UiData<PlanData>>());
      final data = (state as UiData<PlanData>).value;
      expect(data.isOwner, isFalse);
      // لو استُدعيت الباقة لظهر الاشتراك — غيابه يثبت عدم الاستدعاء.
      expect(data.subscription, isNull);
    });

    test('غياب السكيما ⇒ «لا باقة» بأدب لا خطأ', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(plan: _SchemaMissingPlanRepository()),
      );
      addTearDown(container.dispose);
      container.read(planViewModelProvider.notifier);
      await _settle();
      final state = container.read(planViewModelProvider);
      expect(state, isA<UiData<PlanData>>());
      expect((state as UiData<PlanData>).value.subscription, isNull);
    });

    test('بلا مدرّس ⇒ UiError بنوع noTeacher', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(
            errorToThrow: AppError.noTeacher(),
          ),
        ),
      );
      addTearDown(container.dispose);
      container.read(planViewModelProvider.notifier);
      await _settle();
      final state = container.read(planViewModelProvider);
      expect(state, isA<UiError<PlanData>>());
      expect(
        (state as UiError<PlanData>).error.kind,
        AppErrorKind.noTeacher,
      );
    });
  });

  group('CentresViewModel', () {
    Teacher membershipTeacher() => Teacher(
          id: 'member-teacher-a1b2c3d4e5f6',
          ownerUserId: 'other-uid',
          displayName: 'سنتر آخر',
          createdAt: DateTime(2026, 11, 28),
          updatedAt: DateTime(2026, 11, 28),
        );

    test('تقسيم مملوكة/عضويات + النشط', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(
            extraWorkspaces: [membershipTeacher()],
          ),
        ),
      );
      addTearDown(container.dispose);
      container.read(centresViewModelProvider.notifier);
      await _settle();
      final state = container.read(centresViewModelProvider);
      expect(state.status, isA<UiData<CentresData>>());
      final data = (state.status as UiData<CentresData>).value;
      expect(data.owned.length, 1);
      expect(data.owned.first.id, 'fake-teacher');
      expect(data.memberships.length, 1);
      expect(data.memberships.first.id, 'member-teacher-a1b2c3d4e5f6');
      expect(data.activeId, 'fake-teacher');
    });

    test('بلا مساحة نشطة ⇒ activeId null والقوائم تتحمّل', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(failCurrentWorkspaceTimes: 1),
        ),
      );
      addTearDown(container.dispose);
      container.read(centresViewModelProvider.notifier);
      await _settle();
      final state = container.read(centresViewModelProvider);
      expect(state.status, isA<UiData<CentresData>>());
      final data = (state.status as UiData<CentresData>).value;
      expect(data.activeId, isNull);
      expect(data.owned.length, 1);
    });

    test('إنشاء باسم فارغ ⇒ false بلا نداء', () async {
      final container = ProviderContainer(overrides: _planOverrides());
      addTearDown(container.dispose);
      final vm = container.read(centresViewModelProvider.notifier);
      expect(await vm.create('   '), isFalse);
    });

    test('إنشاء ناجح ⇒ true', () async {
      final container = ProviderContainer(overrides: _planOverrides());
      addTearDown(container.dispose);
      final vm = container.read(centresViewModelProvider.notifier);
      expect(await vm.create('سنتر جديد'), isTrue);
      expect(container.read(centresViewModelProvider).error, isNull);
    });

    test('خطأ إنشاء ⇒ false + error محفوظ', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(
            errorToThrow: AppError.unknown(),
          ),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(centresViewModelProvider.notifier);
      expect(await vm.create('سنتر جديد'), isFalse);
      expect(container.read(centresViewModelProvider).error, isNotNull);
    });

    test('تبديل ناجح ⇒ true', () async {
      final container = ProviderContainer(overrides: _planOverrides());
      addTearDown(container.dispose);
      final vm = container.read(centresViewModelProvider.notifier);
      expect(await vm.switchTo('fake-teacher'), isTrue);
    });

    test('خطأ تبديل ⇒ false + error محفوظ', () async {
      final container = ProviderContainer(
        overrides: _planOverrides(
          teacher: FakeTeacherRepository(
            errorToThrow: AppError.unknown(),
          ),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(centresViewModelProvider.notifier);
      expect(await vm.switchTo('fake-teacher'), isFalse);
      expect(container.read(centresViewModelProvider).error, isNotNull);
    });
  });
}
