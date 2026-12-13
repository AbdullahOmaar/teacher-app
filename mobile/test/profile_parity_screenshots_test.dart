// لقطات 375px لمزامنة 2026-12-10: الصفحة العامة الأصلية +
// مدير الدروس — عربي RTL فاتح/داكن، ساعة مثبّتة.
// التوليد: flutter test --update-goldens test/profile_parity_screenshots_test.dart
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
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/ui/profile_lessons_view.dart';
import 'package:mister/features/profile/ui/public_profile_view.dart';
import 'package:mister/l10n/app_localizations.dart';

FakeProfileRepository _repo() {
  final repo = FakeProfileRepository();
  repo.publicPage = const PublicProfile(
    displayName: 'أستاذ أحمد',
    slug: 'ahmed',
    headline: 'لغة عربية',
    bio: 'مدرّس لغة عربية بخبرة عشر سنين، شرح مبسّط ومتابعة مستمرة.',
    brandName: 'سنتر النور',
    posts: [],
    articles: [],
    books: [],
    courses: [
      PublicProfileLinkItem(
        id: 'c1',
        title: 'كورس النحو الشامل',
        description: 'من الصفر حتى الإتقان',
        externalUrl: 'https://example.com/course',
        lessons: [
          PublicProfileLesson(
            id: 'l1',
            title: 'الدرس الأول: الكلام وأقسامه',
            kind: ProfileLessonKind.video,
            externalUrl: 'https://youtu.be/dQw4w9WgXcQ',
            durationLabel: '12:30',
          ),
          PublicProfileLesson(
            id: 'l2',
            title: 'الدرس الثاني: الإعراب',
            kind: ProfileLessonKind.article,
            body: 'نص الدرس الثاني',
            durationLabel: '7:30',
          ),
        ],
      ),
    ],
    playlists: [],
    ratingsCount: 2,
    ratingsAverage: 4.5,
    ratings: [
      PublicProfileRatingItem(
        id: 'r1',
        stars: 5,
        comment: 'شرح ممتاز ومتابعة رائعة',
        reviewerKind: ProfileReviewerKind.guardian,
        studentName: 'سارة محمد',
        createdAt: '2026-11-20T10:00:00Z',
      ),
    ],
    bookingAvailable: true,
  );
  repo.lessons.addAll([
    ProfileLesson(
      id: 'l1',
      teacherId: 't1',
      courseId: 'c1',
      title: 'الدرس الأول: الكلام وأقسامه',
      kind: ProfileLessonKind.video,
      externalUrl: 'https://youtu.be/dQw4w9WgXcQ',
      durationLabel: '12:30',
      isPublished: true,
      sortOrder: 0,
      createdAt: DateTime(2026, 11, 28),
      updatedAt: DateTime(2026, 11, 28),
    ),
    ProfileLesson(
      id: 'l2',
      teacherId: 't1',
      courseId: 'c1',
      title: 'الدرس الثاني: الإعراب',
      kind: ProfileLessonKind.article,
      body: 'نص الدرس الثاني',
      durationLabel: '7:30',
      isPublished: false,
      sortOrder: 1,
      createdAt: DateTime(2026, 11, 28),
      updatedAt: DateTime(2026, 11, 28),
    ),
  ]);
  return repo;
}

ProfileContent _course() => ProfileContent(
      id: 'c1',
      teacherId: 't1',
      kind: ProfileContentKind.course,
      title: 'كورس النحو الشامل',
      isPublished: true,
      sortOrder: 0,
      createdAt: DateTime(2026, 11, 28),
      updatedAt: DateTime(2026, 11, 28),
    );

Widget _harness(Widget child, {required bool dark}) {
  final repo = _repo();
  return ProviderScope(
    overrides: [
      profileRepositoryProvider.overrideWithValue(repo),
      currentTeacherIdProvider.overrideWith((ref) async => 't1'),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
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
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: child),
    ),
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

    testWidgets('لقطة الصفحة العامة 375px ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(const PublicProfileView(slug: 'ahmed'), dark: dark),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await expectLater(
        find.byType(PublicProfileView),
        matchesGoldenFile('goldens/profile_public_$suffix.png'),
      );
    });

    testWidgets('لقطة مدير الدروس 375px ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(ProfileLessonsSheet(parent: _course()), dark: dark),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await expectLater(
        find.byType(ProfileLessonsSheet),
        matchesGoldenFile('goldens/profile_lessons_$suffix.png'),
      );
    });
  }
}
