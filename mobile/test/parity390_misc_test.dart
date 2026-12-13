import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/entitlements/domain/feature_states.dart';
import 'package:mister/features/entitlements/ui/feature_gate.dart';
import 'package:mister/features/export/data/fake_export_repository.dart';
import 'package:mister/features/export/ui/export_view.dart';
import 'package:mister/features/export/ui/export_view_model.dart';
import 'package:mister/features/legal/ui/privacy_view.dart';
import 'package:mister/features/quran/ui/quran_view.dart';
import 'package:mister/features/settings/ui/more_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// قياس الشاشات الأربع الباقية على ٣٩٠×٨٤٤ — مرآة مسارات الويب
/// `/quran` · `/more` · `/export` · `/privacy`.
///
/// `/more` و`/export` شاشتان تعيشان **داخل القشرة** (`AppShell` هو اللي
/// بيرجّع `Scaffold`) وبلا `Scaffold` بتاعهما بقصد — فالتست بيلفّهما في
/// `Scaffold` بديل عن القشرة، وإلا `InkWell` بيقع بـ«No Material widget
/// found» وده عيب في الهارنس مش في الشاشة.
Widget _harness(Widget child, {ParsedFeatureStates? features}) {
  return ProviderScope(
    overrides: [
      if (features != null)
        featureStatesProvider.overrideWith((ref) async => features),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      exportRepositoryProvider.overrideWithValue(FakeExportRepository()),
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
      home: child,
    ),
  );
}

Future<void> _shoot(WidgetTester tester, Widget view, String golden) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_harness(view));
  await tester.pump();
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(golden));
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

  testWidgets('٣٩٠×٨٤٤ — /quran', (tester) async {
    await _shoot(
      tester,
      const QuranView(),
      'goldens/parity390_quran_light.png',
    );
  });

  testWidgets('٣٩٠×٨٤٤ — /more', (tester) async {
    await _shoot(
      tester,
      const Scaffold(body: MoreView()),
      'goldens/parity390_more_light.png',
    );
  });

  testWidgets('More omits hidden rows and labels locked rows', (tester) async {
    await tester.pumpWidget(
      _harness(
        const Scaffold(body: MoreView()),
        features: parseFeatureStates({
          'states': {'groups': 'hidden', 'analytics': 'plan_locked'},
          'unlock_plans': {'analytics': 'pro'},
        }),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(MoreView)));
    expect(
      find.text(l10n.settings_more_groups, skipOffstage: false),
      findsNothing,
    );
    final badge = tester.widget<FeaturePlanBadge>(
      find.byType(FeaturePlanBadge, skipOffstage: false),
    );
    expect(badge.plan, 'pro');
  });

  testWidgets('A locked standalone feature renders its lock, not its page',
      (tester) async {
    await tester.pumpWidget(
      _harness(
        const FeatureGate(
          featureKey: 'analytics',
          standalone: true,
          child: Text('FEATURE-CONTENT'),
        ),
        features: parseFeatureStates({
          'states': {'analytics': 'plan_locked'},
          'unlock_plans': {'analytics': 'pro'},
        }),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FeatureLockView), findsOneWidget);
    expect(find.text('FEATURE-CONTENT'), findsNothing);
    expect(
      tester.widget<FeaturePlanBadge>(find.byType(FeaturePlanBadge)).plan,
      'pro',
    );
  });

  testWidgets('٣٩٠×٨٤٤ — /export', (tester) async {
    await _shoot(
      tester,
      const Scaffold(body: ExportView()),
      'goldens/parity390_export_light.png',
    );
  });

  testWidgets('٣٩٠×٨٤٤ — /privacy', (tester) async {
    await _shoot(
      tester,
      const PrivacyView(),
      'goldens/parity390_privacy_light.png',
    );
  });
}
