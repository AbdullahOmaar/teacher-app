import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/settings/ui/delete_account_view_model.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات F2-T4 — الإعدادات الكاملة وحذف الحساب (عقود v2.2 §8-4).
///
/// الوحدات النقية + الريبو الوهمي + تدفق الحذف عبر الفيوموديل
/// + دخان الشاشة. قاعدة البيانات الوهمية singleton مشتركة داخل
/// هذا الملف — فحالة الحذف تُصفَّر قبل كل اختبار حذف.
SettingsRepository _repo() => FakeSettingsRepository();

TeacherSettingsInput _validInput() => const TeacherSettingsInput(
      whatsappTemplate: 'أهلاً {name}',
      centerSharePercent: 10,
      reminderMinutes: 30,
      theme: SettingsTheme.auto,
      brandName: 'سنتر النور',
      brandLogoPath: null,
      brandAccent: '#6c5ce7',
    );

void main() {
  group('دوال نقية — من كود الويب حرفيًا', () {
    test('clampTtlDays: الغائب 30، والحدود 1..365', () {
      expect(clampTtlDays(null), 30);
      expect(clampTtlDays(30), 30);
      expect(clampTtlDays(0), 1);
      expect(clampTtlDays(400), 365);
      expect(clampTtlDays(7), 7);
    });

    test('isValidDigestTime: HH:MM فقط', () {
      expect(isValidDigestTime('07:30'), isTrue);
      expect(isValidDigestTime('23:59'), isTrue);
      expect(isValidDigestTime('24:00'), isFalse);
      expect(isValidDigestTime('7:30'), isFalse);
      expect(isValidDigestTime(''), isFalse);
      expect(isValidDigestTime(null), isFalse);
    });

    test('isValidAccent: #RRGGBB فقط', () {
      expect(isValidAccent('#6c5ce7'), isTrue);
      expect(isValidAccent('#ABCDEF'), isTrue);
      expect(isValidAccent('6c5ce7'), isFalse);
      expect(isValidAccent('#12345'), isFalse);
      expect(isValidAccent(null), isFalse);
    });

    test('validateTeacherSettingsInput: كل قاعدة بمفتاحها', () {
      const teacherId = 'fake-teacher';
      // المحقق يعمل على الدخل المطبَّع (كما في الفيوموديل قبل الحفظ).
      String? check(TeacherSettingsInput input) =>
          validateTeacherSettingsInput(input.normalized(), teacherId);
      expect(
        check(_validInput().copyWithForTest(whatsappTemplate: '  ')),
        'settings_settings_api_wa_template_empty',
      );
      expect(
        check(_validInput().copyWithForTest(centerSharePercent: 150)),
        'settings_settings_api_centre_share_range',
      );
      expect(
        check(_validInput().copyWithForTest(centerSharePercent: double.nan)),
        'settings_settings_api_centre_share_range',
      );
      expect(
        check(_validInput().copyWithForTest(reminderMinutes: 45)),
        'settings_settings_api_reminder_invalid',
      );
      expect(
        check(_validInput().copyWithForTest(brandName: 'x' * 81)),
        'settings_settings_api_brand_name_too_long',
      );
      expect(
        check(_validInput().copyWithForTest(brandAccent: 'red')),
        'settings_settings_api_accent_invalid',
      );
      expect(
        check(_validInput().copyWithForTest(brandLogoPath: 'other/logo.png')),
        'settings_settings_api_logo_path_invalid',
      );
      expect(
        check(_validInput().copyWithForTest(pushDailyDigestTime: '25:00')),
        'settings_settings_api_digest_time_invalid',
      );
      expect(check(_validInput()), isNull);
    });

    test('normalized: قصّ + فارغ = null + لهجة مصغّرة', () {
      final input = _validInput()
          .copyWithForTest(
            whatsappTemplate: '  أهلاً  ',
            brandName: '   ',
            brandAccent: '  #ABCDEF  ',
          )
          .normalized();
      expect(input.whatsappTemplate, 'أهلاً');
      expect(input.brandName, isNull);
      expect(input.brandAccent, '#abcdef');
    });

    test('DeleteAccountReport.tryParse: صارم كما في الويب', () {
      expect(
        DeleteAccountReport.tryParse({
          'teacher_id': 't1',
          'soft_deleted': true,
          'deleted_at': '2026-11-28T18:30:00.000',
          'purge_after': '2026-12-28T18:30:00.000',
          'centres_marked': 2,
        })?.centresMarked,
        2,
      );
      expect(DeleteAccountReport.tryParse({'soft_deleted': true}), isNull);
      expect(
        DeleteAccountReport.tryParse({
          'teacher_id': 't1',
          'soft_deleted': false,
          'deleted_at': '2026-11-28T18:30:00.000',
          'purge_after': '2026-12-28T18:30:00.000',
          'centres_marked': 1,
        }),
        isNull,
      );
      expect(DeleteAccountReport.tryParse(null), isNull);
    });

    test('PortalAccessSettings.fromSettings: الغائب = ظاهر/30', () {
      final settings = FakeDatabase.instance.teacherSettings;
      final access = PortalAccessSettings.fromSettings(settings);
      expect(access.ttlDays, 30);
      expect(access.guardian[GuardianSection.money], isTrue);
      expect(access.student[StudentSection.grades], isTrue);
    });
  });

  group('الريبو الوهمي', () {
    test('get يرجع بذرة الإعدادات', () async {
      final settings = await _repo().get(FakeDatabase.teacherId);
      expect(settings.teacherId, FakeDatabase.teacherId);
      expect(settings.reminderMinutes, 30);
      expect(settings.pushDailyDigestTime, '07:30');
    });

    test('update يحفظ ويعيد القراءة', () async {
      final repo = _repo();
      await repo.update(
        FakeDatabase.teacherId,
        _validInput().copyWithForTest(
          brandName: 'سنتر الاختبار',
          centerSharePercent: 15,
        ),
      );
      final after = await repo.get(FakeDatabase.teacherId);
      expect(after.brandName, 'سنتر الاختبار');
      expect(after.centerSharePercent, 15);
    });

    test('update يرفض نسبة خارجة بمفتاح التحقق', () async {
      await expectLater(
        _repo().update(
          FakeDatabase.teacherId,
          _validInput().copyWithForTest(centerSharePercent: 101),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_settings_api_centre_share_range',
          ),
        ),
      );
    });

    test('updatePortalAccess يحفظ أقسام البوابات والـttl (v2.2)', () async {
      final repo = _repo();
      await repo.updatePortalAccess(
        FakeDatabase.teacherId,
        PortalAccessSettings(
          ttlDays: 90,
          guardian: {
            for (final s in GuardianSection.values)
              s: s != GuardianSection.money,
          },
          student: {
            for (final s in StudentSection.values) s: true,
          },
        ),
      );
      final after = await repo.get(FakeDatabase.teacherId);
      expect(after.portalLinkTtlDays, 90);
      expect(after.portalGuardianShowMoney, isFalse);
      expect(after.portalGuardianShowScores, isTrue);
    });

    test('updatePortalAccess يضبط ttl ‏1..365 (v2.2)', () async {
      final repo = _repo();
      await repo.updatePortalAccess(
        FakeDatabase.teacherId,
        const PortalAccessSettings(
          ttlDays: 400,
          guardian: {},
          student: {},
        ),
      );
      expect(
        (await repo.get(FakeDatabase.teacherId)).portalLinkTtlDays,
        365,
      );
    });

    test('update لا يكتب أعمدة البوابات (v2.2 — بند 9)', () async {
      final repo = _repo();
      await repo.updatePortalAccess(
        FakeDatabase.teacherId,
        const PortalAccessSettings(
          ttlDays: 90,
          guardian: {},
          student: {},
        ),
      );
      await repo.update(
        FakeDatabase.teacherId,
        _validInput().copyWithForTest(brandName: 'سنتر الاختبار 2'),
      );
      final after = await repo.get(FakeDatabase.teacherId);
      expect(after.brandName, 'سنتر الاختبار 2');
      expect(after.portalLinkTtlDays, 90);
    });
  });

  group('تدفق حذف الحساب', () {
    setUp(() {
      FakeDatabase.instance.settingsAccountDeleted = false;
    });

    test('تأكيد بريد غير مطابق يرفض بمفتاح عدم المطابقة', () async {
      await expectLater(
        _repo().deleteMyAccount(
          password: 'secret',
          confirmationEmail: 'wrong@example.com',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_delete_account_mismatch',
          ),
        ),
      );
      expect(FakeDatabase.instance.settingsAccountDeleted, isFalse);
    });

    test('المطابقة بلا حساسية لحالة الأحرف تنجح', () async {
      final report = await _repo().deleteMyAccount(
        password: 'secret',
        confirmationEmail: '  TEACHER@MISTER.APP  ',
      );
      expect(report.softDeleted, isTrue);
      expect(report.centresMarked, 1);
      expect(
        report.purgeAfter.difference(report.deletedAt),
        const Duration(days: 30),
      );
      expect(FakeDatabase.instance.settingsAccountDeleted, isTrue);
    });

    test('حذف ثانٍ يرفض كمحذوف بالفعل', () async {
      final repo = _repo();
      await repo.deleteMyAccount(
        password: 'secret',
        confirmationEmail: FakeDatabase.teacherEmail,
      );
      await expectLater(
        repo.deleteMyAccount(
          password: 'secret',
          confirmationEmail: FakeDatabase.teacherEmail,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_delete_account_already_deleted',
          ),
        ),
      );
    });

    test('الفيوموديل: عدم مطابقة ثم نجاح', () async {
      final container = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(_repo()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
        ],
      );
      addTearDown(container.dispose);
      final vm = container.read(deleteAccountViewModelProvider.notifier);

      vm.arm();
      expect(container.read(deleteAccountViewModelProvider).armed, isTrue);
      await vm.confirm(
        password: 'secret',
        confirmationEmail: 'nope@example.com',
      );
      final failed = container.read(deleteAccountViewModelProvider);
      expect(failed.error?.arbKey, 'settings_delete_account_mismatch');
      expect(failed.done, isFalse);

      await vm.confirm(
        password: 'secret',
        confirmationEmail: FakeDatabase.teacherEmail,
      );
      final done = container.read(deleteAccountViewModelProvider);
      expect(done.done, isTrue);
      expect(done.report?.softDeleted, isTrue);
    });
  });

  group('فيوموديل الإعدادات — saveAll (v2.2)', () {
    test('يحفظ الإعدادات + دخول البوابات في دورة واحدة', () async {
      final container = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(_repo()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
        ],
      );
      addTearDown(container.dispose);
      final vm = container.read(settingsViewModelProvider.notifier);
      await vm.saveAll(
        _validInput().copyWithForTest(brandName: 'سنتر الحفظ الشامل'),
        const PortalAccessSettings(
          ttlDays: 45,
          guardian: {GuardianSection.money: false},
          student: {},
        ),
      );
      final state = container.read(settingsViewModelProvider);
      expect(state.saved, isTrue);
      expect(state.saveError, isNull);
      final after = await _repo().get(FakeDatabase.teacherId);
      expect(after.brandName, 'سنتر الحفظ الشامل');
      expect(after.portalLinkTtlDays, 45);
      expect(after.portalGuardianShowMoney, isFalse);
      expect(after.portalGuardianShowScores, isTrue);
    });
  });


