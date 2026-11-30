import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/fake_handle_service.dart';
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';

/// بذور الديمو الحية لاختبارات F3-T5 (تحضير F3-T4 §٢).
///
/// الـFake في طبقة البيانات (F3-T4) فارغ افتراضيًا — بلا بذور،
/// وحقوله عامة ليزرعها الاختبار. هذه الدالة تزرع بذور الديمو:
/// ملف `me_tagryby` (عنوان «مدرس فيزياء ثانوي»، `is_public=true`)
/// + منشوران + 0 محتوى + 0 تقييمات؛ والسلاج `mr_abdullah` محجوز
/// لمدرّس آخر (لاختبار تعارض التفرد). التواريخ مثبّتة على مرساة
/// الاختبارات (سبت 2026-11-28 18:30) فلا تتعفّن الذهبيات.
FakeProfileRepository demoProfileRepository({
  DateTime? now,
  bool schemaMissing = false,
  bool withSampleContent = false,
  bool withSampleRatings = false,
}) {
  final at = now ?? DateTime(2026, 11, 28, 18, 30);
  final repo = FakeProfileRepository();
  if (schemaMissing) {
    repo.errorToThrow = AppError.fromPostgresCode('PGRST205');
    return repo;
  }
  repo.profile = TeacherProfile(
    teacherId: FakeDatabase.teacherId,
    slug: 'me_tagryby',
    headline: 'مدرس فيزياء ثانوي',
    bio: null,
    coverImageUrl: null,
    isPublic: true,
    createdAt: at.subtract(const Duration(days: 40)),
    updatedAt: at.subtract(const Duration(days: 2)),
  );
  repo.slugOwners['me_tagryby'] = FakeDatabase.teacherId;
  repo.slugOwners['mr_abdullah'] = 'other-teacher';
  repo.posts.addAll([
    ProfilePost(
      id: 'post-1',
      teacherId: FakeDatabase.teacherId,
      title: 'مراجعة الفيزياء للثانوية العامة',
      body: 'مراجعة شاملة على الوحدة الأولى — الحصة الجاية السبت.',
      isPublished: true,
      sortOrder: 0,
      createdAt: at.subtract(const Duration(days: 2)),
      updatedAt: at.subtract(const Duration(days: 2)),
    ),
    ProfilePost(
      id: 'post-2',
      teacherId: FakeDatabase.teacherId,
      title: 'جدول المراجعات الأسبوعية',
      body: 'مسودة جدول المراجعات — يُنشر بعد المراجعة.',
      isPublished: false,
      sortOrder: 0,
      createdAt: at.subtract(const Duration(days: 5)),
      updatedAt: at.subtract(const Duration(days: 5)),
    ),
  ]);
  if (withSampleContent) {
    repo.contents.add(
      ProfileContent(
        id: 'content-1',
        teacherId: FakeDatabase.teacherId,
        kind: ProfileContentKind.article,
        title: 'كيف تذاكر الفيزياء بذكاء',
        description: 'خطة مذاكرة عملية للثانوية العامة.',
        body: 'ابدأ بالأساسيات ثم حلّ المسائل…',
        externalUrl: null,
        isPublished: true,
        sortOrder: 0,
        createdAt: at.subtract(const Duration(days: 9)),
        updatedAt: at.subtract(const Duration(days: 9)),
      ),
    );
  }
  if (withSampleRatings) {
    repo.ratings.add(
      TeacherRating(
        id: 'rating-1',
        teacherId: FakeDatabase.teacherId,
        studentId: 'student-1',
        reviewerKind: ProfileReviewerKind.guardian,
        guardianId: 'guardian-1',
        stars: 5,
        comment: 'شرح ممتاز ومتابعة مستمرة.',
        isHidden: false,
        createdAt: at.subtract(const Duration(days: 3)),
        updatedAt: at.subtract(const Duration(days: 3)),
      ),
    );
  }
  return repo;
}

/// خدمة اسم وهمية ببذور الديمو: الاسم الحالي `me_tagryby`
/// (في خريطة المُدّعاة)، و`mr_abdullah` مأخوذ (لاختبار التعارض).
/// `functionsMissing` يحاكي ما قبل 0085 (فحص null + ادعاء يرمي
/// `common_schema_missing` — فيسقط الحفظ للمسار القديم).
FakeHandleService demoHandleService({bool functionsMissing = false}) {
  final service = FakeHandleService()
    ..functionsMissing = functionsMissing;
  service.claimed[FakeDatabase.teacherId] = 'me_tagryby';
  service.availability['mr_abdullah'] = const HandleAvailability(
    available: false,
    reason: HandleAvailabilityReason.taken,
    handle: 'mr_abdullah',
  );
  return service;
}
