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
