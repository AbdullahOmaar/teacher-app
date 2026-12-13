// موديلات الملف العام — عقود v3.3 §9-3 (F3-T4 — خط أ).
// منقولة حرفيًا من `src/types/database.ts` + `src/features/profile/api.ts`
// (TeacherProfileRow / TeacherProfilePostRow / TeacherProfileContentRow /
// TeacherProfileRatingRow) و`src/features/auth/api.ts` (HandleAvailability).
// القيم السلكية (kind / reviewer_kind / reason) هي سلاسل الويب نفسها.

/// نوع عنصر المحتوى — مرآة ProfileContentKind في الويب.
enum ProfileContentKind { article, book, course, playlist }

/// نوع المراجع في التقييم — مرآة ProfileReviewerKind في الويب.
enum ProfileReviewerKind { guardian, student }

/// صف `teacher_profiles` — ملف المدرّس العام.
class TeacherProfile {
  const TeacherProfile({
    required this.teacherId,
    required this.slug,
    this.headline,
    this.bio,
    this.coverImageUrl,
    required this.isPublic,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TeacherProfile.fromJson(Map<String, dynamic> json) => TeacherProfile(
        teacherId: json['teacher_id'] as String,
        slug: json['slug'] as String,
        headline: json['headline'] as String?,
        bio: json['bio'] as String?,
        coverImageUrl: json['cover_image_url'] as String?,
        isPublic: json['is_public'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String teacherId;
  final String slug;
  final String? headline;
  final String? bio;
  final String? coverImageUrl;
  final bool isPublic;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// صف `teacher_profile_posts` — منشورات الملف العام.
class ProfilePost {
  const ProfilePost({
    required this.id,
    required this.teacherId,
    required this.title,
    required this.body,
    required this.isPublished,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProfilePost.fromJson(Map<String, dynamic> json) => ProfilePost(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        isPublished: json['is_published'] as bool,
        sortOrder: json['sort_order'] as int,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String title;
  final String body;
  final bool isPublished;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// صف `teacher_profile_content` — عناصر محتوى الملف العام.
class ProfileContent {
  const ProfileContent({
    required this.id,
    required this.teacherId,
    required this.kind,
    required this.title,
    this.description,
    this.body,
    this.externalUrl,
    required this.isPublished,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProfileContent.fromJson(Map<String, dynamic> json) => ProfileContent(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        kind: ProfileContentKind.values.byName(json['kind'] as String),
        title: json['title'] as String,
        description: json['description'] as String?,
        body: json['body'] as String?,
        externalUrl: json['external_url'] as String?,
        isPublished: json['is_published'] as bool,
        sortOrder: json['sort_order'] as int,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final ProfileContentKind kind;
  final String title;
  final String? description;

  /// نص المقال فقط — غير المقال يُجبر null عند الحفظ (قاعدة الويب).
  final String? body;

  /// رابط غير المقال فقط — المقال يُجبر null عند الحفظ (قاعدة الويب).
  final String? externalUrl;
  final bool isPublished;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// صف `teacher_profile_ratings` — تقييمات الملف العام (قراءة فقط
/// للمدرّس؛ الإخفاء عبر RPC فقط — لا حذف ولا تعديل نص بالتصميم).
class TeacherRating {
  const TeacherRating({
    required this.id,
    required this.teacherId,
    required this.studentId,
    required this.reviewerKind,
    this.guardianId,
    required this.stars,
    this.comment,
    required this.isHidden,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TeacherRating.fromJson(Map<String, dynamic> json) => TeacherRating(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String,
        reviewerKind:
            ProfileReviewerKind.values.byName(json['reviewer_kind'] as String),
        guardianId: json['guardian_id'] as String?,
        stars: json['stars'] as int,
        comment: json['comment'] as String?,
        isHidden: json['is_hidden'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String studentId;
  final ProfileReviewerKind reviewerKind;
  final String? guardianId;
  final int stars;
  final String? comment;
  final bool isHidden;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// إدخال upsert الملف العام — مرآة ProfileUpsertInput في الويب.
/// الفارغ بعد القصّ ⇒ null (العنوان/النبذة/الغلاف) — يطبّقه الريبو.
class ProfileUpsertInput {
  const ProfileUpsertInput({
    required this.slug,
    this.headline,
    this.bio,
    this.coverImageUrl,
    required this.isPublic,
  });

  /// الاسم النهائي (مُدّعى عبر HandleService أو سلاج 0074) — الريبو
  /// لا ينقّيه؛ التنسيق في خدمة الحفظ (ProfileSaveService).
  final String slug;
  final String? headline;
  final String? bio;
  final String? coverImageUrl;
  final bool isPublic;
}

/// إدخال منشور — مرآة PostInput في الويب (+ isPublished من v3.3).
class PostInput {
  const PostInput({
    required this.title,
    required this.body,
    required this.isPublished,
  });

  final String title;
  final String body;
  final bool isPublished;
}

/// إدخال عنصر محتوى — مرآة ContentInput في الويب (+ isPublished من v3.3).
/// المقال يحتاج نصًا، وغيره يحتاج رابطًا خارجيًا صالحًا؛ والقاعدة
/// المتبادلة (body/external_url) يفرضها الريبو عند الحفظ.
class ContentInput {
  const ContentInput({
    required this.kind,
    required this.title,
    this.description,
    this.body,
    this.externalUrl,
    required this.isPublished,
  });

  final ProfileContentKind kind;
  final String title;
  final String? description;
  final String? body;
  final String? externalUrl;
  final bool isPublished;
}

/// سبب ردّ فحص الإتاحة الخادمي (handle_availability في 0085).
enum HandleAvailabilityReason {
  ok,
  ownCurrent,
  ownReleased,
  taken,
  reserved,
  invalid;

  /// القيمة السلكية كما ترجعها الدالة.
  String get wire => switch (this) {
        HandleAvailabilityReason.ok => 'ok',
        HandleAvailabilityReason.ownCurrent => 'own_current',
        HandleAvailabilityReason.ownReleased => 'own_released',
        HandleAvailabilityReason.taken => 'taken',
        HandleAvailabilityReason.reserved => 'reserved',
        HandleAvailabilityReason.invalid => 'invalid',
      };

  static HandleAvailabilityReason? fromWire(String value) {
    for (final reason in HandleAvailabilityReason.values) {
      if (reason.wire == value) return reason;
    }
    return null;
  }
}

/// نتيجة فحص إتاحة اسم عند الخادم — مرآة HandleAvailability في الويب.
class HandleAvailability {
  const HandleAvailability({
    required this.available,
    required this.reason,
    required this.handle,
  });

  final bool available;
  final HandleAvailabilityReason reason;
  final String handle;
}

// ---------------------------------------------------------------------------
// دروس الكورسات والقوائم (0113) + الصفحة العامة + حالة الباقة (0106)
// — مزامنة فلاتر/ويب 2026-12-10، مرآة `src/features/profile/api.ts`.
// ---------------------------------------------------------------------------

/// نوع الدرس — مرآة ProfileLessonKind في الويب.
enum ProfileLessonKind { video, pdf, article }

/// نوع صورة الملف — مرآة ProfileImageKind في الويب.
enum ProfileImageKind { avatar, cover }

/// صف `teacher_profile_lessons` — درس داخل كورس/قائمة تشغيل.
class ProfileLesson {
  const ProfileLesson({
    required this.id,
    required this.teacherId,
    required this.courseId,
    required this.title,
    required this.kind,
    this.externalUrl,
    this.body,
    this.durationLabel,
    required this.isPublished,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProfileLesson.fromJson(Map<String, dynamic> json) => ProfileLesson(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        courseId: json['course_id'] as String,
        title: json['title'] as String,
        kind: ProfileLessonKind.values.byName(json['lesson_kind'] as String),
        externalUrl: json['external_url'] as String?,
        body: json['body'] as String?,
        durationLabel: json['duration_label'] as String?,
        isPublished: json['is_published'] as bool,
        sortOrder: json['sort_order'] as int,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String courseId;
  final String title;
  final ProfileLessonKind kind;
  final String? externalUrl;
  final String? body;
  final String? durationLabel;
  final bool isPublished;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// إدخال من الصف مع تعديل جزئي — مرآة `inputFromRow` في الويب
  /// (تبديل النشر/الترتيب بلا فقد أي حقل).
  LessonInput toInput({
    bool? isPublished,
    int? sortOrder,
  }) =>
      LessonInput(
        courseId: courseId,
        title: title,
        kind: kind,
        externalUrl: externalUrl,
        body: body,
        durationLabel: durationLabel,
        isPublished: isPublished ?? this.isPublished,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}

/// إدخال درس — مرآة LessonInput في الويب.
class LessonInput {
  const LessonInput({
    required this.courseId,
    required this.title,
    required this.kind,
    this.externalUrl,
    this.body,
    this.durationLabel,
    required this.isPublished,
    required this.sortOrder,
  });

  final String courseId;
  final String title;
  final ProfileLessonKind kind;
  final String? externalUrl;
  final String? body;
  final String? durationLabel;
  final bool isPublished;
  final int sortOrder;
}

/// حالة الصفحة الشخصية لصاحبها (0106) — مرآة PersonalPageStatus.
/// `null` من الريبو = «غير معروفة» فالمحرّر معروض؛ القفل لا يظهر
/// إلا بإجابة خادمية صريحة `entitled == false`.
class PersonalPageStatus {
  const PersonalPageStatus({
    required this.entitled,
    required this.hasProfile,
    required this.isPublic,
    this.slug,
  });

  /// محلّل صارم — أي شكل ناقص/فاسد يرجع null (مرآة الويب).
  static PersonalPageStatus? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final entitled = raw['entitled'];
    final hasProfile = raw['has_profile'];
    final isPublic = raw['is_public'];
    final slug = raw['slug'];
    if (entitled is! bool || hasProfile is! bool || isPublic is! bool) {
      return null;
    }
    if (slug != null && slug is! String) return null;
    return PersonalPageStatus(
      entitled: entitled,
      hasProfile: hasProfile,
      isPublic: isPublic,
      slug: slug as String?,
    );
  }

  final bool entitled;
  final bool hasProfile;
  final bool isPublic;
  final String? slug;
}

/// منشور منشور في الحمولة العامة.
class PublicProfilePost {
  const PublicProfilePost({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String createdAt;
}

/// مقال منشور في الحمولة العامة.
class PublicProfileArticle {
  const PublicProfileArticle({
    required this.id,
    required this.title,
    this.description,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String? description;
  final String body;
  final String createdAt;
}

/// درس منشور داخل كورس/قائمة في الحمولة العامة (0113).
class PublicProfileLesson {
  const PublicProfileLesson({
    required this.id,
    required this.title,
    required this.kind,
    this.externalUrl,
    this.body,
    this.durationLabel,
  });

  final String id;
  final String title;
  final ProfileLessonKind kind;
  final String? externalUrl;
  final String? body;
  final String? durationLabel;
}

/// عنصر رابط عام (كتاب/كورس/قائمة) — الكتب دائمًا بلا دروس.
class PublicProfileLinkItem {
  const PublicProfileLinkItem({
    required this.id,
    required this.title,
    this.description,
    required this.externalUrl,
    this.lessons = const [],
  });

  final String id;
  final String title;
  final String? description;
  final String externalUrl;
  final List<PublicProfileLesson> lessons;
}

/// تقييم ظاهر في الحمولة العامة.
class PublicProfileRatingItem {
  const PublicProfileRatingItem({
    required this.id,
    required this.stars,
    this.comment,
    required this.reviewerKind,
    required this.studentName,
    required this.createdAt,
  });

  final String id;
  final int stars;
  final String? comment;
  final ProfileReviewerKind reviewerKind;
  final String studentName;
  final String createdAt;
}

/// الحمولة العامة المصفّاة — مرآة PublicProfile في الويب.
/// `null` من الريبو = غير موجودة/مخفية/غير مستحقة (حالة واحدة).
class PublicProfile {
  const PublicProfile({
    required this.displayName,
    this.avatarUrl,
    this.planSlug,
    this.headline,
    this.bio,
    this.coverImageUrl,
    required this.slug,
    this.brandName,
    this.brandLogoUrl,
    this.brandAccent,
    this.posts = const [],
    this.articles = const [],
    this.books = const [],
    this.courses = const [],
    this.playlists = const [],
    this.ratingsCount = 0,
    this.ratingsAverage,
    this.ratings = const [],
    this.bookingAvailable = false,
  });

  final String displayName;
  final String? avatarUrl;
  final String? planSlug;
  final String? headline;
  final String? bio;
  final String? coverImageUrl;
  final String slug;
  final String? brandName;
  final String? brandLogoUrl;
  final String? brandAccent;
  final List<PublicProfilePost> posts;
  final List<PublicProfileArticle> articles;
  final List<PublicProfileLinkItem> books;
  final List<PublicProfileLinkItem> courses;
  final List<PublicProfileLinkItem> playlists;
  final int ratingsCount;
  final double? ratingsAverage;
  final List<PublicProfileRatingItem> ratings;
  final bool bookingAvailable;
}
