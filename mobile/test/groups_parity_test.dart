import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/auth/data/fake_auth_gateway.dart';
import 'package:mister/features/auth/data/fake_teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/groups/domain/group_slots.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/domain/session_resync.dart';
import 'package:mister/features/groups/domain/star_cheer.dart';
import 'package:mister/features/groups/ui/enroll_student_sheet.dart';
import 'package:mister/features/groups/ui/group_booking_link_card.dart';
import 'package:mister/features/groups/ui/group_form_sheet.dart';
import 'package:mister/features/groups/ui/group_members_view.dart';
import 'package:mister/features/groups/ui/groups_list_view.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Group _group({
  String id = 'gx',
  String name = 'مجموعة اختبار',
  List<GroupSlot>? slots,
  String? assistantName,
  int? capacity,
  List<String> links = const [],
  DateTime? archivedAt,
}) {
  final created = DateTime(2026, 1, 5, 9);
  return Group(
    id: id,
    teacherId: 'fake-teacher',
    name: name,
    billingType: BillingType.monthlyFixed,
    price: 400,
    days: const [6, 1],
    startTime: '16:00:00',
    durationMinutes: 90,
    capacity: capacity,
    assistantName: assistantName,
    links: links,
    slots: slots,
    archivedAt: archivedAt,
    createdAt: created,
    updatedAt: created,
  );
}