/// تمرير يدوي لقائمة الإعدادات حتى ظهور العنصر: scrollUntilVisible
/// الافتراضي يستخدم find.byType(Scrollable) ويفشل لأن حقول النص
/// متعددة الأسطر فيها Scrollable داخلي.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 12 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pump();
  }
  await tester.ensureVisible(finder);
  await tester.pump();
}

  group('دخان شاشة الإعدادات', () {
    testWidgets('تعرض الأقسام + حفظ ناجح بتوست', (tester) async {
      FakeDatabase.instance.settingsAccountDeleted = false;
      await tester.pumpWidget(_harness(const SettingsView()));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();

      expect(find.text('هوية السنتر'), findsOneWidget);
      // ListView يبني الظاهر فقط — تمرير حتى تظهر الأقسام السفلية.
      await scrollTo(tester, find.text('إعدادات دخول البوابات'));
      expect(find.text('إعدادات دخول البوابات'), findsOneWidget);
      // F3-T12: البطاقة القديمة «الباقة والاستحقاق» (نص خام +
      // شارة «قريبًا») بقت صف دخول لشاشة الباقة بعنوان العقد
      // `settings_section_plan` («باقتك الحالية»).
      await scrollTo(tester, find.text('باقتك الحالية'));
      expect(find.text('باقتك الحالية'), findsOneWidget);
      await scrollTo(tester, find.text('حفظ الإعدادات'));
      await tester.tap(find.text('حفظ الإعدادات'));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      expect(find.text('تم حفظ الإعدادات'), findsOneWidget);

      // «إعدادات متقدمة» ومنطقة الخطر في أسفل الصفحة (مرآة
      // الويب) — عنوان القسم + منطقة الخطر + مدخل الحذف.
      await scrollTo(tester, find.text('إعدادات متقدمة'));
      expect(find.text('إعدادات متقدمة'), findsOneWidget);
      await scrollTo(tester, find.text('منطقة الخطر'));
      expect(find.text('منطقة الخطر'), findsOneWidget);
      await scrollTo(tester, find.text('حذف الحساب').first);
      expect(find.text('حذف الحساب'), findsWidgets);
      // «حول التطبيق» آخر قسم — الاسم + سطر ختم الإصدار.
      await scrollTo(tester, find.text('حول التطبيق'));
      expect(find.text('حول التطبيق'), findsOneWidget);
      expect(find.textContaining('الإصدار'), findsOneWidget);
    });

    testWidgets('مدخل الباقة يظهر مرة واحدة — بلا تكرار (QA #186 حاجب 1)',
        (tester) async {
      // نافذة طويلة حتى تُبنى القائمة كلها دفعة واحدة: الـListView
      // كسول، فـfindsOneWidget بعد تمرير جزئي لا يرى النسخة الثانية
      // تحت الطيّ — وده سبب مرور الحاجب من الـCI.
      // (F3-T15: الشاشة طالت بقسمي خط الطباعة والماسكوت — رُفع
      // الارتفاع حتى تظل القائمة كلها مبنية دفعة واحدة.)
      tester.view.physicalSize = const Size(375, 9000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      FakeDatabase.instance.settingsAccountDeleted = false;
      await tester.pumpWidget(_harness(const SettingsView()));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      expect(find.text('باقتك الحالية'), findsOneWidget);
      expect(find.text('السناتر ومساحات العمل'), findsOneWidget);
    });

    testWidgets('حوار الحذف: تسليح ثم عدم مطابقة ثم نجاح', (tester) async {
      FakeDatabase.instance.settingsAccountDeleted = false;
      await tester.pumpWidget(_harness(const SettingsView()));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();

      await scrollTo(tester, find.text('منطقة الخطر'));
      await tester.tap(find.text('حذف الحساب').last);
      await tester.pumpAndSettle();
      expect(find.text('أريد حذف حسابي'), findsOneWidget);

      await tester.tap(find.text('أريد حذف حسابي'));
      await tester.pumpAndSettle();
      expect(
        find.text('للتأكيد: اكتب بريد حسابك بالكامل'),
        findsOneWidget,
      );

      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'wrong@example.com');
      await tester.enterText(fields.at(1), 'secret');
      // إطار ليُعاد بناء زر التأكيد مفعّلًا بعد onChanged.
      await tester.pump();
      await tester.tap(find.text('تأكيد حذف الحساب'));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('البريد المكتوب للتأكيد لا يطابق بريد حسابك — راجعه وحاول مجددًا.'),
        findsOneWidget,
      );

      await tester.enterText(fields.at(0), FakeDatabase.teacherEmail);
      await tester.pump();
      await tester.tap(find.text('تأكيد حذف الحساب'));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('تم حذف حسابك — تم تسجيل خروجك وستُمسح بياناتك نهائيًا بعد 30 يومًا.'),
        findsOneWidget,
      );
      expect(find.text('العودة لتسجيل الدخول'), findsOneWidget);
    });
  });
}

