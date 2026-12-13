import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/push/data/push_messaging_gateway.dart';
import 'package:mister/features/push/data/push_token_repository.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/settings_push_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مرساة «الآن» الثابتة: «آخر ملخص اتبعت» في البذرة = أمس، فاللقطة
/// الملتقطة 2026-12-12 تحتاج ساعة مثبّتة على نفس اليوم وإلا انزاح
/// التاريخ يومًا كل يوم (نفس سابقة F2-T2).
final DateTime _pinnedNow = DateTime(2026, 12, 12, 18, 30);

/// قياس شاشة «إشعارات Push» على ٣٩٠×٨٤٤ — مرآة `/settings/push`
/// في الويب: عنوان الصفحة + بطاقة الاشتراك + «الملخص اليومي».
class _FakeGateway implements PushMessagingGateway {
  @override
  Future<String?> currentToken() async => null;

  @override
  Stream<String> get tokenRefreshes => const Stream.empty();

  @override
  Future<bool> requestPermission() async => false;
}

class _NoopService implements SupabaseService {
  @override
  String? get currentUserId => 'user-1';

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {}

  @override
  Future<void> deleteRow(
    String table, {
    required Map<String, Object> filters,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

Widget _harness() {
  final gateway = _FakeGateway();
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      pushMessagingGatewayProvider.overrideWithValue(gateway),
      pushTokenRepositoryProvider.overrideWithValue(
        PushTokenRepository(
          _NoopService(),
          gateway,
          enabled: false,
          platformOverride: 'android',
        ),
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
      theme: AppTheme.light(),
      home: const SettingsPushView(),
    ),
  );
}

void main() {
  setUpAll(() async {
    FakeDatabase.nowFn = () => _pinnedNow;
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

  testWidgets('٣٩٠×٨٤٤ — شاشة إشعارات Push', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SettingsPushView),
      matchesGoldenFile('goldens/parity390_push_screen_light.png'),
    );
  });
}
