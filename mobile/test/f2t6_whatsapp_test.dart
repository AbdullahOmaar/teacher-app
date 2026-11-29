import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/atrisk/data/at_risk_repository.dart';
import 'package:mister/features/atrisk/data/fake_at_risk_repository.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/atrisk/ui/atrisk_view.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// اختبارات F2-T6 — زر واتساب للمعرّضين: بناء الرابط نقيًا (بلا
/// ويدجت) + زر الفتح في الشاشة + حالة غياب الرقم.
AtRiskStudent _student({
  String? phone,
  String? guardianPhone,
  String? contactPhone,
  String? guardianName,
  String? contactName,
}) =>
    AtRiskStudent(
      studentId: 'sx',
      studentName: 'عمر سامي محمود',
      studentCode: 'ST1005XY',
      phone: phone,
      guardianName: guardianName,
      guardianPhone: guardianPhone,
      contactName: contactName,
      contactPhone: contactPhone,
      absenceStreak: 4,
      overdueAmount: 800,
      reasons: [
        AtRiskReason(
          kind: AtRiskReasonKind.absence,
          streak: 4,
          groupName: 'فيزياء 3 ثانوي — السبت',
          eventAt: DateTime(2026, 11, 28),
        ),
        AtRiskReason(
          kind: AtRiskReasonKind.overdue,
          monthsSpan: 2,
          amount: 800,
          eventAt: DateTime(2026, 11, 28),
        ),
      ],
    );

String _fallback(String first) => 'ولي أمر $first';

class _FakeLauncher extends UrlLauncherPlatform {
  final launchedUrls = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrls.add(url);
    return true;
  }
}

/// ريبو بلا أي هاتف — لحالة «مفيش رقم ولي أمر صالح للواتساب».
class _NoPhoneAtRiskRepository implements AtRiskRepository {
  @override
  Future<List<AtRiskStudent>> fetch(String teacherId) async => [
          AtRiskStudent(
            studentId: 'sx',
            studentName: 'طالب بلا هواتف',
            studentCode: 'ST0000XX',
            absenceStreak: 2,
            overdueAmount: 0,
            reasons: [
              AtRiskReason(
                kind: AtRiskReasonKind.absence,
                streak: 2,
                groupName: 'مجموعة تجريبية',
                eventAt: DateTime(2026, 11, 28),
              ),
            ],
        ),
      ];

  @override
  Future<void> markFollowedUp(String teacherId, String studentId) async {}
}

List<Override> _fakeOverrides({AtRiskRepository? atRisk}) => [
      atRiskRepositoryProvider.overrideWithValue(
        atRisk ?? FakeAtRiskRepository(),
      ),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child, {AtRiskRepository? atRisk}) {
  return ProviderScope(
    overrides: _fakeOverrides(atRisk: atRisk),
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
}

void main() {
  group('بناء رابط واتساب (نقي)', () {
    test('waLink: صفر بادئ ← 20، و00 تُحذف، وبلا أرقام ← null', () {
      expect(buildWaLink('01110000004'), 'https://wa.me/201110000004');
      expect(buildWaLink('00201110000004'), 'https://wa.me/201110000004');
      expect(buildWaLink('+20 111 000 0004'), 'https://wa.me/201110000004');
      expect(buildWaLink('201110000004'), 'https://wa.me/201110000004');
      expect(buildWaLink(null), isNull);
      expect(buildWaLink(''), isNull);
      expect(buildWaLink('abc'), isNull);
    });

    test('حل جهة الاتصال: المحلولة أولاً ثم ولي الأمر ثم هاتف الطالب',
        () {
      final withContact = _student(
        phone: '01000000004',
        guardianPhone: '01110000004',
        contactPhone: '01220000004',
        contactName: 'أم عمر',
      );
      expect(
        resolveGuardianContact(withContact, _fallback),
        (name: 'أم عمر', phone: '01220000004'),
      );
      final guardianOnly =
          _student(phone: '01000000004', guardianPhone: '01110000004');
      expect(
        resolveGuardianContact(guardianOnly, _fallback),
        (name: 'ولي أمر عمر', phone: '01110000004'),
      );
      final studentOnly = _student(phone: '01000000004');
      expect(
        resolveGuardianContact(studentOnly, _fallback),
        (name: 'ولي أمر عمر', phone: '01000000004'),
      );
      final none = _student();
      expect(
        resolveGuardianContact(none, _fallback),
        (name: 'ولي أمر عمر', phone: null),
      );
    });

    test('الرابط الكامل: wa.me + نص مرمّز؛ وnull بلا رقم', () {
      final url = buildAtRiskWhatsAppUrl(
        student: _student(guardianPhone: '01110000004'),
        guardianFallback: _fallback,
        message: 'سطر1\nسطر2',
      );
      expect(url, startsWith('https://wa.me/201110000004?text='));
      final text = Uri.decodeComponent(url!.split('text=').last);
      expect(text, 'سطر1\nسطر2');
      expect(
        buildAtRiskWhatsAppUrl(
          student: _student(),
          guardianFallback: _fallback,
          message: 'سطر1',
        ),
        isNull,
      );
    });
  });

  group('زر واتساب في الشاشة', () {
    late _FakeLauncher launcher;
    late UrlLauncherPlatform previous;

    setUp(() {
      previous = UrlLauncherPlatform.instance;
      launcher = _FakeLauncher();
      UrlLauncherPlatform.instance = launcher;
    });

    tearDown(() {
      UrlLauncherPlatform.instance = previous;
    });

    testWidgets('الضغط يفتح رابط wa.me بنص الرسالة الصحيح', (tester) async {
      await tester.pumpWidget(_harness(const AtRiskView()));
      await _settle(tester);
      expect(find.text('متابعة واتساب'), findsWidgets);
      await tester.tap(find.text('متابعة واتساب').first);
      await tester.pump();
      expect(launcher.launchedUrls, hasLength(1));
      final url = launcher.launchedUrls.single;
      expect(url, startsWith('https://wa.me/201110000004?text='));
      final text = Uri.decodeComponent(url.split('text=').last);
      expect(
        text,
        contains('أهلاً ولي أمر عمر، معاكم سنتر النور التعليمي.'),
      );
      expect(
        text,
        contains(
          'بنطمن على عمر سامي محمود: غاب عن 4 حصص متتالية في مجموعة فيزياء 3 ثانوي — السبت',
        ),
      );
      expect(
        text,
        contains('اشتراكاً متأخراً (شهرين) بمبلغ 800 ج'),
      );
      expect(text, contains('شكراً لمتابعتكم، ويسعدنا دايماً تواصلكم معانا.'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('بلا رقم: نص مهذب بدل الزر، وباقي الخلايا موجودة',
        (tester) async {
      await tester.pumpWidget(
        _harness(const AtRiskView(), atRisk: _NoPhoneAtRiskRepository()),
      );
      await _settle(tester);
      expect(find.text('طالب بلا هواتف'), findsOneWidget);
      expect(find.text('متابعة واتساب'), findsNothing);
      expect(
        find.text('مفيش رقم ولي أمر صالح للواتساب'),
        findsOneWidget,
      );
      expect(find.text('ملف الطالب'), findsOneWidget);
      expect(find.text('تمت المتابعة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