Widget _harness(Widget child) {
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      // مدخل الحذف في «إعدادات متقدمة» بشروط الويب: مالك + بريد
      // غير تجريبي — الوهميان الافتراضيان يحققانها.
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(
        FakeAuthGateway(currentUserEmail: FakeDatabase.teacherEmail),
      ),
    ],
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
      // بلا ثيم يفشل `context.appColors` (null) في حالات التحميل.
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

extension on TeacherSettingsInput {
  /// نسخة اختبارية من الدخل بتعديل حقل واحد — للاختبار فقط.
  TeacherSettingsInput copyWithForTest({
    String? whatsappTemplate,
    double? centerSharePercent,
    int? reminderMinutes,
    String? brandName,
    String? brandLogoPath,
    String? brandAccent,
    String? pushDailyDigestTime,
  }) =>
      TeacherSettingsInput(
        whatsappTemplate: whatsappTemplate ?? this.whatsappTemplate,
        centerSharePercent: centerSharePercent ?? this.centerSharePercent,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
        theme: theme,
        brandName: brandName ?? this.brandName,
        brandLogoPath: brandLogoPath ?? this.brandLogoPath,
        brandAccent: brandAccent ?? this.brandAccent,
        pushDailyDigestEnabled: pushDailyDigestEnabled,
        pushDailyDigestTime: pushDailyDigestTime ?? this.pushDailyDigestTime,
        printFont: printFont,
      );
}
