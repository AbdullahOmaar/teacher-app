import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/features/settings/ui/settings_view_model.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/ui/team_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

List<Override> _overrides({required bool owner}) => [
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      teamRepositoryProvider.overrideWithValue(FakeTeamRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(
        FakeAuthGateway(
          currentUserEmail: 'teacher@example.com',
          emailUnconfirmed: true,
        ),
      ),
      settingsAccessProvider.overrideWith(
        (ref) async => SettingsAccess(
          managedCentreId: FakeDatabase.teacherId,
          isOwnerWorkspace: owner,
          ownHandle: 'my.centre',
        ),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(Widget child, {required bool dark, required bool owner}) {
  return ProviderScope(
    overrides: _overrides(owner: owner),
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
  required bool owner,
}) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(screen, dark: dark, owner: owner));
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump();
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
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

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('لقطة إعدادات مساعد عنده سنتره 375px ($suffix)',
        (tester) async {
      await _shot(
        tester,
        'settings_permissions_assistant_$suffix',
        const SettingsView(),
        dark: dark,
        owner: false,
      );
    });

    testWidgets('لقطة إعدادات المالك 375px ($suffix)', (tester) async {
      await _shot(
        tester,
        'settings_permissions_owner_$suffix',
        const SettingsView(),
        dark: dark,
        owner: true,
      );
    });

    testWidgets('لقطة فريق باليوزرنيم والدليل 375px ($suffix)',
        (tester) async {
      await _shot(
        tester,
        'settings_permissions_team_$suffix',
        const TeamView(),
        dark: dark,
        owner: true,
      );
    });
  }
}
