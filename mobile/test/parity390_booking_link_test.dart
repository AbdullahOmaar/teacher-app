import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';

import 'assistant_test_fakes.dart';
import 'f3t9_test_fakes.dart';
import 'package:mister/features/settings/ui/settings_booking_link_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قياس «صفحة الحجز العامة» على ٣٩٠×٨٤٤ — مرآة
/// `/settings/booking-link` في الويب: عنوان الصفحة + بطاقة الرابط.
Widget _harness() {
  return ProviderScope(
    overrides: [
      enrolRepositoryProvider.overrideWithValue(FakeEnrolRepository()),
      enrolShareServiceProvider.overrideWithValue(FakeEnrolShareService()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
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
      home: const SettingsBookingLinkView(),
    ),
  );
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

  testWidgets('٣٩٠×٨٤٤ — صفحة الحجز العامة', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SettingsBookingLinkView),
      matchesGoldenFile('goldens/parity390_booking_link_light.png'),
    );
  });
}
