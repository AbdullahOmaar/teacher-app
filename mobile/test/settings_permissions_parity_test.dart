import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/settings_cards.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/domain/models/team.dart';
import 'package:mister/features/team/ui/team_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

List<Override> _settingsOverrides({
  required SettingsAccess access,
  FakeAuthGateway? auth,
}) =>
    [
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      settingsAccessProvider.overrideWith((ref) async => access),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child, List<Override> overrides) => ProviderScope(
      overrides: overrides,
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

Future<void> _pumpSettings(
  WidgetTester tester,
  SettingsAccess access, {
  FakeAuthGateway? auth,
}) async {
  tester.view.physicalSize = const Size(375, 12000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _harness(
      const SettingsView(),
      _settingsOverrides(access: access, auth: auth),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump();
}

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
  });

  group('صلاحيات الإعدادات والسنتر المُدار', () {
    testWidgets('مساعد عنده سنتره: نموذجه ظاهر وأسطح المالك مخفية',
        (tester) async {
      await _pumpSettings(
        tester,
        const SettingsAccess(
          managedCentreId: FakeDatabase.teacherId,
          isOwnerWorkspace: false,
          ownHandle: 'my.centre',
        ),
      );

      expect(find.text('هوية السنتر'), findsOneWidget);
      expect(find.text('واتساب (اختياري)'), findsOneWidget);
      expect(find.text('إعدادات دخول البوابات'), findsOneWidget);
      expect(find.text('قسم المحتوى (كورسات وقوائم تشغيل)'), findsOneWidget);
      expect(find.text('@my.centre'), findsOneWidget);
      expect(find.text('حفظ الإعدادات'), findsOneWidget);

      expect(find.text('خط طباعة المستندات'), findsNothing);
      expect(find.text('الملخص اليومي'), findsNothing);
      expect(find.text('دُفّي — مساعدك الصغير في التطبيق'), findsNothing);
      expect(find.text('باقتك الحالية'), findsNothing);
      expect(find.text('حذف الحساب'), findsNothing);
      expect(find.text('فريق العمل (المساعدون)'), findsNothing);
      expect(find.text('صفحتي الشخصية العامة'), findsNothing);
      expect(find.text('صفحة الحجز العامة'), findsNothing);

      expect(find.text('سجل النشاط'), findsOneWidget);
      expect(find.text('استيراد طلاب من Excel'), findsOneWidget);
      expect(find.text('تصدير واستيراد'), findsOneWidget);
    });

    testWidgets('مساعد بلا سنتر مملوك: لا نموذج ولا حفظ', (tester) async {
      await _pumpSettings(
        tester,
        const SettingsAccess(
          managedCentreId: null,
          isOwnerWorkspace: false,
          ownHandle: null,
        ),
      );

      expect(find.text('المظهر'), findsOneWidget);
      expect(find.text('هوية السنتر'), findsNothing);
      expect(find.text('واتساب (اختياري)'), findsNothing);
      expect(find.text('حفظ الإعدادات'), findsNothing);
      expect(find.text('سجل النشاط'), findsOneWidget);
    });

    testWidgets('المالك يرى أسطح المالك وبطاقة اسم المستخدم',
        (tester) async {
      await _pumpSettings(
        tester,
        const SettingsAccess(
          managedCentreId: FakeDatabase.teacherId,
          isOwnerWorkspace: true,
          ownHandle: null,
        ),
      );

      expect(find.text('خط طباعة المستندات'), findsOneWidget);
      expect(find.text('الملخص اليومي'), findsOneWidget);
      expect(find.text('باقتك الحالية'), findsOneWidget);
      expect(find.text('حذف الحساب'), findsOneWidget);
      expect(
        find.textContaining('لسه ما اخترتش اسم مستخدم'),
        findsOneWidget,
      );
    });

    test('الثيم وخط الطباعة حفظ فوري جزئي على السنتر المُدار', () async {
      final container = ProviderContainer(
        overrides: _settingsOverrides(
          access: const SettingsAccess(
            managedCentreId: FakeDatabase.teacherId,
            isOwnerWorkspace: true,
            ownHandle: 'owner.centre',
          ),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(settingsViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 700));

      await vm.setTheme(SettingsTheme.dark);
      expect(FakeDatabase.instance.teacherSettings.theme, SettingsTheme.dark);

      await vm.setPrintFont('cairo');
      expect(FakeDatabase.instance.teacherSettings.printFont, 'cairo');
    });
  });

  group('قالب الإيصال والهوية والنسخة', () {
    test('حذف متغير القالب ذرّي والإدراج عند المؤشر', () {
      expect(
        applyTemplateDeletion('أهلاً {name}!', 'أهلاً {nam}!'),
        'أهلاً !',
      );
      expect(applyTemplateDeletion('أهلاً {name}!', 'أهلاً {name}'), 'أهلاً {name}');

      final controller = TemplateTextController(text: 'أهلاً !')
        ..selection = const TextSelection.collapsed(offset: 6);
      controller.insertVariable('{name}');
      expect(controller.text, 'أهلاً {name}!');
      expect(controller.selection.baseOffset, 12);
    });

    test('عيّنات اللهجة وعمود المحتوى في النسخة الاحتياطية', () {
      expect(accentPresets, hasLength(8));
      expect(accentPresets.first, '#4f46e5');
      final settings = FakeDatabase.instance.teacherSettings.copyWith(
        portalStudentShowContent: false,
      );
      final row = teacherSettingsRow(settings);
      expect(row['portal_student_show_content'], isFalse);
      expect(settingsColumns, contains('portal_student_show_content'));
      expect(
        settingsColumns.indexOf('portal_student_show_content'),
        settingsColumns.indexOf('portal_student_show_money') + 1,
      );
      expect(
        PortalAccessSettings.fromSettings(settings)
            .student[StudentSection.content],
        isFalse,
      );
    });
  });

  group('تأكيد البريد', () {
    testWidgets('مؤكد يخفي البطاقة وغير المؤكد يعرضها', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _harness(
          const SettingsEmailConfirmCard(),
          [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(
                currentUserEmail: 'teacher@example.com',
                freshEmailConfirmed: true,
              ),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('تأكيد البريد الإلكتروني'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      await tester.pumpWidget(
        _harness(
          const SettingsEmailConfirmCard(key: ValueKey('unconfirmed')),
          [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(
                currentUserEmail: 'teacher@example.com',
                emailUnconfirmed: true,
              ),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('تأكيد البريد الإلكتروني'), findsOneWidget);
      expect(find.text('teacher@example.com'), findsOneWidget);
    });
  });

  group('حلّ الفريق باليوزرنيم/التليفون والدليل', () {
    test('تطبيع التليفون والتحقق والمحللات الصارمة', () {
      expect(normalizeEgPhoneInput('+20 100-123-4567'), '01001234567');
      expect(normalizeEgPhoneInput('٠١٠٠١٢٣٤٥٦٧'), '01001234567');
      expect(isValidEgPhone('1001234567'), isTrue);
      expect(isValidEgPhone('01301234567'), isFalse);
      expect(parseFoundAccount({'found': false})?.found, isFalse);
      expect(parseFoundAccount({'found': true, 'account_id': 'x'}), isNull);
      expect(
        parseTeamDirectory([
          {'member_id': 'm1', 'display_name': 'سارة', 'handle': 'sara'},
          {'member_id': 3, 'display_name': 'غلط'},
          'غلط',
        ])['m1']?.displayName,
        'سارة',
      );
      expect(parseTeamDirectory({'member_id': 'm1'}), isEmpty);
    });

    test('غير موجود وغير مفعّل حالات مصممة، والتليفون يضيف', () async {
      final team = FakeTeamRepository();
      final container = ProviderContainer(
        overrides: [
          teamRepositoryProvider.overrideWithValue(team),
          teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
          authGatewayProvider.overrideWithValue(FakeAuthGateway()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
        ],
      );
      addTearDown(container.dispose);
      final vm = container.read(teamViewModelProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(
        container.read(teamViewModelProvider).data?.directory['m-active-1']
            ?.displayName,
        'مساعد الديمو',
      );

      vm.setAssistantId('@missing.user');
      await vm.inviteById();
      expect(
        container.read(teamViewModelProvider).idErrorKey,
        'settings_invite_handle_not_found',
      );

      team.accountsByHandle = null;
      vm.setAssistantId('@demo.assistant');
      await vm.inviteById();
      expect(
        container.read(teamViewModelProvider).idErrorKey,
        'settings_invite_handle_unavailable',
      );

      vm.setAddMethod(TeamAddMethod.phone);
      vm.setAssistantId('123');
      await vm.inviteById();
      expect(
        container.read(teamViewModelProvider).idErrorKey,
        'settings_invite_invalid_phone',
      );

      vm.setAssistantId('+20 100 123 4567');
      await vm.inviteById();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final state = container.read(teamViewModelProvider);
      expect(state.idMessageKey, 'settings_invite_added');
      expect(state.data?.members.length, 2);
    });
  });
}
