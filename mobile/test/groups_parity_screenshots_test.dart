import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/data/fake_auth_gateway.dart';
import 'package:mister/features/auth/data/fake_teacher_repository.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/enroll_student_sheet.dart';
import 'package:mister/features/groups/ui/group_booking_link_card.dart';
import 'package:mister/features/groups/ui/group_form_sheet.dart';
import 'package:mister/features/groups/ui/group_members_view.dart';
import 'package:mister/features/groups/ui/groups_list_view.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات مزامنة المجموعات مع الويب (2026-12-10) — 375px × فاتح/
/// داكن، عربي RTL، بيانات Fake حتمية.
/// التوليد: `flutter test --update-goldens test/groups_parity_screenshots_test.dart`
List<Override> _fakeOverrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      enrolRepositoryProvider.overrideWithValue(
        FakeEnrolRepository(
          link: EnrolmentLink(
            teacherId: 'fake-teacher',
            enabled: true,
            lastUsedAt: DateTime.utc(2026, 11, 28, 16, 30),
            createdAt: DateTime.utc(2026, 11, 28, 12, 30),
            updatedAt: DateTime.utc(2026, 11, 28, 16, 30),
            tokenPlain: 'fake-token',
          ),
        ),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child, {required bool dark}) {
  return ProviderScope(
    overrides: _fakeOverrides(),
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
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required bool dark,
  required int settleMs,
  double height = 812,
}) async {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(screen, dark: dark));
  await tester.pump(Duration(milliseconds: settleMs));
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await tester.pump();
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  // مرساة «الآن» — سبت 2026-11-28 18:30 كما بقية اللقطات: بذور
  // FakeDatabase محسوبة من nowFn فالتثبيت يجعل اللقطة حتمية.
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    SharedPreferences.setMockInitialValues({});
    AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  final editGroup = Group(
    id: 'g1',
    teacherId: 'fake-teacher',
    name: 'فيزياء 3 ثانوي — السبت',
    billingType: BillingType.monthlyFixed,
    price: 400,
    days: const [6, 1],
    startTime: '16:00:00',
    durationMinutes: 90,
    room: 'قاعة 2',
    capacity: 25,
    assistantName: 'أستاذ سامح',
    links: const ['https://example.com/handout'],
    createdAt: DateTime(2026, 1, 5, 9),
    updatedAt: DateTime(2026, 1, 5, 9),
  );

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('لقطة قائمة المجموعات مزامنة ($suffix)', (tester) async {
      await _shot(
        tester,
        'groups_parity_list_$suffix',
        const GroupsListView(),
        dark: dark,
        settleMs: 1800,
      );
    });

    testWidgets('لقطة تفاصيل مجموعة مزامنة ($suffix)', (tester) async {
      await _shot(
        tester,
        'groups_parity_detail_$suffix',
        const GroupMembersView(groupId: 'g1'),
        dark: dark,
        settleMs: 2200,
        height: 1400,
      );
    });

    testWidgets('لقطة نموذج تعديل مجموعة ($suffix)', (tester) async {
      await _shot(
        tester,
        'groups_parity_form_edit_$suffix',
        GroupFormSheet(initial: editGroup, groups: [editGroup]),
        dark: dark,
        settleMs: 600,
        height: 1400,
      );
    });

    testWidgets('لقطة تسجيل طالب موجود ($suffix)', (tester) async {
      await _shot(
        tester,
        'groups_parity_enroll_$suffix',
        EnrollStudentSheet(
          group: editGroup,
          excludeStudentIds: const {'s1', 's2', 's3', 's4', 's5', 's6'},
        ),
        dark: dark,
        settleMs: 800,
      );
    });

    testWidgets('لقطة بطاقة رابط حجز المجموعة ($suffix)', (tester) async {
      await _shot(
        tester,
        'groups_parity_booking_$suffix',
        const GroupBookingLinkCard(
          groupId: 'g1',
          groupName: 'فيزياء 3 ثانوي — السبت',
          archived: false,
        ),
        dark: dark,
        settleMs: 800,
      );
    });
  }
}
