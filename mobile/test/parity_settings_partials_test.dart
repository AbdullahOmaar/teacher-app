import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_whatsapp.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/sections/whatsapp_section.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// اختبارات جزئيتي المطابقة (2026-12-10): «حول»/«متقدمة» في
/// الإعدادات + قسم واتساب أدمن المنصة الحي (0119) — مرآة الويب:
/// الدوال النقية من `whatsapp.ts`، حالة القسم، كتابات الفيوموديل،
/// بوابة ظهور مدخل الحذف، وذهبيات 375px.
void main() {
  setUpAll(() async {
    FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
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

  group('دوال واتساب النقية — من whatsapp.ts حرفيًا', () {
    test('parse: إعدادات + سناتر، والصف المشوّه يُتخطى', () {
      final overview = PlatformWhatsappOverview.parse({
        'settings': {
          'registered': true,
          'display_number': '+20 100',
          'phone_number_id': '111',
          'waba_id': '',
          'channel_enabled': true,
          'auto_send_enabled': false,
          'updated_at': '2026-11-29T10:00:00Z',
        },
        'centres': [
          {
            'teacher_id': 't1',
            'display_name': 'سنتر أ',
            'handle': 'a',
            'channel_enabled': true,
            'monthly_cap': 100.9,
            'plan_messages_limit': -5,
            'messages_used': 42,
            'own_number_configured': true,
            'own_channel_enabled': false,
          },
          {'teacher_id': 7, 'display_name': 'مشوّه'},
          'ليس خريطة',
        ],
      });
      expect(overview.settings.registered, isTrue);
      expect(overview.settings.wabaId, isNull);
      expect(overview.centres, hasLength(1));
      expect(overview.centres.single.monthlyCap, 100);
      expect(overview.centres.single.planMessagesLimit, isNull);
      expect(overview.centres.single.messagesUsed, 42);
    });

    test('parse: حمولة فارغة = غير مسجّل وبلا سناتر', () {
      final overview = PlatformWhatsappOverview.parse(null);
      expect(overview.settings.registered, isFalse);
      expect(overview.settings.channelEnabled, isFalse);
      expect(overview.centres, isEmpty);
    });

    WhatsappCentreRow row({int? cap, int? plan, int used = 0}) =>
        WhatsappCentreRow(
          teacherId: 't',
          displayName: 'سنتر',
          handle: null,
          channelEnabled: true,
          monthlyCap: cap,
          planMessagesLimit: plan,
          messagesUsed: used,
          ownNumberConfigured: false,
          ownChannelEnabled: false,
        );

    test('effectiveMonthlyCap: الأدنى بين الإداري والباقة', () {
      expect(effectiveMonthlyCap(row()), isNull);
      expect(effectiveMonthlyCap(row(cap: 1000, plan: 500)), 500);
      expect(effectiveMonthlyCap(row(cap: 300, plan: 500)), 300);
      expect(effectiveMonthlyCap(row(plan: 500)), 500);
    });

    test('capUsageState: عتبتا 80% و100%', () {
      expect(capUsageState(messagesUsed: 10, cap: null).percent, isNull);
      expect(capUsageState(messagesUsed: 79, cap: 100).level, CapUsageLevel.ok);
      final warn = capUsageState(messagesUsed: 80, cap: 100);
      expect(warn.level, CapUsageLevel.warn);
      expect(warn.percent, 80);
      final full = capUsageState(messagesUsed: 150, cap: 100);
      expect(full.level, CapUsageLevel.full);
      expect(full.percent, 150);
    });

    test('validateWhatsappNumberInput: الزوج معًا أو المسح معًا', () {
      expect(
        validateWhatsappNumberInput(displayNumber: '', phoneNumberId: ''),
        WhatsappNumberValidation.ok,
      );
      expect(
        validateWhatsappNumberInput(displayNumber: '+20', phoneNumberId: '1'),
        WhatsappNumberValidation.ok,
      );
      expect(
        validateWhatsappNumberInput(displayNumber: '+20', phoneNumberId: ' '),
        WhatsappNumberValidation.phoneIdRequired,
      );
      expect(
        validateWhatsappNumberInput(displayNumber: '', phoneNumberId: '1'),
        WhatsappNumberValidation.displayRequired,
      );
    });

    test('parseMonthlyCapInput: فارغ/موجب/مرفوض', () {
      expect(parseMonthlyCapInput('').value, isNull);
      expect(parseMonthlyCapInput(' 250 ').value, 250);
      expect(parseMonthlyCapInput('0').ok, isFalse);
      expect(parseMonthlyCapInput('-3').ok, isFalse);
      expect(parseMonthlyCapInput('1.5').ok, isFalse);
      expect(parseMonthlyCapInput('1000001').ok, isFalse);
    });
  });

  group('فيوموديل أقسام الأدمن — واتساب', () {
    ProviderContainer container(FakePlatformAdminRepository repo) {
      final c = ProviderContainer(
        overrides: [
          platformAdminRepositoryProvider.overrideWithValue(repo),
          // الإبطال الموحّد يلمس فيوموديل اللوحة وبوابته.
          authGatewayProvider
              .overrideWithValue(FakeAuthGateway(currentUserId: 'admin-uid')),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('التحميل: بيانات جاهزة، وغياب 0119 = قريبًا', () async {
      final ready = container(FakePlatformAdminRepository());
      await ready.read(platformAdminSectionsViewModelProvider.notifier).load();
      final whatsapp =
          ready.read(platformAdminSectionsViewModelProvider).whatsapp;
      expect(whatsapp.section, PanelSectionState.ready);
      expect(whatsapp.value!.settings.registered, isTrue);
      expect(whatsapp.value!.centres, hasLength(2));

      final missing = container(
        FakePlatformAdminRepository(whatsappMissing: true),
      );
      await missing
          .read(platformAdminSectionsViewModelProvider.notifier)
          .load();
      expect(
        missing.read(platformAdminSectionsViewModelProvider).whatsapp.section,
        PanelSectionState.comingSoon,
      );
    });

    test('الكتابات تصل الريبو وتعيد التحميل', () async {
      final repo = FakePlatformAdminRepository();
      final c = container(repo);
      final vm = c.read(platformAdminSectionsViewModelProvider.notifier);
      await vm.load();
      final okNumber = await vm.setPlatformWhatsappNumber(
        displayNumber: null,
        phoneNumberId: null,
        wabaId: null,
        channelEnabled: false,
      );
      expect(okNumber, isTrue);
      expect(repo.whatsappNumberWrites.single.displayNumber, isNull);
      expect(repo.whatsappNumberWrites.single.channelEnabled, isFalse);

      final okCentre = await vm.setWhatsappCentreSettings(
        const WhatsappCentreSettingsInput(
          teacherId: 't1',
          channelEnabled: false,
          monthlyCap: 250,
        ),
      );
      expect(okCentre, isTrue);
      expect(repo.whatsappCentreWrites.single.monthlyCap, 250);
    });
  });

  group('بوابة ظهور مدخل حذف الحساب — مرآة الويب', () {
    Future<bool> visible({
      required String ownerUserId,
      required String? uid,
      required String? email,
    }) async {
      final c = ProviderContainer(
        overrides: [
          settingsRepositoryProvider
              .overrideWithValue(FakeSettingsRepository()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
          teacherRepositoryProvider.overrideWithValue(
            FakeTeacherRepository(ownerUserId: ownerUserId),
          ),
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(currentUserId: uid, currentUserEmail: email),
          ),
        ],
      );
      addTearDown(c.dispose);
      await c.read(settingsViewModelProvider.notifier).load();
      return c.read(settingsViewModelProvider).deleteEntryVisible;
    }

    test('مالك + بريد حقيقي = ظاهر', () async {
      expect(
        await visible(
          ownerUserId: 'owner-uid',
          uid: 'owner-uid',
          email: 'teacher@mister.app',
        ),
        isTrue,
      );
    });

    test('حساب الديمو = مخفي', () async {
      expect(
        await visible(
          ownerUserId: 'owner-uid',
          uid: 'owner-uid',
          email: 'demo@teacher-app.com',
        ),
        isFalse,
      );
    });

    test('مساعد في مساحة غيره = مخفي', () async {
      expect(
        await visible(
          ownerUserId: 'someone-else',
          uid: 'owner-uid',
          email: 'teacher@mister.app',
        ),
        isFalse,
      );
    });

    test('بلا بريد جلسة = مخفي', () async {
      expect(
        await visible(ownerUserId: 'owner-uid', uid: 'owner-uid', email: null),
        isFalse,
      );
    });
  });

  Widget harness(Widget child, {required List<Override> overrides, bool dark = false}) {
    return ProviderScope(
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
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
  }

  Future<void> pumpWhatsapp(
    WidgetTester tester,
    FakePlatformAdminRepository repo, {
    bool dark = false,
    double height = 812,
  }) async {
    tester.view.physicalSize = Size(375, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      harness(
        const Padding(
          padding: EdgeInsets.all(16),
          child: AdminWhatsappSection(),
        ),
        overrides: [
          platformAdminRepositoryProvider.overrideWithValue(repo),
        ],
        dark: dark,
      ),
    );
    // بدء تحميل الأقسام كما تفعل الشاشة بعد ثبوت البوابة.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdminWhatsappSection)),
    );
    container.read(platformAdminSectionsViewModelProvider.notifier).start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  group('قسم واتساب الأدمن — ودجت', () {
    testWidgets('جاهز: رقم مسجّل + سناتر باستهلاك وسقف فعّال',
        (tester) async {
      await pumpWhatsapp(tester, FakePlatformAdminRepository());
      expect(find.text('إعدادات واتساب المنصة'), findsOneWidget);
      expect(find.text('مسجّل'), findsOneWidget);
      // ملخص الرقم المسجّل + حقل التحرير معًا.
      expect(find.text('+20 100 123 4567'), findsWidgets);
      // السقف الفعّال = الأدنى (500 باقة) والاستهلاك 420 = 84% تنبيه.
      expect(find.text('420 من 500 رسالة'), findsOneWidget);
      expect(find.textContaining('قرب السقف'), findsOneWidget);
      expect(find.text('12 رسالة — بلا سقف ملزم'), findsOneWidget);
      // بوابة الإرسال الحي مقفولة — ملاحظة ق4 ظاهرة.
      expect(find.textContaining('ق4'), findsOneWidget);
    });

    testWidgets('غياب 0119 = قريبًا مصممة بلا نموذج', (tester) async {
      await pumpWhatsapp(
        tester,
        FakePlatformAdminRepository(whatsappMissing: true),
      );
      expect(find.text('إعدادات واتساب المنصة'), findsOneWidget);
      expect(find.text('حفظ الرقم والإعدادات'), findsNothing);
    });

    testWidgets('نصف زوج الرقم يُرفض محليًا قبل الشبكة', (tester) async {
      final repo = FakePlatformAdminRepository();
      await pumpWhatsapp(tester, repo);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), '');
      await tester.ensureVisible(find.text('حفظ الرقم والإعدادات'));
      await tester.tap(find.text('حفظ الرقم والإعدادات'));
      await tester.pump();
      expect(
        find.text(
          'رقم العرض ومعرّف Meta بييجوا مع بعض — سجّلهما معاً أو فرّغهما معاً.',
        ),
        findsOneWidget,
      );
      expect(repo.whatsappNumberWrites, isEmpty);
    });

    testWidgets('سقف غير صالح يُرفض محليًا', (tester) async {
      final repo = FakePlatformAdminRepository();
      await pumpWhatsapp(tester, repo);
      // حقول النص: 3 للرقم ثم سقفا السنترين.
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(3), '0');
      await tester.ensureVisible(find.text('حفظ').first);
      await tester.tap(find.text('حفظ').first);
      await tester.pump();
      expect(
        find.textContaining('السقف لازم يكون عدد رسائل صحيحاً'),
        findsOneWidget,
      );
      expect(repo.whatsappCentreWrites, isEmpty);
    });
  });

  group('قسما الإعدادات — ودجت', () {
    testWidgets('متقدمة: منطقة خطر ومدخل حذف؛ حول: اسم وإصدار',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      var deleteTapped = false;
      await tester.pumpWidget(
        harness(
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsAdvancedSection(
                  onDeleteAccount: () => deleteTapped = true,
                ),
                const SizedBox(height: 20),
                const SettingsAboutSection(),
              ],
            ),
          ),
          overrides: const [],
        ),
      );
      await tester.pump();
      expect(find.text('إعدادات متقدمة'), findsOneWidget);
      expect(find.text('منطقة الخطر'), findsOneWidget);
      expect(find.text('حذف الحساب'), findsWidgets);
      expect(find.text('حول التطبيق'), findsOneWidget);
      expect(find.textContaining('الإصدار'), findsOneWidget);
      await tester.tap(find.text('حذف الحساب').last);
      expect(deleteTapped, isTrue);
    });
  });

  group('ذهبيات 375px', () {
    testWidgets('قسم واتساب الأدمن — فاتح', (tester) async {
      await pumpWhatsapp(tester, FakePlatformAdminRepository(), height: 1750);
      await expectLater(
        find.byType(AdminWhatsappSection),
        matchesGoldenFile('goldens/parity_admin_whatsapp_light.png'),
      );
    });

    testWidgets('قسم واتساب الأدمن — داكن', (tester) async {
      await pumpWhatsapp(
        tester,
        FakePlatformAdminRepository(),
        dark: true,
        height: 1750,
      );
      await expectLater(
        find.byType(AdminWhatsappSection),
        matchesGoldenFile('goldens/parity_admin_whatsapp_dark.png'),
      );
    });

    testWidgets('متقدمة + حول — فاتح', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsAdvancedSection(onDeleteAccount: () {}),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 20),
                const SettingsAboutSection(),
              ],
            ),
          ),
          overrides: const [],
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(SingleChildScrollView),
        matchesGoldenFile('goldens/parity_settings_advanced_about_light.png'),
      );
    });
  });
}
