// لقطة `/profile` (صفحة المدرّس الحالي) على ٣٩٠×٨٤٤ جوّه الشل،
// بالثيم الغامق — نفس حالة الويب المقاس عليها.
// التوليد: flutter test --update-goldens test/parity390_profile_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/router/app_router.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'assistant_test_fakes.dart';
import 'package:mister/features/profile/ui/profile_owner_view.dart';
import 'package:mister/features/profile/ui/public_profile_view.dart'
    show ownerStudentsCountProvider;
import 'package:mister/l10n/app_localizations.dart';

FakeProfileRepository _repo() {
  final repo = FakeProfileRepository();
  repo.profile = TeacherProfile(
    teacherId: FakeDatabase.teacherId,
    slug: 'ahmed',
    headline: 'لغة عربية',
    bio: 'مدرّس لغة عربية بخبرة عشر سنين، شرح مبسّط ومتابعة مستمرة.',
    isPublic: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
  repo.publicPage = const PublicProfile(
    displayName: 'أستاذ أحمد',
    slug: 'ahmed',
    headline: 'لغة عربية',
    bio: 'مدرّس لغة عربية بخبرة عشر سنين، شرح مبسّط ومتابعة مستمرة.',
    brandName: 'سنتر النور',
    planSlug: 'pro',
    posts: [],
    articles: [],
    books: [],
    courses: [],
    playlists: [],
    ratingsCount: 0,
    ratingsAverage: 0,
    ratings: [],
  );
  return repo;
}

Widget _app(WidgetTester tester) {
  final guard = SessionGuard()..update(true);
  final router = createAppRouter(guard, initialLocation: '/profile');
  return ProviderScope(
    overrides: [
      profileRepositoryProvider.overrideWithValue(_repo()),
      // مالك الصفحة: نفس المستخدم + نفس الـhandle عشان isOwner يبقى true
      // وتظهر أزرار المالك وشارة الخطة زي الويب.
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      teacherRepositoryProvider
          .overrideWithValue(FakeTeacherRepository(handle: 'ahmed')),
      ownerStudentsCountProvider.overrideWith((ref) async => 0),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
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
      theme: AppTheme.dark(),
      routerConfig: router,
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

  testWidgets('صفحة المدرّس الحالي على ٣٩٠×٨٤٤ جوّه الشل', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(tester));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(ProfileOwnerView), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_profile_dark.png'),
    );
  });
}
