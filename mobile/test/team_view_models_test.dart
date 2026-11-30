// اختبارات F3-T10 — فيوموديل إدارة الفريق (عقود v3.6 §9-8).
//
// يغطي: التحميل (مالك/غير مالك/حدود null)، الفحوص الودودة قبل
// الإرسال (صيغة البريد/المعرّف، «مش معرّفي/بريدي»، الحد الأقصى)،
// نجاح الدعوتين ومسح الحقل، خطوة التأكيد الثانية (إيقاف/حذف/
// إلغاء)، وخطأ الريبو ⇒ مفتاح الخطأ.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/ui/team_view_model.dart';

import 'assistant_test_fakes.dart';

List<Override> _overrides({
  FakeTeamRepository? team,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) => [
      teamRepositoryProvider.overrideWithValue(team ?? FakeTeamRepository()),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

/// ينتظر تحميل الفيوموديل (microtask + وهميات بلا تأخير).
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  test('التحميل: مالك + عضو + معلّقة + حدود 2 من 5', () async {
    final container = ProviderContainer(overrides: _overrides());
    addTearDown(container.dispose);

    // قراءة الـnotifier تُنشئ الفيوموديل وتشغّل `build()` (التحميل).
    container.read(teamViewModelProvider.notifier);
    await _settle();

    final state = container.read(teamViewModelProvider);
    expect(state.loaded, isTrue);
    expect(state.isOwner, isTrue);
    expect(state.status, isA<UiData<TeamData>>());
    expect(state.data?.members.length, 1);
    expect(state.data?.pending.length, 1);
    expect(state.data?.limits?.used, 2);
    expect(state.data?.limits?.limit, 5);
    expect(state.data?.limits?.atLimit, isFalse);
    expect(state.emailPerms, MemberPermissions.defaults);
    expect(state.idPerms, MemberPermissions.defaults);
  });

  test('غير المالك ⇒ حالة «مالك فقط» بلا بيانات', () async {
    final container = ProviderContainer(
      overrides: _overrides(
        teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
      ),
    );
    addTearDown(container.dispose);

    container.read(teamViewModelProvider.notifier);
    await _settle();

    final state = container.read(teamViewModelProvider);
    expect(state.loaded, isTrue);
    expect(state.isOwner, isFalse);
    expect(state.data, isNull);
  });

  test('استحقاقات null ⇒ بيانات بلا حدود', () async {
    final container = ProviderContainer(
      overrides: _overrides(
        team: FakeTeamRepository(entitlementsMissing: true),
      ),
    );
    addTearDown(container.dispose);

    container.read(teamViewModelProvider.notifier);
    await _settle();

    final state = container.read(teamViewModelProvider);
    expect(state.status, isA<UiData<TeamData>>());
    expect(state.data?.limits, isNull);
    expect(state.data?.members, hasLength(1));
  });

  test('خطأ التحميل ⇒ حالة خطأ', () async {
    final team = FakeTeamRepository()..errorToThrow = AppError.network();
    final container = ProviderContainer(overrides: _overrides(team: team));
    addTearDown(container.dispose);

    container.read(teamViewModelProvider.notifier);
    await _settle();

    expect(
      container.read(teamViewModelProvider).status,
      isA<UiError<TeamData>>(),
    );
  });

  test('فشل currentWorkspace() في أول تحميل ⇒ حالة خطأ بلا مالك (QA #187)',
      () async {
    final teacher = FakeTeacherRepository()
      ..workspaceError = AppError.noTeacher();
    final container = ProviderContainer(
      overrides: _overrides(teacher: teacher),
    );
    addTearDown(container.dispose);

    container.read(teamViewModelProvider.notifier);
    await _settle();

    // فشل أول تحميل قبل تحديد الملكية: `isOwner` يبقى false —
    // والـView تعرض حالة الخطأ لا «مالك فقط» (اختبار الودجت).
    final state = container.read(teamViewModelProvider);
    expect(state.status, isA<UiError<TeamData>>());
    expect(state.isOwner, isFalse);
    expect(state.loaded, isTrue);

    // إعادة المحاولة بعد زوال الخطأ ⇒ بيانات؛ وأثناء إعادة
    // التحميل `loaded` يرجع false (بلا وميض «مالك فقط»).
    teacher.workspaceError = null;
    final vm = container.read(teamViewModelProvider.notifier);
    final retry = vm.load();
    expect(container.read(teamViewModelProvider).loaded, isFalse);
    await retry;
    await _settle();

    final retried = container.read(teamViewModelProvider);
    expect(retried.status, isA<UiData<TeamData>>());
    expect(retried.isOwner, isTrue);
    expect(retried.loaded, isTrue);
  });

  group('الدعوة بالبريد', () {
    test('بريد خاطئ ⇒ مفتاح settings_email_invite_invalid', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setEmail('not-an-email');
      await vm.inviteByEmail();

      expect(
        container.read(teamViewModelProvider).emailErrorKey,
        'settings_email_invite_invalid',
      );
    });

    test('بريدي أنا ⇒ مفتاح settings_email_invite_own', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          auth: FakeAuthGateway(currentUserEmail: 'owner@example.com'),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setEmail(' Owner@Example.com ');
      await vm.inviteByEmail();

      expect(
        container.read(teamViewModelProvider).emailErrorKey,
        'settings_email_invite_own',
      );
    });

    test('عند الحد ⇒ رفض ودود بمفتاح الحد', () async {
      final container = ProviderContainer(
        overrides: _overrides(team: FakeTeamRepository(maxTeamMembers: 2)),
      );
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setEmail('fresh@ex.com');
      await vm.inviteByEmail();

      expect(
        container.read(teamViewModelProvider).emailErrorKey,
        'settings_team_limit_reached',
      );
    });

    test('نجاح: رسالة + مسح الحقل + إعادة تحميل', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setEmail('fresh@ex.com');
      await vm.inviteByEmail();
      await _settle();

      final state = container.read(teamViewModelProvider);
      expect(state.emailMessageKey, 'settings_email_invite_created');
      expect(state.email, isEmpty);
      expect(state.clearEmailNonce, greaterThan(0));
      expect(state.data?.pending.length, 2);
    });

    test('خطأ الريبو ⇒ مفتاح الخطأ', () async {
      final team = FakeTeamRepository()
        ..errorToThrow = AppError.fromPostgresCode('23505');
      final container = ProviderContainer(overrides: _overrides(team: team));
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setEmail('fresh@ex.com');
      await vm.inviteByEmail();

      // الوهمي يرمي الخطأ الخام المعرّب من الكود (23505 ⇒
      // `common_duplicate_entry`)؛ والتعيين لـpending-short
      // يعيش في `TeamRepositoryImpl` ومغطّى في اختبار الريبو.
      expect(
        container.read(teamViewModelProvider).emailErrorKey,
        'common_duplicate_entry',
      );
    });
  });

  group('الدعوة بالمعرّف', () {
    const uuid = 'bbbbbbbb-cccc-dddd-eeee-ffffffffffff';

    test('معرّف خاطئ ⇒ مفتاح settings_invite_invalid_id', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setAssistantId('not-a-uuid');
      await vm.inviteById();

      expect(
        container.read(teamViewModelProvider).idErrorKey,
        'settings_invite_invalid_id',
      );
    });

    test('معرّفي أنا ⇒ مفتاح settings_invite_own_id', () async {
      // الفحص الودود «مش معرّفي» يأتي بعد فحص الصيغة — فمعرّف
      // الجلسة نفسه لازم يكون UUID صالحًا ليصل إليه.
      const myUuid = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
      final container = ProviderContainer(
        overrides: _overrides(
          auth: FakeAuthGateway(currentUserId: myUuid),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setAssistantId(myUuid);
      await vm.inviteById();

      expect(
        container.read(teamViewModelProvider).idErrorKey,
        'settings_invite_own_id',
      );
    });

    test('نجاح: رسالة + مسح الحقل + إعادة تحميل', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      vm.setAssistantId(uuid);
      await vm.inviteById();
      await _settle();

      final state = container.read(teamViewModelProvider);
      expect(state.idMessageKey, 'settings_invite_added');
      expect(state.assistantId, isEmpty);
      expect(state.data?.members.length, 2);
    });
  });

  group('أفعال الأعضاء — خطوتا تأكيد', () {
    test('تبديل الصلاحية يعمل فورًا ويعيد التحميل', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      final member = container
          .read(teamViewModelProvider)
          .data!
          .members
          .firstWhere((m) => m.id == 'm-active-1');
      await vm.toggleMemberPerm(member, 'can_manage_students');
      await _settle();

      final updated = container
          .read(teamViewModelProvider)
          .data!
          .members
          .firstWhere((m) => m.id == 'm-active-1');
      expect(updated.permissions.canManageStudents, isFalse);
    });

    test('الإيقاف: ضغطة أولى تأكيد، وضغطة ثانية تنفيذ', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      await vm.suspend(
        container
            .read(teamViewModelProvider)
            .data!
            .members
            .firstWhere((m) => m.id == 'm-active-1'),
      );
      expect(
        container.read(teamViewModelProvider).confirmSuspendIds,
        contains('m-active-1'),
      );

      await vm.suspend(
        container
            .read(teamViewModelProvider)
            .data!
            .members
            .firstWhere((m) => m.id == 'm-active-1'),
      );
      await _settle();

      final member = container
          .read(teamViewModelProvider)
          .data!
          .members
          .firstWhere((m) => m.id == 'm-active-1');
      expect(member.status, MemberStatus.suspended);
      expect(
        container.read(teamViewModelProvider).confirmSuspendIds,
        isEmpty,
      );
    });

    test('إعادة التفعيل مباشرة بلا تأكيد', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      final member = container
          .read(teamViewModelProvider)
          .data!
          .members
          .firstWhere((m) => m.id == 'm-active-1');
      await vm.suspend(member);
      await vm.suspend(member);
      await _settle();
      await vm.reactivate(
        container
            .read(teamViewModelProvider)
            .data!
            .members
            .firstWhere((m) => m.id == 'm-active-1'),
      );
      await _settle();

      expect(
        container
            .read(teamViewModelProvider)
            .data!
            .members
            .firstWhere((m) => m.id == 'm-active-1')
            .status,
        MemberStatus.active,
      );
    });

    test('الحذف: ضغطة أولى تأكيد، وضغطة ثانية تنفيذ', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      final member = container
          .read(teamViewModelProvider)
          .data!
          .members
          .firstWhere((m) => m.id == 'm-active-1');
      await vm.remove(member);
      expect(
        container.read(teamViewModelProvider).confirmRemoveIds,
        contains('m-active-1'),
      );

      await vm.remove(member);
      await _settle();

      expect(
        container.read(teamViewModelProvider).data!.members,
        isEmpty,
      );
    });

    test('إلغاء الدعوة: ضغطة أولى تأكيد، وضغطة ثانية تنفيذ', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await _settle();

      final pending = container
          .read(teamViewModelProvider)
          .data!
          .pending
          .firstWhere((m) => m.id == 'm-pending-1');
      await vm.cancelInvite(pending);
      expect(
        container.read(teamViewModelProvider).confirmCancelIds,
        contains('m-pending-1'),
      );

      await vm.cancelInvite(pending);
      await _settle();

      expect(
        container.read(teamViewModelProvider).data!.pending,
        isEmpty,
      );
    });
  });
}
