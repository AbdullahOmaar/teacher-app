import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/ui/profile_content_view_model.dart';
import 'package:mister/features/profile/ui/profile_manage_view_model.dart';
import 'package:mister/features/profile/ui/profile_posts_view_model.dart';
import 'package:mister/features/profile/ui/profile_ratings_view_model.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';

import 'assistant_test_fakes.dart';
import 'profile_test_fakes.dart';

/// اختبارات F3-T5 — الفيوموديلات على الوهميات الحتمية
/// (بذور الديمو الحية: صف `me_tagryby` + منشوران + 0 محتوى +
/// 0 تقييمات؛ الوهمي `FakePlanRepository` يحاكي الحالة المستحقة —
/// قلب #163 اختفى حيًا، فالديمو الحي مقفول حتى قرار Q-1).
/// أصل الويب في الاختبارات هو أصل الديمو الموثّق (بلا dart-define
/// في `flutter test` — يُثبَّت عبر `AppConfig.webOriginForTest`).
final _anchor = DateTime(2026, 11, 28, 18, 30);

List<Override> _overrides({
  ProfileRepository? profile,
  HandleService? handle,
  PlanRepository? plan,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) =>
    [
      profileRepositoryProvider.overrideWithValue(
        profile ?? demoProfileRepository(),
      ),
      handleServiceProvider.overrideWithValue(handle ?? demoHandleService()),
      planRepositoryProvider.overrideWithValue(plan ?? FakePlanRepository()),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(handle: 'me_tagryby'),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ];

/// ينتظر تحميل الفيوموديل (microtask + تأخير الوهمي 250ms).
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  setUpAll(() {
    AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
  });
  tearDownAll(() {
    AppConfig.webOriginForTest = '';
  });

  group('ProfileManageViewModel', () {
    test('تحميل: مالك + مستحق + الاسم والرابط', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      container.read(profileManageViewModelProvider.notifier);
      await _settle();
      final state = container.read(profileManageViewModelProvider);
      expect(state.status, isA<UiData<ProfileManageData>>());
      expect(state.isOwner, isTrue);
      expect(state.displayHandle, 'me_tagryby');
      expect(
        state.publicUrl,
        'https://teacher-app-prod.pages.dev/t/me_tagryby',
      );
      expect(state.slugHintUrl, state.publicUrl);
      expect(state.data!.entitlements?.personalPage, isTrue);
      expect(state.data!.profile?.slug, 'me_tagryby');
      expect(state.data!.studentsCount, greaterThan(0));
    });

    test('بلا أصل مهيأ: الرابط null والتلميح مسار بلا رابط مكسور', () async {
      AppConfig.webOriginForTest = '';
      try {
        final container = ProviderContainer(overrides: _overrides());
        addTearDown(container.dispose);
        container.read(profileManageViewModelProvider.notifier);
        await _settle();
        final state = container.read(profileManageViewModelProvider);
        expect(state.publicUrl, isNull);
        expect(state.slugHintUrl, '/t/me_tagryby');
      } finally {
        AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
      }
    });

    test('قفل: بانر ظاهر عندما الاستحقاق false', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          plan: FakePlanRepository(personalPage: false),
        ),
      );
      addTearDown(container.dispose);
      // قراءة الـnotifier أولًا (قبل الانتظار) — وإلا يبدأ
      // التحميل بعد انتهاء `_settle` وينتهي الاختبار مبكرًا.
      container.read(profileManageViewModelProvider.notifier);
      await _settle();
      final state = container.read(profileManageViewModelProvider);
      expect(state.data!.entitlements?.personalPage, isFalse);
    });

    test('غير مالك: isOwner false', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
        ),
      );
      addTearDown(container.dispose);
      container.read(profileManageViewModelProvider.notifier);
      await _settle();
      final state = container.read(profileManageViewModelProvider);
      expect(state.isOwner, isFalse);
    });

    test('حفظ: ادعاء الاسم أولًا ثم upsert', () async {
      final repo = demoProfileRepository();
      final handle = demoHandleService();
      final container = ProviderContainer(
        overrides: _overrides(profile: repo, handle: handle),
      );
      addTearDown(container.dispose);
      final vm = container.read(profileManageViewModelProvider.notifier);
      await _settle();
      vm.setHandle('new_handle');
      await vm.save();
      expect(handle.claimed[FakeDatabase.teacherId], 'new_handle');
      final profile = await repo.myProfile(FakeDatabase.teacherId);
      expect(profile!.slug, 'new_handle');
      final state = container.read(profileManageViewModelProvider);
      expect(state.messageKey, 'profile_saved_toast');
    });

    test('حفظ: غياب دالة الاسم ⇒ مسار سلاج قديم آمن', () async {
      final repo = demoProfileRepository();
      final container = ProviderContainer(
        overrides: _overrides(
          profile: repo,
          handle: demoHandleService(functionsMissing: true),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(profileManageViewModelProvider.notifier);
      await _settle();
      vm.setHandle('new_handle');
      await vm.save();
      final profile = await repo.myProfile(FakeDatabase.teacherId);
      // السلاج القديم يحوّل الشرطة السفلية لشرطة.
      expect(profile!.slug, 'new-handle');
    });

    test('سكيما غائبة ⇒ حالة «قريبًا» المصممة', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          profile: demoProfileRepository(schemaMissing: true),
        ),
      );
      addTearDown(container.dispose);
      container.read(profileManageViewModelProvider.notifier);
      await _settle();
      final state = container.read(profileManageViewModelProvider);
      expect(state.schemaMissing, isTrue);
    });
  });

  group('ProfilePostsViewModel', () {
    test('تحميل منشورين + إنشاء + تبديل نشر + حذف', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(profilePostsViewModelProvider.notifier);
      await _settle();
      expect(container.read(profilePostsViewModelProvider).posts, hasLength(2));

      final created = await vm.save(
        input: const PostInput(
          title: 'جديد',
          body: 'نص جديد',
          isPublished: false,
        ),
      );
      expect(created, isTrue);
      expect(container.read(profilePostsViewModelProvider).posts, hasLength(3));

      final first = container.read(profilePostsViewModelProvider).posts.first;
      await vm.togglePublished(first);
      final toggled = container
          .read(profilePostsViewModelProvider)
          .posts
          .firstWhere((p) => p.id == first.id);
      expect(toggled.isPublished, !first.isPublished);

      vm.requestDelete(first.id);
      await vm.confirmDelete();
      expect(container.read(profilePostsViewModelProvider).posts, hasLength(2));
      expect(
        container.read(profilePostsViewModelProvider).messageKey,
        'profile_saved_toast',
      );
    });

    test('حفظ بلا عنوان ⇒ خطأ عنوان مطلوب', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(profilePostsViewModelProvider.notifier);
      await _settle();
      final saved = await vm.save(
        input: const PostInput(title: ' ', body: 'نص', isPublished: false),
      );
      expect(saved, isFalse);
      expect(
        container.read(profilePostsViewModelProvider).errorKey,
        'profile_err_title_required',
      );
    });
  });

  group('ProfileContentViewModel', () {
    test('تحميل فارغ + إنشاء كورس + فرض الرابط/النص حسب النوع', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(profileContentViewModelProvider.notifier);
      await _settle();
      expect(container.read(profileContentViewModelProvider).items, isEmpty);

      final created = await vm.save(
        input: const ContentInput(
          kind: ProfileContentKind.course,
          title: 'كورس',
          description: null,
          body: null,
          externalUrl: 'https://example.com/c.mp4',
          isPublished: false,
        ),
      );
      expect(created, isTrue);
      final item = container.read(profileContentViewModelProvider).items.single;
      expect(item.externalUrl, 'https://example.com/c.mp4');
      expect(item.body, isNull);

      // مقال يُمرَّر معه رابط ⇒ يُجبَر الرابط null ويُحفَظ النص.
      final createdArticle = await vm.save(
        input: const ContentInput(
          kind: ProfileContentKind.article,
          title: 'مقال',
          description: null,
          body: 'نص المقال',
          externalUrl: 'https://example.com/ignored.mp4',
          isPublished: false,
        ),
      );
      expect(createdArticle, isTrue);
      final article = container
          .read(profileContentViewModelProvider)
          .items
          .firstWhere((c) => c.kind == ProfileContentKind.article);
      expect(article.body, 'نص المقال');
      expect(article.externalUrl, isNull);
    });

    test('مقال بلا نص / كورس بلا رابط ⇒ خطأ التحقق', () async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      final vm = container.read(profileContentViewModelProvider.notifier);
      await _settle();
      expect(
        await vm.save(
          input: const ContentInput(
            kind: ProfileContentKind.article,
            title: 'مقال',
            description: null,
            body: null,
            externalUrl: null,
            isPublished: false,
          ),
        ),
        isFalse,
      );
      expect(
        container.read(profileContentViewModelProvider).errorKey,
        'profile_err_body_required',
      );
      expect(
        await vm.save(
          input: const ContentInput(
            kind: ProfileContentKind.course,
            title: 'كورس',
            description: null,
            body: null,
            externalUrl: null,
            isPublished: false,
          ),
        ),
        isFalse,
      );
      expect(
        container.read(profileContentViewModelProvider).errorKey,
        'profile_err_url_invalid',
      );
    });
  });

  group('ProfileRatingsViewModel', () {
    test('تحميل + اسم المراجع «—» عند غيابه + إخفاء/إظهار', () async {
      final container = ProviderContainer(
        overrides: _overrides(
          profile: demoProfileRepository(withSampleRatings: true),
        ),
      );
      addTearDown(container.dispose);
      final vm = container.read(profileRatingsViewModelProvider.notifier);
      await _settle();
      final state = container.read(profileRatingsViewModelProvider);
      expect(state.ratings, hasLength(1));
      final rating = state.ratings.single;
      expect(rating.stars, 5);
      // معرّف طالب العينة `student-1` ليس في بذور الطلاب ⇒ '—'.
      expect(state.reviewerName(rating), '—');

      await vm.toggleHidden(rating);
      final after = container.read(profileRatingsViewModelProvider);
      expect(after.ratings.single.isHidden, isTrue);
      expect(after.messageKey, 'profile_saved_toast');

      await vm.toggleHidden(after.ratings.single);
      expect(
        container.read(profileRatingsViewModelProvider).ratings.single.isHidden,
        isFalse,
      );
    });
  });
}