List<Override> _overrides({
  FakeEnrolRepository? enrol,
  FakeTeacherRepository? teachers,
  FakeAuthGateway? auth,
}) =>
    [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      teacherRepositoryProvider
          .overrideWithValue(teachers ?? FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      enrolRepositoryProvider.overrideWithValue(enrol ?? FakeEnrolRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child, {List<Override>? overrides}) {
  return ProviderScope(
    overrides: overrides ?? _overrides(),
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
  group('مواعيد المجموعة (slots.ts)', () {
    test('تفسير slots الصالحة مع قص الوقت، والسقوط للمرايا عند الفراغ', () {
      final parsed = parseGroupSlots(
        [
          {'day': 6, 'start_time': '16:00:00', 'duration_minutes': 90},
          {'day': 9, 'start_time': '16:00', 'duration_minutes': 90},
          {'day': 1, 'start_time': 'bad', 'duration_minutes': 90},
        ],
        days: const [0],
        startTime: '10:00:00',
        durationMinutes: 60,
      );
      expect(parsed, hasLength(1));
      expect(parsed.first.startTime, '16:00');

      final legacy = parseGroupSlots(
        null,
        days: const [3, 0],
        startTime: '18:00:00',
        durationMinutes: 120,
      );
      expect(legacy.map((s) => s.day), [0, 3]);
      expect(legacy.first.startTime, '18:00');
    });

    test('المرايا: أيام فريدة مرتبة وأول موعد بعد ترتيب اليوم/الوقت', () {
      final mirrors = slotsToMirrors(const [
        GroupSlot(day: 1, startTime: '18:00', durationMinutes: 60),
        GroupSlot(day: 6, startTime: '16:00', durationMinutes: 90),
        GroupSlot(day: 1, startTime: '10:00', durationMinutes: 45),
      ]);
      expect(mirrors.days, [1, 6]);
      expect(mirrors.startTime, '10:00');
      expect(mirrors.durationMinutes, 45);
      expect(slotsToMirrors(const []).startTime, '15:00');
    });

    test('مشاكل التحقق: فارغ/وقت/مدة قصيرة/مدة طويلة', () {
      expect(slotProblem(const []), SlotProblem.empty);
      expect(
        slotProblem(const [
          GroupSlot(day: 0, startTime: '', durationMinutes: 60),
        ]),
        SlotProblem.time,
      );
      expect(
        slotProblem(const [
          GroupSlot(day: 0, startTime: '15:00', durationMinutes: 15),
        ]),
        SlotProblem.duration,
      );
      expect(
        slotProblem(const [
          GroupSlot(day: 0, startTime: '15:00', durationMinutes: 6060),
        ]),
        SlotProblem.durationMax,
      );
      expect(
        slotProblem(const [
          GroupSlot(day: 0, startTime: '15:00', durationMinutes: 480),
        ]),
        isNull,
      );
    });

    test('التداخل والتعارض مع استبعاد المجموعة المعدّلة', () {
      const a = GroupSlot(day: 6, startTime: '16:00', durationMinutes: 90);
      const b = GroupSlot(day: 6, startTime: '17:00', durationMinutes: 60);
      const c = GroupSlot(day: 6, startTime: '17:30', durationMinutes: 60);
      expect(slotsOverlap(a, b), isTrue);
      expect(slotsOverlap(a, c), isFalse);

      final other = _group(id: 'other', name: 'أخرى', slots: const [b]);
      final self = _group(id: 'self', slots: const [a]);
      final conflicts =
          findGroupConflicts([other, self], const [a], excludeId: 'self');
      expect(conflicts, hasLength(1));
      expect(conflicts.first.groupName, 'أخرى');
      expect(conflicts.first.time, '17:00');
    });

    test('اسم المساعد بلا بادئة مكررة + رابط آمن + تنظيف نص', () {
      expect(displayAssistantName('مساعد: مساعد: أستاذة منى'), 'أستاذة منى');
      expect(displayAssistantName('أستاذ سامح'), 'أستاذ سامح');
      expect(safeExternalUrl('https://example.com/x'), isNotNull);
      expect(safeExternalUrl('javascript:alert(1)'), isNull);
      expect(safeExternalUrl('مش رابط'), isNull);
      expect(cleanText('  أحمد   محمد '), 'أحمد محمد');
    });

    test('Group.fromJson يقرأ slots وGroupInput يشتق المرايا وينظف', () {
      final g = Group.fromJson({
        'id': 'g',
        'teacher_id': 't',
        'name': 'م',
        'billing_type': 'monthly_fixed',
        'price': 100,
        'days': [6],
        'start_time': '16:00:00',
        'duration_minutes': 90,
        'slots': [
          {'day': 1, 'start_time': '10:00:00', 'duration_minutes': 45},
        ],
        'room': null,
        'capacity': null,
        'assistant_name': null,
        'links': <String>[],
        'archived_at': null,
        'created_at': '2026-01-05T09:00:00.000',
        'updated_at': '2026-01-05T09:00:00.000',
      });
      expect(g.slots.single.day, 1);

      const input = GroupInput(
        name: '  فيزياء   3 ثانوي ',
        billingType: BillingType.monthlyFixed,
        price: 400,
        days: [6],
        startTime: '16:00',
        durationMinutes: 90,
        slots: [
          GroupSlot(day: 6, startTime: '16:00', durationMinutes: 90),
          GroupSlot(day: 1, startTime: '10:00', durationMinutes: 45),
        ],
      );
      final json = input.toJson('t');
      expect(json['name'], 'فيزياء 3 ثانوي');
      expect(json['days'], [1, 6]);
      expect(json['start_time'], '10:00');
      expect((json['slots'] as List), hasLength(2));
      expect(
        input.toJson('t', includeSlots: false).containsKey('slots'),
        isFalse,
      );
    });
  });

  group('احتفال النجمة (starCheer.ts)', () {
    test('المحطات المحققة واختيار الأعلى بلا تكرار', () {
      final reached = reachedMilestones(students: 26, sessions: 12);
      expect(
        reached.map((m) => m.id),
        ['students-10', 'students-25', 'sessions-10'],
      );
      expect(pickStarCelebration(reached, {})?.id, 'students-25');
      // تعادل 10/10: طلاباً قبل حصصاً كما الويب.
      expect(
        pickStarCelebration(reached, {'students-25'})?.id,
        'students-10',
      );
      expect(reachedMilestones(students: null, sessions: null), isEmpty);
      expect(
        starCheerStorageKey('t', 'g'),
        'teacher-app-star-cheer:t:g',
      );
    });
  });

  group('إعادة مزامنة الحصص (sessionResync.ts)', () {
    test('مطابقة الموعد وتصنيف القديم بأثره بترتيب الويب', () {
      const slots = [
        GroupSlot(day: 6, startTime: '16:00', durationMinutes: 90),
      ];
      // 2026-11-28 سبت.
      const matching = SessionLite(
        id: 's1',
        sessionDate: '2026-11-28',
        startTime: '16:00:00',
        durationMinutes: 90,
        status: 'scheduled',
      );
      const staleAttended = SessionLite(
        id: 's2',
        sessionDate: '2026-11-30',
        startTime: '16:00:00',
        durationMinutes: 90,
        status: 'scheduled',
      );
      const staleClean = SessionLite(
        id: 's3',
        sessionDate: '2026-12-01',
        startTime: '16:00:00',
        durationMinutes: 90,
        status: 'scheduled',
      );
      expect(sessionMatchesSlots(matching, slots), isTrue);
      expect(sessionMatchesSlots(staleClean, slots), isFalse);
      final classified = classifyStaleSessions(
        [staleAttended, staleClean],
        withAttendance: {'s2'},
        withNotification: const {},
      );
      expect(classified.kept.single.why, KeptWhy.attendance);
      expect(classified.untouched.single.id, 's3');
    });

    test('نافذة التوليد ونهاية الشهر', () {
      expect(
        generationWindowMonths(DateTime(2026, 12, 10)),
        ['2026-11-01', '2026-12-01', '2027-01-01'],
      );
      expect(monthEndStr('2026-12-01'), '2026-12-31');
      expect(todayStr(DateTime(2026, 12, 10)), '2026-12-10');
    });
  });

  group('بصمة وحذف وانتظار (وهمي)', () {
    test('canDelete لمجموعة فارغة فقط والانتظار لا يمنع', () {
      const empty = GroupFootprint(
        enrollmentCount: 0,
        sessionCount: 0,
        invoiceCount: 0,
        assessmentCount: 0,
        waitlistCount: 3,
      );
      expect(empty.canDelete, isTrue);
      const busy = GroupFootprint(
        enrollmentCount: 1,
        sessionCount: 0,
        invoiceCount: 0,
        assessmentCount: 0,
        waitlistCount: 0,
      );
      expect(busy.canDelete, isFalse);
    });

    test('إضافة انتظار برقم غير صالح تُرفض بمفتاح الويب', () async {
      final repo = FakeGroupsRepository();
      await expectLater(
        repo.addWaitlistEntry(
          'fake-teacher',
          'g1',
          const WaitlistInput(name: 'منتظر', phone: '12345'),
        ),
        throwsA(
          isA<AppError>()
              .having((e) => e.arbKey, 'arbKey', 'groups_wl_phone_error'),
        ),
      );
    });

    test('رابط حجز المجموعة نفس رمز السنتر + g', () {
      expect(
        buildGroupEnrolLink('https://x.example', 'tok', 'g1'),
        'https://x.example/book?t=tok&g=g1',
      );
    });

    test('تنسيق المال ويوم/شهر كما الويب', () {
      final l10n = lookupAppLocalizations(const Locale('ar'));
      expect(formatMoney(l10n, 1250), '1,250 ج');
      expect(formatDayMonth(l10n, '2026-11-15'), '15 نوفمبر');
    });
  });

  group('ودجتات المزامنة', () {
    testWidgets('بطاقة القائمة: مساعد بسطر مستقل ومواعيد وقاعة وسعة',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(const GroupsListView()));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      expect(find.text('مساعد: أستاذ سامح'), findsOneWidget);
      expect(find.textContaining('قاعة 2'), findsWidgets);
      expect(find.textContaining('السبت'), findsWidgets);
      expect(find.byType(LinearProgressIndicator), findsWidgets);
    });

    testWidgets('نموذج إنشاء: سعر فارغ خطأ حقل وموعد ثانٍ يُضاف',
        (tester) async {
      tester.view.physicalSize = const Size(375, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(const GroupFormSheet(groups: [])),
      );
      await tester.pump();
      expect(find.text('الموعد 1'), findsOneWidget);
      await tester.tap(find.text('إضافة موعد آخر'));
      await tester.pump();
      expect(find.text('الموعد 2'), findsOneWidget);
      await tester.ensureVisible(find.text('حفظ'));
      await tester.tap(find.text('حفظ'));
      await tester.pump();
      expect(find.text('السعر مطلوب'), findsOneWidget);
      expect(find.text('اسم المجموعة إلزامي'), findsOneWidget);
    });

    testWidgets('نموذج تعديل: تغيير السعر يظهر ملحوظة المستقبلي فقط',
        (tester) async {
      tester.view.physicalSize = const Size(375, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(GroupFormSheet(initial: _group(), groups: [_group()])),
      );
      await tester.pump();
      expect(find.text('تعديل مجموعة'), findsOneWidget);
      final priceField = find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == '400',
      );
      await tester.enterText(priceField, '450');
      await tester.pump();
      expect(
        find.textContaining('السعر الجديد يسري على الفواتير القادمة فقط'),
        findsOneWidget,
      );
    });

    testWidgets('التفاصيل: روستر بسعر فعلي بلا كود ومنطقة خطر محجوبة',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(375, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(const GroupMembersView(groupId: 'g1')),
      );
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.textContaining('السعر الفعلي'), findsWidgets);
      expect(find.textContaining('ST1001XY'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('منطقة الخطر'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('منطقة الخطر'), findsOneWidget);
      expect(find.textContaining('الحذف النهائي غير متاح'), findsOneWidget);
    });

    testWidgets('تسجيل موجود: يستبعد المسجلين من الخيارات', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          EnrollStudentSheet(
            group: _group(id: 'g1'),
            excludeStudentIds: const {'s1', 's2', 's3', 's4', 's5', 's6'},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      // s7 مسجل في g3 لا g1 فيظهر؛ s1 مستبعد فلا يظهر.
      expect(find.textContaining('سارة عبدالله حسن'), findsWidgets);
      expect(find.textContaining('أحمد محمد علي'), findsNothing);
    });

    testWidgets('بطاقة رابط الحجز بلا رابط سنتر تعرض مسار الإعدادات',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          const GroupBookingLinkCard(
            groupId: 'g1',
            groupName: 'فيزياء',
            archived: false,
          ),
          overrides: _overrides(enrol: FakeEnrolRepository(link: null)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('رابط حجز المجموعة'), findsOneWidget);
      expect(find.text('فتح إعدادات صفحة الحجز'), findsOneWidget);
    });

    testWidgets('مساعد بلا صلاحية تشغيلية يرى بطاقة لا صلاحية', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final member = TeacherMember(
        id: 'm1',
        teacherId: 'fake-teacher',
        userId: 'assistant-uid',
        role: MemberRole.assistant,
        permissions: const MemberPermissions(),
        status: MemberStatus.active,
        createdAt: DateTime(2026, 1, 5),
        updatedAt: DateTime(2026, 1, 5),
      );
      await tester.pumpWidget(
        _harness(
          const GroupsListView(),
          overrides: _overrides(
            teachers: FakeTeacherRepository(members: [member]),
            auth: FakeAuthGateway(currentUserId: 'assistant-uid'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      expect(find.text('لا صلاحية لعرض المجموعات'), findsOneWidget);
    });
  });
}
