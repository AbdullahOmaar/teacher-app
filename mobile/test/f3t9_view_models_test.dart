import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/enrol/ui/enrol_view_model.dart';
import 'package:mister/features/feedback/data/fake_teacher_feedback_repository.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/ui/feedback_view_model.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';

import 'assistant_test_fakes.dart';
import 'f3t9_test_fakes.dart';

/// اختبارات F3-T9 — الفيوموديلات على الوهميات الحتمية
/// (عقود v3.0 §9-6/§9-7).

List<Override> _overrides({
  FakeTeacherFeedbackRepository? feedback,
  FakeEnrolRepository? enrol,
  FakeEnrolShareService? share,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) =>
    [
      teacherFeedbackRepositoryProvider.overrideWithValue(
        feedback ?? FakeTeacherFeedbackRepository(),
      ),
      enrolRepositoryProvider.overrideWithValue(
        enrol ?? FakeEnrolRepository(),
      ),
      enrolShareServiceProvider.overrideWithValue(
        share ?? FakeEnrolShareService(),
      ),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

/// ينتظر تحميل الفيوموديل (microtask + تأخير الوهمي 250ms).
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  group('FeedbackViewModel', () {
    test('تحميل مالك: 3 ملاحظات + غير مقروءة 1 + الكاتب «أنت»/«عضو»',
        () async {
      final repo = FakeTeacherFeedbackRepository(
        rows: [
          TeacherFeedbackRow(
            id: 'fb-1',
            teacherId: FakeDatabase.teacherId,
            authorUserId: 'owner-uid',
            kind: FeedbackKind.problem,
            body: 'مشكلة من المالك نفسه.',
            status: FeedbackStatus.new_,
            createdAt: DateTime.utc(2026, 11, 28, 16, 30),
            updatedAt: DateTime.utc(2026, 11, 28, 16, 30),
          ),
          TeacherFeedbackRow(
            id: 'fb-2',
            teacherId: FakeDatabase.teacherId,
            authorUserId: 'assistant-1',
            kind: FeedbackKind.praise,
            body: 'إشادة من مساعد.',
            status: FeedbackStatus.read,
            createdAt: DateTime.utc(2026, 11, 28, 12, 30),
            updatedAt: DateTime.utc(2026, 11, 28, 12, 30),
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      container.read(feedbackViewModelProvider.notifier);
      await _settle();
      final state = container.read(feedbackViewModelProvider);
      expect(state.status, isA<UiData<List<TeacherFeedbackRow>>>());
      expect(state.isOwner, isTrue);
      expect(state.items, hasLength(2));
      expect(state.unreadCount, 1);
      expect(state.isOwnRow(state.items.first), isTrue);
      expect(state.isOwnRow(state.items.last), isFalse);
    });

    test('تحديد كمقروءة: الحالة تتغير والعدّاد ينزل لـ0', () async {
      final repo = FakeTeacherFeedbackRepository();
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(feedbackViewModelProvider.notifier);
      await _settle();
      expect(container.read(feedbackViewModelProvider).unreadCount, 1);
      final row = container
          .read(feedbackViewModelProvider)
          .items
          .firstWhere((r) => r.status == FeedbackStatus.new_);
      await vm.setStatus(row, FeedbackStatus.read);
      final after = container.read(feedbackViewModelProvider);
      expect(after.unreadCount, 0);
      expect(
        after.items.firstWhere((r) => r.id == row.id).status,
        FeedbackStatus.read,
      );
      expect(
        repo.statusChanges,
        contains((id: row.id, status: FeedbackStatus.read)),
      );
    });

    test('إغلاق ملاحظة مقروءة', () async {
      final repo = FakeTeacherFeedbackRepository();
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(feedbackViewModelProvider.notifier);
      await _settle();
      final row = container
          .read(feedbackViewModelProvider)
          .items
          .firstWhere((r) => r.status == FeedbackStatus.read);
      await vm.setStatus(row, FeedbackStatus.closed);
      expect(
        container
            .read(feedbackViewModelProvider)
            .items
            .firstWhere((r) => r.id == row.id)
            .status,
        FeedbackStatus.closed,
      );
    });

    test('غير مالك: بلا قائمة + عدّاد 0', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
        ),
      );
      addTearDown(container.dispose);
      container.read(feedbackViewModelProvider.notifier);
      await _settle();
      final state = container.read(feedbackViewModelProvider);
      expect(state.isOwner, isFalse);
      expect(state.items, isEmpty);
      expect(state.unreadCount, 0);
    });

    test('إرسال مالك: يُسجَّل + يظهر أول القائمة + العدّاد يزيد', () async {
      final repo = FakeTeacherFeedbackRepository();
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(feedbackViewModelProvider.notifier);
      await _settle();
      expect(container.read(feedbackViewModelProvider).unreadCount, 1);
      final ok = await vm.submit(
        FeedbackKind.problem,
        'ملاحظة جديدة من الاختبار.',
      );
      expect(ok, isTrue);
      expect(
        repo.submitted.single,
        (
          kind: FeedbackKind.problem,
          body: 'ملاحظة جديدة من الاختبار.',
        ),
      );
      final after = container.read(feedbackViewModelProvider);
      expect(after.submitting, isFalse);
      expect(after.items, hasLength(4));
      expect(after.items.first.body, 'ملاحظة جديدة من الاختبار.');
      expect(after.items.first.status, FeedbackStatus.new_);
      expect(after.items.first.authorUserId, 'owner-uid');
      expect(after.unreadCount, 2);
    });

    test('إرسال مساعد: يُسجَّل بلا قائمة', () async {
      final repo = FakeTeacherFeedbackRepository();
      final container = ProviderContainer(
        overrides: _overrides(
          feedback: repo,
          teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(feedbackViewModelProvider.notifier);
      await _settle();
      expect(container.read(feedbackViewModelProvider).isOwner, isFalse);
      final ok = await vm.submit(
        FeedbackKind.suggestion,
        'اقتراح من مساعد.',
      );
      expect(ok, isTrue);
      expect(repo.submitted.single.body, 'اقتراح من مساعد.');
      final after = container.read(feedbackViewModelProvider);
      expect(after.items, isEmpty);
      expect(after.unreadCount, 0);
    });

    test('فشل الإرسال ⇒ false + errorKey ولا تتغير القائمة', () async {
      final repo = FakeTeacherFeedbackRepository();
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(feedbackViewModelProvider.notifier);
      await _settle();
      repo.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'feedback_send_error',
      );
      final ok = await vm.submit(FeedbackKind.praise, 'شكرًا.');
      expect(ok, isFalse);
      final state = container.read(feedbackViewModelProvider);
      expect(state.errorKey, 'feedback_send_error');
      expect(state.submitting, isFalse);
      expect(state.items, hasLength(3));
      expect(repo.submitted, isEmpty);
    });

    test('فشل القراءة ⇒ حالة خطأ بمفتاح القائمة', () async {
      final repo = FakeTeacherFeedbackRepository()
        ..errorToThrow = const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'feedback_list_error',
        );
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      container.read(feedbackViewModelProvider.notifier);
      await _settle();
      final state = container.read(feedbackViewModelProvider);
      expect(state.status, isA<UiError<List<TeacherFeedbackRow>>>());
      final error = (state.status as UiError).error;
      expect(error.arbKey, 'feedback_list_error');
    });

    test('فشل تغيير الحالة ⇒ errorKey ولا تتغير القائمة', () async {
      final repo = FakeTeacherFeedbackRepository();
      final container = ProviderContainer(
        overrides: _overrides(feedback: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(feedbackViewModelProvider.notifier);
      await _settle();
      repo.errorToThrow = const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'feedback_status_error',
      );
      final row = container.read(feedbackViewModelProvider).items.first;
      await vm.setStatus(row, FeedbackStatus.closed);
      final state = container.read(feedbackViewModelProvider);
      expect(state.errorKey, 'feedback_status_error');
      expect(
        state.items.firstWhere((r) => r.id == row.id).status,
        row.status,
      );
    });
  });

  group('EnrolViewModel', () {
    test('تحميل مالك: رابط مفعّل + اسم المركز من الإعدادات', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      container.read(enrolViewModelProvider.notifier);
      await _settle();
      final state = container.read(enrolViewModelProvider);
      expect(state.status, isA<UiData<EnrolmentLink?>>());
      expect(state.isOwner, isTrue);
      expect(state.link, isNotNull);
      expect(state.link!.enabled, isTrue);
      expect(state.centreName, 'سنتر النور التعليمي');
      expect(state.rawLink, isNull);
    });

    test('بلا رابط: الحالة null وزر الإنشاء متاح', () async {
      final repo = FakeEnrolRepository()..link = null;
      final container = ProviderContainer(
        overrides: _overrides(enrol: repo),
      );
      addTearDown(container.dispose);
      container.read(enrolViewModelProvider.notifier);
      await _settle();
      final state = container.read(enrolViewModelProvider);
      expect(state.link, isNull);
      expect(state.isOwner, isTrue);
    });

    test('إنشاء رابط: رابط كامل + رابط مركز + توست الإنشاء', () async {
      final repo = FakeEnrolRepository()..link = null;
      final container = ProviderContainer(
        overrides: _overrides(enrol: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(enrolViewModelProvider.notifier);
      await _settle();
      await vm.generate(isRegen: false);
      final state = container.read(enrolViewModelProvider);
      expect(state.rawLink, 'https://teacher-app-prod.pages.dev/book?t=fake-token');
      expect(
        state.centreLink,
        'https://teacher-app-prod.pages.dev/centre?t=fake-token',
      );
      expect(state.link, isNotNull);
      expect(state.messageKey, 'enrol_card_created_toast');
      expect(repo.generateCalls, 1);
    });

    test('تجديد: تأكيد خطوتين + توست التجديد', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(enrolViewModelProvider.notifier);
      await _settle();
      expect(container.read(enrolViewModelProvider).confirmRegen, isFalse);
      vm.requestRegen();
      expect(container.read(enrolViewModelProvider).confirmRegen, isTrue);
      vm.cancelRegen();
      expect(container.read(enrolViewModelProvider).confirmRegen, isFalse);
      vm.requestRegen();
      await vm.generate(isRegen: true);
      final state = container.read(enrolViewModelProvider);
      expect(state.confirmRegen, isFalse);
      expect(state.messageKey, 'enrol_card_regenerated_toast');
      expect(state.rawLink, isNotNull);
    });

    test('إيقاف/تفعيل: الحالة تتبدل + توست التبديل', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(enrolViewModelProvider.notifier);
      await _settle();
      await vm.setEnabled(false);
      var state = container.read(enrolViewModelProvider);
      expect(state.link!.enabled, isFalse);
      expect(state.messageKey, 'enrol_card_disabled_toast');
      await vm.setEnabled(true);
      state = container.read(enrolViewModelProvider);
      expect(state.link!.enabled, isTrue);
      expect(state.messageKey, 'enrol_card_enabled_toast');
    });

    test('مشاركة: النص يصل لخدمة المشاركة', () async {
      final share = FakeEnrolShareService();
      final container = ProviderContainer(
        overrides: _overrides(share: share),
      );
      addTearDown(container.dispose);
      final vm = container.read(enrolViewModelProvider.notifier);
      await _settle();
      await vm.share('https://teacher-app-prod.pages.dev/book?t=x');
      expect(share.shared.single, contains('/book?t=x'));
    });

    test('مشاركة واتساب: رابط wa.me بنص الرسالة', () async {
      final share = FakeEnrolShareService();
      final container = ProviderContainer(
        overrides: _overrides(share: share),
      );
      addTearDown(container.dispose);
      final vm = container.read(enrolViewModelProvider.notifier);
      await _settle();
      await vm.shareWhatsApp(
        'احجز مكانك في سنتر النور من صفحة الحجز دي: https://teacher-app-prod.pages.dev/book?t=x',
      );
      expect(share.shared.single, startsWith('https://wa.me/?text='));
      expect(
        Uri.decodeComponent(share.shared.single.split('text=').last),
        contains('سنتر النور'),
      );
    });

    test('غير مالك: isOwner false وبلا رابط', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
        ),
      );
      addTearDown(container.dispose);
      container.read(enrolViewModelProvider.notifier);
      await _settle();
      final state = container.read(enrolViewModelProvider);
      expect(state.isOwner, isFalse);
      expect(state.link, isNull);
    });

    test('فشل التوليد ⇒ errorKey', () async {
      final repo = FakeEnrolRepository()
        ..link = null
        ..errorToThrow = const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'enrol_card_create_error',
        );
      final container = ProviderContainer(
        overrides: _overrides(enrol: repo),
      );
      addTearDown(container.dispose);
      final vm = container.read(enrolViewModelProvider.notifier);
      await _settle();
      await vm.generate(isRegen: false);
      final state = container.read(enrolViewModelProvider);
      expect(state.errorKey, 'enrol_card_create_error');
      expect(state.rawLink, isNull);
    });
  });
}
