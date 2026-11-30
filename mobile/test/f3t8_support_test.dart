import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/new_features/data/fake_new_features_service.dart';
import 'package:mister/features/new_features/data/new_features_service.dart';
import 'package:mister/features/new_features/domain/new_features.dart';
import 'package:mister/features/new_features/ui/new_features_view_model.dart';
import 'package:mister/features/support/data/fake_support_repository.dart';
import 'package:mister/features/support/data/support_repository.dart';
import 'package:mister/features/support/domain/models/support.dart';
import 'package:mister/features/support/ui/announcements_view.dart';
import 'package:mister/features/support/ui/announcements_view_model.dart';
import 'package:mister/features/support/ui/support_view.dart';
import 'package:mister/features/support/ui/support_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// اختبارات F3-T8 — الدعم وإعلانات المنصة و«ما الجديد» (عقود v3.0 §9-5).
/// محلّلات متسامحة مرآة الويب + آلة حالات التذاكر + سجل الخصائص +
/// الفيوموديلات والواجهات على الوهميات الحتمية.
final _anchor = DateTime(2026, 11, 28, 18, 30);

List<Override> _overrides({
  SupportRepository? support,
  NewFeaturesService? features,
}) =>
    [
      supportRepositoryProvider.overrideWithValue(
        support ?? FakeSupportRepository(),
      ),
      newFeaturesServiceProvider.overrideWithValue(
        features ?? FakeNewFeaturesService(),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ];

Widget _harness(
  Widget child, {
  SupportRepository? support,
  NewFeaturesService? features,
}) {
  return ProviderScope(
    overrides: _overrides(support: support, features: features),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => _anchor;
  });

  group('F3-T8 — محلّلات الدعم (مرآة الويب)', () {
    test('صف بلا id ⇒ null؛ نوع مجهول ⇒ general؛ حالة مجهولة ⇒ new', () {
      expect(
        PlatformAnnouncement.tryParse({'title': 'x'}),
        isNull,
      );
      final ann = PlatformAnnouncement.tryParse({
        'id': 'a',
        'title': 'ت',
        'body': 'ب',
        'kind': 'weird',
        'published_at': '2026-11-20T10:00:00Z',
        'created_at': '2026-11-20T10:00:00Z',
      });
      expect(ann?.kind, AnnouncementKind.general);
      final ticket = SupportTicket.tryParse({
        'id': 't',
        'subject': 'س',
        'status': 'weird',
        'message_count': -3,
        'created_at': '2026-11-25T09:00:00Z',
        'updated_at': '2026-11-25T09:00:00Z',
      });
      expect(ticket?.status, TicketStatus.newTicket);
      expect(ticket?.messageCount, 0);
    });

    test('العدد يُقصّ لأسفل؛ القيم غير العددية ⇒ 0', () {
      final ticket = SupportTicket.tryParse({
        'id': 't',
        'subject': 'س',
        'status': 'closed',
        'message_count': 2.9,
        'created_at': '2026-11-25T09:00:00Z',
        'updated_at': '2026-11-25T09:00:00Z',
      });
      expect(ticket?.messageCount, 2);
    });

    test('statusAfterReply — آلة الحالات مرآة الويب', () {
      // رد الإدارة على جديدة ⇒ بانتظار المدرّس.
      expect(
        statusAfterReply(TicketAuthorKind.admin, TicketStatus.newTicket),
        TicketStatus.waitingTeacher,
      );
      // رد المدرّس على بانتظار المدرّس ⇒ قيد المعالجة.
      expect(
        statusAfterReply(TicketAuthorKind.teacher, TicketStatus.waitingTeacher),
        TicketStatus.inProgress,
      );
      // رد الإدارة على قيد المعالجة ⇒ بانتظار المدرّس.
      expect(
        statusAfterReply(TicketAuthorKind.admin, TicketStatus.inProgress),
        TicketStatus.waitingTeacher,
      );
      // المغلقة لا تقبل ردًا ⇒ null.
      expect(
        statusAfterReply(TicketAuthorKind.teacher, TicketStatus.closed),
        isNull,
      );
      expect(
        statusAfterReply(TicketAuthorKind.admin, TicketStatus.closed),
        isNull,
      );
    });

    test('مفاتيح أسماء ARB للتسميات', () {
      expect(
        announcementKindArbKey(AnnouncementKind.maintenance),
        'support_announcement_kind_maintenance',
      );
      expect(
        ticketStatusArbKey(TicketStatus.closed),
        'support_ticket_status_closed',
      );
    });
  });

  group('F3-T8 — سجل «ما الجديد» (مرآة registry.ts)', () {
    test('السجل 4 خصائص إصدار 2.0 بمساراتها', () {
      expect(newFeaturesRegistry.length, 4);
      expect(
        newFeaturesRegistry.map((d) => d.id),
        [
          'assistant-deterministic',
          'platform-announcements',
          'support-tickets',
          'teacher-feedback',
        ],
      );
      expect(
        newFeaturesRegistry.map((d) => d.sinceVersion).toSet(),
        {'2.0'},
      );
      expect(featureById('support-tickets')?.path, '/support');
      expect(featureById('nope'), isNull);
      expect(featureForPath('/assistant?x=1')?.id, 'assistant-deterministic');
      expect(featureForPath('/nope'), isNull);
      expect(
        unseenFeatures({'assistant-deterministic'}).map((d) => d.id),
        ['platform-announcements', 'support-tickets', 'teacher-feedback'],
      );
    });

    test('خدمة «ما الجديد» الوهمية — ختم idempotent', () async {
      final service = FakeNewFeaturesService();
      expect(await service.seenIds(), isEmpty);
      await service.markSeen('support-tickets');
      await service.markSeen('support-tickets');
      expect(await service.seenIds(), {'support-tickets'});
    });
  });

  group('F3-T8 — الريبو الوهمي', () {
    test('الافتراضي إعلانان + تذكرتان؛ comingSoon ⇒ null؛ empty ⇒ []',
        () async {
      final repo = FakeSupportRepository();
      expect((await repo.myAnnouncements())?.length, 2);
      expect((await repo.myTickets('t'))?.length, 2);
      expect((await repo.ticketThread('t-1'))?.messages.length, 2);

      final soon = FakeSupportRepository(comingSoon: true);
      expect(await soon.myAnnouncements(), isNull);
      expect(await soon.myTickets('t'), isNull);
      expect(await soon.ticketThread('t-1'), isNull);

      final empty = FakeSupportRepository(empty: true);
      expect(await empty.myAnnouncements(), isEmpty);
      expect(await empty.myTickets('t'), isEmpty);
    });

    test('submitTicket يضيف تذكرة جديدة في الأعلى؛ reply يحدّث الحالة',
        () async {
      final repo = FakeSupportRepository();
      final id = await repo.submitTicket(
        const SupportTicketInput(
          teacherId: 'teacher-fixture',
          subject: 'عنوان جديد',
          body: 'تفاصيل',
        ),
      );
      expect(id, isNotEmpty);
      expect(repo.liveTickets.first.subject, 'عنوان جديد');
      expect(repo.liveTickets.first.status, TicketStatus.newTicket);

      final result = await repo.replyToTicket('t-1', 'جرّبت — لسه نفس المشكلة');
      expect(result.status, TicketStatus.inProgress);
      expect(result.authorKind, TicketAuthorKind.teacher);
      expect(repo.liveThread.status, TicketStatus.inProgress);
      expect(repo.liveThread.messages.length, 3);
      expect(repo.liveThread.messages.last.body, 'جرّبت — لسه نفس المشكلة');
    });
  });

  group('F3-T8 — الفيوموديلات', () {
    test('الإعلانات: تحميل ⇒ بيانات؛ comingSoon ⇒ UiData(null)',
        () async {
      final container = ProviderContainer(
        overrides: _overrides(),
      );
      addTearDown(container.dispose);
      // القراءة الأولى تُنشئ الفيوموديل (build يجدول التحميل)؛
      // ثم ننتظر اكتماله قبل قراءة الحالة.
      container.read(announcementsViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final state = container.read(announcementsViewModelProvider);
      expect(state, isA<UiData<List<PlatformAnnouncement>?>>());
      expect(
        (state as UiData<List<PlatformAnnouncement>?>).value?.length,
        2,
      );

      final soon = ProviderContainer(
        overrides: _overrides(
          support: FakeSupportRepository(comingSoon: true),
        ),
      );
      addTearDown(soon.dispose);
      soon.read(announcementsViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final soonState = soon.read(announcementsViewModelProvider);
      expect(
        (soonState as UiData<List<PlatformAnnouncement>?>).value,
        isNull,
      );
    });

    test('الدعم: تحميل + فتح خيط + إرسال + رد', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(supportViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      var state = container.read(supportViewModelProvider);
      expect(
        (state.tickets as UiData<List<SupportTicket>?>).value?.length,
        2,
      );

      await vm.toggleTicket('t-1');
      state = container.read(supportViewModelProvider);
      expect(state.openTicketId, 't-1');
      final thread = (state.thread as UiData<SupportTicketThread?>).value;
      expect(thread?.messages.length, 2);

      final id = await vm.submitTicket('عنوان', 'تفاصيل');
      expect(id, isNotEmpty);
      state = container.read(supportViewModelProvider);
      expect(
        (state.tickets as UiData<List<SupportTicket>?>).value?.length,
        3,
      );

      await vm.replyToTicket('t-1', 'رد جديد');
      state = container.read(supportViewModelProvider);
      final reloaded = (state.thread as UiData<SupportTicketThread?>).value;
      expect(reloaded?.messages.length, 3);
      expect(reloaded?.status, TicketStatus.inProgress);
    });

    test('«ما الجديد»: null حتى المعرفة ثم ختم تفاؤلي', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(newFeaturesViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(container.read(newFeaturesViewModelProvider), isEmpty);
      expect(vm.isUnseen('support-tickets'), isTrue);
      await vm.markSeen('support-tickets');
      expect(vm.isUnseen('support-tickets'), isFalse);
      expect(
        container.read(newFeaturesViewModelProvider),
        contains('support-tickets'),
      );
    });
  });

  group('F3-T8 — الواجهات', () {
    testWidgets('صفحة الإعلانات تعرض الإعلانين بنوعيهما', (tester) async {
      await tester.pumpWidget(_harness(const AnnouncementsView()));
      await tester.pumpAndSettle();
      expect(find.text('تحديث المنصة 2.0'), findsOneWidget);
      expect(find.text('صيانة مجدولة'), findsOneWidget);
      expect(find.text('إعلانات المنصة'), findsWidgets);
    });

    testWidgets('صفحة الإعلانات — comingSoon تعرض «قريبًا» المصممة',
        (tester) async {
      await tester.pumpWidget(
        _harness(
          const AnnouncementsView(),
          support: FakeSupportRepository(comingSoon: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('إعلانات المنصة قريباً'), findsOneWidget);
    });

    testWidgets('صفحة الدعم تعرض النموذج + التذكرتين', (tester) async {
      await tester.pumpWidget(_harness(const SupportView()));
      await tester.pumpAndSettle();
      expect(find.text('افتح تذكرة جديدة'), findsOneWidget);
      expect(find.text('مشكلة في تسجيل الحضور'), findsOneWidget);
      expect(find.text('سؤال عن الفواتير'), findsOneWidget);
      // بطاقة تعريف «ما الجديد» ظاهرة قبل الختم.
      expect(find.text('الدعم الفني من جوه التطبيق'), findsOneWidget);
    });

    testWidgets('إرسال فارغ ⇒ أخطاء تحقق العميل', (tester) async {
      await tester.pumpWidget(_harness(const SupportView()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('إرسال التذكرة'));
      await tester.tap(find.text('إرسال التذكرة'));
      await tester.pump();
      expect(find.text('اكتب عنواناً للتذكرة الأول.'), findsOneWidget);
      expect(find.text('اكتب تفاصيل المشكلة الأول.'), findsOneWidget);
    });

    testWidgets('إرسال تذكرة ⇒ توست نجاح + ظهورها في القائمة',
        (tester) async {
      await tester.pumpWidget(_harness(const SupportView()));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == 'مثال: مشكلة في تسجيل الحضور',
        ),
        'عنوان اختبار',
      );
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == 'اكتب تفاصيل المشكلة هنا…',
        ),
        'تفاصيل اختبار',
      );
      await tester.ensureVisible(find.text('إرسال التذكرة'));
      await tester.tap(find.text('إرسال التذكرة'));
      await tester.pumpAndSettle();
      expect(find.text('عنوان اختبار'), findsOneWidget);
    });

    testWidgets('فتح تذكرة يعرض الخيط؛ والرد يضيف رسالة', (tester) async {
      await tester.pumpWidget(_harness(const SupportView()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('مشكلة في تسجيل الحضور'));
      await tester.tap(find.text('مشكلة في تسجيل الحضور'));
      await tester.pumpAndSettle();
      expect(
        find.text('الحضور لا يُسجَّل في حصة المجموعة أ.'),
        findsOneWidget,
      );
      expect(find.text('جرّب تحديث الصفحة وإعادة تسجيل الحضور، وأخبرنا بالنتيجة.'), findsOneWidget);
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'اكتب ردك هنا…',
        ),
        'رد اختبار',
      );
      await tester.ensureVisible(find.text('إرسال الرد'));
      await tester.tap(find.text('إرسال الرد'));
      await tester.pumpAndSettle();
      expect(find.text('رد اختبار'), findsOneWidget);
    });

    testWidgets('ختم بطاقة التعريف يخفيها', (tester) async {
      await tester.pumpWidget(_harness(const SupportView()));
      await tester.pumpAndSettle();
      expect(find.text('الدعم الفني من جوه التطبيق'), findsOneWidget);
      await tester.tap(find.text('فهمت — جرّبها دلوقتي'));
      await tester.pumpAndSettle();
      expect(find.text('الدعم الفني من جوه التطبيق'), findsNothing);
    });
  });
}
