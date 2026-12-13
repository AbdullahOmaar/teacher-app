// مزامنة 2026-12-10 — دروس/صفحة عامة/صور/قفل باقة: وحدات نقية
// + ريبو وهمي + فيوموديلات + ودجت الصفحة العامة وقفل النموذج.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/profile/ui/profile_lessons_view_model.dart';
import 'package:mister/features/profile/ui/public_profile_view.dart';
import 'package:mister/l10n/app_localizations.dart';

ProfileContent _course() => ProfileContent(
      id: 'c1',
      teacherId: 't1',
      kind: ProfileContentKind.course,
      title: 'كورس النحو',
      isPublished: true,
      sortOrder: 0,
      createdAt: DateTime(2026, 11, 28),
      updatedAt: DateTime(2026, 11, 28),
    );

LessonInput _lesson(String title, int order) => LessonInput(
      courseId: 'c1',
      title: title,
      kind: ProfileLessonKind.video,
      externalUrl: 'https://youtu.be/dQw4w9WgXcQ',
      durationLabel: '12:30',
      isPublished: true,
      sortOrder: order,
    );

PublicProfile _publicPage() => const PublicProfile(
      displayName: 'أستاذ أحمد',
      slug: 'ahmed',
      headline: 'لغة عربية',
      bio: 'نبذة تعريفية',
      brandName: 'سنتر النور',
      posts: [],
      articles: [],
      books: [],
      courses: [
        PublicProfileLinkItem(
          id: 'c1',
          title: 'كورس النحو',
          externalUrl: 'https://example.com/course',
          lessons: [
            PublicProfileLesson(
              id: 'l1',
              title: 'الدرس الأول',
              kind: ProfileLessonKind.video,
              externalUrl: 'https://youtu.be/dQw4w9WgXcQ',
              durationLabel: '12:30',
            ),
            PublicProfileLesson(
              id: 'l2',
              title: 'الدرس الثاني',
              kind: ProfileLessonKind.article,
              body: 'نص الدرس',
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
          comment: 'ممتاز',
          reviewerKind: ProfileReviewerKind.guardian,
          studentName: 'سارة محمد',
          createdAt: '2026-11-20T10:00:00Z',
        ),
      ],
      bookingAvailable: true,
    );

Widget _harness(Widget child, List<Override> overrides) => ProviderScope(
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
        home: child,
      ),
    );

void main() {
  group('يوتيوب + مدة (مرآة youtube.ts/lessons.ts)', () {
    test('فيديو بأشكاله وقائمة ومرفوض', () {
      expect(
        parseYouTubeUrl('https://youtu.be/dQw4w9WgXcQ'),
        isA<YouTubeVideoRef>(),
      );
      expect(
        parseYouTubeUrl('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3'),
        isA<YouTubeVideoRef>(),
      );
      expect(
        parseYouTubeUrl(
          'https://www.youtube.com/playlist?list=PL1234567890abc',
        ),
        isA<YouTubePlaylistRef>(),
      );
      expect(parseYouTubeUrl('https://example.com/video'), isNull);
      expect(parseYouTubeUrl('https://youtu.be/short'), isNull);
    });

    test('مدة: تحليل ساعة فقط وإجمالي لا يضلّل بصفر', () {
      expect(parseDurationLabelSeconds('12:30'), 750);
      expect(parseDurationLabelSeconds('1:05:00'), 3900);
      expect(parseDurationLabelSeconds('١٢:٣٠'), 750);
      expect(parseDurationLabelSeconds('ربع ساعة'), isNull);
      expect(totalDurationLabel(['12:30', '7:30']), '20:00');
      expect(totalDurationLabel(['ربع ساعة', null]), isNull);
    });
  });

  group('تحقق درس/ملفات/مسارات تخزين', () {
    test('قائمة تشغيل فيديو فقط وفيديو يوتيوب صحيح', () {
      expect(
        validateLessonInput(
          const LessonInput(
            courseId: 'c1',
            title: 'درس',
            kind: ProfileLessonKind.pdf,
            externalUrl: 'https://example.com/a.pdf',
            isPublished: false,
            sortOrder: 0,
          ),
          ProfileContentKind.playlist,
        ),
        'profile_err_lesson_kind_for_playlist',
      );
      expect(
        validateLessonInput(
          const LessonInput(
            courseId: 'c1',
            title: 'درس',
            kind: ProfileLessonKind.video,
            externalUrl: 'https://example.com/v',
            isPublished: false,
            sortOrder: 0,
          ),
          ProfileContentKind.course,
        ),
        'profile_err_lesson_video_invalid',
      );
      expect(
        validateLessonInput(_lesson('درس', 0), ProfileContentKind.course),
        isNull,
      );
    });

    test('PDF وصورة ومسارات تنظيف', () {
      expect(
        validateBookPdfFile(
          contentType: 'image/png',
          size: 10,
          name: 'a.png',
        ),
        'profile_err_pdf_invalid',
      );
      expect(
        validateBookPdfFile(
          contentType: 'application/pdf',
          size: 21 * 1024 * 1024,
          name: 'a.pdf',
        ),
        'profile_err_pdf_too_large',
      );
      expect(
        validateProfileImageFile(contentType: 'image/gif', size: 10),
        'profile_img_format_invalid',
      );
      expect(
        bookFileStoragePath(
          'https://x.supabase.co/storage/v1/object/public/'
          'teacher-content/t1/books/a.pdf',
        ),
        't1/books/a.pdf',
      );
      expect(bookFileStoragePath('https://example.com/a.pdf'), isNull);
      expect(
        profileImageStoragePath(
          'https://x.supabase.co/storage/v1/object/public/'
          'brand-logos/t1/avatar.jpg',
        ),
        't1/avatar.jpg',
      );
      expect(profileImageStoragePath('https://example.com/a.jpg'), isNull);
    });
  });

  group('محلّلات صارمة (صفحة عامة + حالة باقة)', () {
    test('حالة باقة: صريح فقط وإلا غير معروفة', () {
      expect(
        PersonalPageStatus.tryParse(const {
          'entitled': false,
          'has_profile': true,
          'is_public': false,
          'slug': 'ahmed',
        })?.entitled,
        isFalse,
      );
      expect(PersonalPageStatus.tryParse(null), isNull);
      expect(
        PersonalPageStatus.tryParse(const {'entitled': 'no'}),
        isNull,
      );
    });

    test('صفحة عامة: غير موجودة وروابط غير آمنة تُصفَّر', () {
      String? url(String bucket, String path) => 'https://cdn/$bucket/$path';
      expect(
        parsePublicProfile(const {'found': false}, publicStorageUrl: url),
        isNull,
      );
      final page = parsePublicProfile(
        const {
          'found': true,
          'teacher': {
            'display_name': 'أستاذ أحمد',
            'slug': 'ahmed',
            'avatar_url': 'javascript:alert(1)',
            'plan_slug': 'pro',
          },
          'courses': [
            {
              'id': 'c1',
              'title': 'كورس',
              'external_url': 'https://example.com/course',
              'lessons': [
                {
                  'id': 'l1',
                  'title': 'درس',
                  'lesson_kind': 'video',
                  'external_url': 'https://youtu.be/dQw4w9WgXcQ',
                  'duration_label': '12:30',
                },
              ],
            },
          ],
          'booking': {'available': true},
        },
        publicStorageUrl: url,
      );
      expect(page?.avatarUrl, isNull);
      expect(page?.courses.single.lessons.single.title, 'درس');
      expect(page?.bookingAvailable, isTrue);
    });
  });

  group('ريبو وهمي: دروس وصور وتنظيف', () {
    test('CRUD دروس + ترتيب + تنظيف ملف عند الحذف', () async {
      final repo = FakeProfileRepository();
      await repo.createLesson('t1', _lesson('أول', 0));
      await repo.createLesson(
        't1',
        const LessonInput(
          courseId: 'c1',
          title: 'ملف',
          kind: ProfileLessonKind.pdf,
          externalUrl: 'https://x.supabase.co/storage/v1/object/public/'
              'teacher-content/t1/lessons/a.pdf',
          isPublished: true,
          sortOrder: 1,
        ),
      );
      var lessons = await repo.myLessons('t1');
      expect(lessons.map((l) => l.title), ['أول', 'ملف']);
      await repo.deleteLesson(lessons[1].id);
      expect(repo.removedStoragePaths, ['t1/lessons/a.pdf']);
      lessons = await repo.myLessons('t1');
      expect(lessons, hasLength(1));
    });

    test('رفع صورة ينظّف القديمة مختلفة الامتداد فقط', () async {
      final repo = FakeProfileRepository();
      final url = await repo.uploadProfileImage(
        't1',
        ProfileImageKind.avatar,
        bytes: [1, 2, 3],
        contentType: 'image/png',
        currentUrl: 'https://x.supabase.co/storage/v1/object/public/'
            'brand-logos/t1/avatar.jpg',
      );
      expect(url, endsWith('brand-logos/t1/avatar.png'));
      expect(repo.removedStoragePaths, ['t1/avatar.jpg']);
      await repo.updateOwnAvatarUrl('t1', url);
      expect(repo.savedAvatarUrl, url);
    });
  });

  test('فيوموديل الدروس: نقل يطبّع الترتيب ونشر يبدّل', () async {
    final repo = FakeProfileRepository();
    await repo.createLesson('t1', _lesson('أول', 0));
    await repo.createLesson('t1', _lesson('ثانٍ', 1));
    final container = ProviderContainer(
      overrides: [
        profileRepositoryProvider.overrideWithValue(repo),
        currentTeacherIdProvider.overrideWith((ref) async => 't1'),
      ],
    );
    addTearDown(container.dispose);
    final provider = profileLessonsViewModelProvider(_course());
    container.listen(provider, (_, __) {});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final vm = container.read(provider.notifier);
    expect(container.read(provider).items.map((l) => l.title), ['أول', 'ثانٍ']);
    await vm.move(container.read(provider).items[1], -1);
    expect(container.read(provider).items.map((l) => l.title), ['ثانٍ', 'أول']);
    expect(container.read(provider).items.map((l) => l.sortOrder), [0, 1]);
    await vm.togglePublished(container.read(provider).items.first);
    expect(container.read(provider).items.first.isPublished, isFalse);
  });

  testWidgets('الصفحة العامة: تبويبات وحجز وكورس بدروسه ومراجعات',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeProfileRepository()..publicPage = _publicPage();
    await tester.pumpWidget(
      _harness(
        const PublicProfileView(slug: 'ahmed'),
        [profileRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('أستاذ أحمد'), findsWidgets);
    expect(find.text('احجز مكانك'), findsWidgets);
    expect(find.text('نبذة تعريفية'), findsOneWidget);

    await tester.ensureVisible(find.text('الكورسات'));
    await tester.tap(find.text('الكورسات'));
    await tester.pumpAndSettle();
    expect(find.text('كورس النحو'), findsOneWidget);
    expect(find.textContaining('2 درس'), findsOneWidget);
    expect(find.text('افتح الكورس'), findsOneWidget);

    await tester.tap(find.text('افتح الكورس'));
    await tester.pumpAndSettle();
    expect(find.text('الدرس الأول'), findsWidgets);
    expect(find.text('الدرس الثاني'), findsOneWidget);
  });

  testWidgets('صفحة غير موجودة: حالة واحدة مصممة', (tester) async {
    final repo = FakeProfileRepository();
    await tester.pumpWidget(
      _harness(
        const PublicProfileView(slug: 'nope'),
        [profileRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('الصفحة غير متاحة'), findsOneWidget);
  });
}
