// مزامنة الويب — إثبات دفع بوابة ولي الأمر (اختيار لقطة + معاينة +
// إرسال) وإجراءات الإشعارات (وجهات فواتير/نسخ احتياطي + أزرار
// واتساب + صفوف موسّعة قابلة للضغط). 375px عربي RTL.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/notifications/data/notifications_repository.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';
import 'package:mister/features/notifications/ui/notifications_view.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/data/proof_image_picker.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/ui/portal_mode_view.dart';
import 'package:mister/l10n/app_localizations.dart';

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _StubNotificationsRepository implements NotificationsRepository {
  _StubNotificationsRepository(this.items);
  final List<AlertItem> items;

  @override
  Future<List<AlertItem>> alerts(String teacherId) async => items;
}

// PNG ‏1×1 صالحة للمعاينة في الاختبار.
final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
);

Widget _app(Widget home, List<Override> overrides) {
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
      theme: AppTheme.light(),
      home: home,
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump();
}

void _phoneSize(WidgetTester tester, {double height = 2400}) {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() async {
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

  group('proofImageExt — مرآة PROOF_MIME_EXT', () {
    test('أنواع مقبولة من mime أو الامتداد', () {
      expect(proofImageExt(mimeType: 'image/jpeg', name: 'a'), 'jpg');
      expect(proofImageExt(mimeType: 'image/png', name: 'a'), 'png');
      expect(proofImageExt(mimeType: 'image/webp', name: 'a'), 'webp');
      expect(proofImageExt(name: 'shot.JPG'), 'jpg');
      expect(proofImageExt(name: 'shot.jpeg'), 'jpg');
      expect(proofImageExt(name: 'shot.webp'), 'webp');
    });

    test('نوع غير مقبول = null (رسالة مصممة لا رفع)', () {
      expect(proofImageExt(mimeType: 'image/gif', name: 'a.gif'), isNull);
      expect(proofImageExt(name: 'doc.pdf'), isNull);
    });
  });

  testWidgets('إثبات الدفع: اختيار لقطة ← معاينة ← إرسال ← بانر نجاح',
      (tester) async {
    _phoneSize(tester);
    final picker = FakeProofImagePicker(
      PickedProofImage(bytes: _pngBytes, ext: 'png', name: 'transfer.png'),
    );
    await tester.pumpWidget(
      _app(
        const PortalModeView(
          role: PortalAccountRole.guardian,
          studentId: 'st-1',
          rawToken: 'fake-token',
        ),
        [
          portalAuthServiceProvider
              .overrideWithValue(FakePortalAuthService()),
          portalRepositoryProvider.overrideWithValue(FakePortalRepository()),
          portalSessionStoreProvider
              .overrideWithValue(PortalSessionStore(_MemoryStore())),
          proofImagePickerProvider.overrideWithValue(picker),
        ],
      ),
    );
    await _settle(tester);

    // بلا لقطة: زر الإرسال معطّل (مرآة الويب !file).
    final submit = find.text('إرسال الإثبات للمدرس');
    expect(submit, findsOneWidget);

    await tester.ensureVisible(find.text('اختار صورة التحويل'));
    await tester.tap(find.text('اختار صورة التحويل'));
    await _settle(tester);
    expect(picker.calls, 1);
    expect(find.text('transfer.png'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    await expectLater(
      find.byType(PortalModeView),
      matchesGoldenFile('goldens/parity_portal_proof_picked_light.png'),
    );

    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await _settle(tester);
    expect(find.textContaining('وصل الإثبات للمدرس'), findsOneWidget);
    // اللقطة اتمسحت بعد النجاح كما الويب (setFile(null)).
    expect(find.text('اختار صورة التحويل'), findsOneWidget);
  });

  testWidgets('إشعارات: وجهتا الفواتير والنسخ الاحتياطي تنتقلان فعلًا',
      (tester) async {
    _phoneSize(tester, height: 1600);
    final items = [
      const AlertItem(
        kind: AlertKind.fin,
        text: 'طالب تجريبي عليه مستحقات',
        to: '/invoices',
        invoices: [
          AlertInvoiceRef(
            invoiceId: 'inv-1',
            periodMonth: '2026-11-01',
            groupName: 'مجموعة تجريبية',
            total: 500,
            paid: 200,
            balance: 300,
          ),
        ],
      ),
      const AlertItem(
        kind: AlertKind.backup,
        text: 'لا نسخة احتياطية منذ فترة',
        to: '/backup',
        silent: true,
      ),
    ];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const NotificationsView(),
        ),
        GoRoute(
          path: '/invoices',
          builder: (_, __) => const Scaffold(body: Text('شاشة الفواتير')),
        ),
        GoRoute(
          path: '/invoices/:id',
          builder: (_, __) => const Scaffold(body: Text('تفاصيل فاتورة')),
        ),
        GoRoute(
          path: '/backup',
          builder: (_, __) => const Scaffold(body: Text('شاشة النسخ')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsRepositoryProvider
              .overrideWithValue(_StubNotificationsRepository(items)),
          currentTeacherIdProvider.overrideWith((ref) async => 't-1'),
        ],
        child: MaterialApp.router(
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
          routerConfig: router,
        ),
      ),
    );
    await _settle(tester);

    await tester.tap(find.text('لا نسخة احتياطية منذ فترة'));
    await _settle(tester);
    expect(find.text('شاشة النسخ'), findsOneWidget);

    router.pop();
    await _settle(tester);
    await tester.tap(find.text('طالب تجريبي عليه مستحقات'));
    await _settle(tester);
    expect(find.text('شاشة الفواتير'), findsOneWidget);
  });

  testWidgets('إشعارات: أزرار واتساب وصفوف موسّعة بأسماء وروابط',
      (tester) async {
    _phoneSize(tester, height: 1600);
    final items = [
      const AlertItem(
        kind: AlertKind.absence,
        text: 'طالب غائب غاب 3 مرات',
        to: '/students/st-1',
        waUrl: 'https://wa.me/201000000000?text=hi',
      ),
      const AlertItem(
        kind: AlertKind.prepaid,
        text: 'باقات مجموعة تجريبية قربت تخلص',
        to: '/students?group=g1',
        prepaidMembers: [
          AlertPrepaidMember(
            studentId: 'st-1',
            studentName: 'طالب باقة',
            left: 1,
            prepaid: 8,
            waUrl: 'https://wa.me/201000000001?text=hi',
          ),
          AlertPrepaidMember(
            studentId: 'st-2',
            studentName: 'طالب بلا رقم',
            left: 0,
            prepaid: 8,
            waUrl: null,
          ),
        ],
      ),
    ];
    await tester.pumpWidget(
      _app(
        const NotificationsView(),
        [
          notificationsRepositoryProvider
              .overrideWithValue(_StubNotificationsRepository(items)),
          currentTeacherIdProvider.overrideWith((ref) async => 't-1'),
        ],
      ),
    );
    await _settle(tester);

    // زر واتساب على صف التنبيه نفسه (مرآة WaButton).
    expect(find.text('تذكير واتساب'), findsOneWidget);

    // توسيع الباقات: أسماء + زر واتساب + «لا رقم ولي أمر».
    await tester.tap(find.textContaining('عرض'));
    await _settle(tester);
    expect(find.text('طالب باقة'), findsOneWidget);
    expect(find.text('طالب بلا رقم'), findsOneWidget);
    expect(find.text('تذكير واتساب'), findsNWidgets(2));
    expect(find.text('لا رقم ولي أمر'), findsOneWidget);

    await expectLater(
      find.byType(NotificationsView),
      matchesGoldenFile('goldens/parity_notifications_actions_light.png'),
    );
  });
}
