import 'package:mister/features/profile/data/profile_models.dart';

/// واجهة ريبو الملف العام — عقود v3.3 §9-3 (F3-T4 — خط أ).
/// الريبو هو الـSSOT: لا نداء Supabase من View/ViewModel.
/// كل خطأ يخرج AppError بمفتاح ARB — لا نص خام أبداً.
abstract class ProfileRepository {
  /// ملف المدرّس الحالي (null = بلا ملف بعد).
  Future<TeacherProfile?> myProfile(String teacherId);

  /// إنشاء/تحديث الملف — onConflict teacher_id، وupdated_at من العميل.
  /// حارس الغلاف: رابط غير آمن ⇒ AppError تحقق `profile_err_url_invalid`.
  /// تعارض تفرد السلاج (23505) ⇒ AppError تعارض `profile_err_slug_taken`.
  /// غياب المخطط (0074) ⇒ AppError ‏`common_schema_missing` (يعاد كما هو).
  Future<void> upsertProfile(String teacherId, ProfileUpsertInput input);

  /// هل السلاج محجوز لمدرّس آخر؟ (فحص ودود قبل الحفظ — القيد هو الحاكم)
  Future<bool> isSlugTakenByOther(String teacherId, String slug);

  /// منشورات المدرّس — الأحدث أولاً.
  Future<List<ProfilePost>> myPosts(String teacherId);
  Future<void> createPost(String teacherId, PostInput input);
  Future<void> updatePost(String id, PostInput input);
  Future<void> deletePost(String id);

  /// عناصر محتوى المدرّس — نوع ثم ترتيب ثم الأحدث.
  Future<List<ProfileContent>> myContent(String teacherId);
  Future<void> createContent(String teacherId, ContentInput input);
  Future<void> updateContent(String id, ContentInput input);
  Future<void> deleteContent(String id);

  /// تقييمات المدرّس — كلها بما فيها المخفية (is_hidden) — الأحدث أولاً.
  Future<List<TeacherRating>> myRatings(String teacherId);

  /// إخفاء/إظهار تقييم عبر RPC — لا حذف ولا تعديل نص بالتصميم.
  Future<void> setRatingHidden(String ratingId, bool hidden);

  // ---------------------------------------------------------------------
  // مزامنة 2026-12-10 — دروس/صفحة عامة/صور/حالة باقة (مرآة api.ts)
  // ---------------------------------------------------------------------

  /// كل دروس المدرّس — course_id ثم sort_order ثم الأقدم (0113).
  /// غياب المخطط ⇒ AppError ‏`common_schema_missing` («قريبًا»).
  Future<List<ProfileLesson>> myLessons(String teacherId);
  Future<void> createLesson(String teacherId, LessonInput input);
  Future<void> updateLesson(String id, LessonInput input);
  Future<void> deleteLesson(String id);

  /// رفع PDF كتاب/درس إلى bucket ‏teacher-content — يعيد الرابط
  /// العام الجاهز للحفظ في external_url (0105/0113).
  Future<String> uploadBookPdf(
    String teacherId, {
    required List<int> bytes,
    required String? contentType,
    required String name,
  });
  Future<String> uploadLessonPdf(
    String teacherId, {
    required List<int> bytes,
    required String? contentType,
    required String name,
  });

  /// الصفحة العامة بالسلاج عبر RPC ‏public_teacher_profile —
  /// null = غير موجودة/مخفية/غير مستحقة (حالة واحدة كما الويب).
  Future<PublicProfile?> publicProfile(String slug);

  /// حالة الصفحة لصاحبها (0106) — null = غير معروفة (المحرّر
  /// معروض)؛ القفل فقط عند entitled=false صريحًا.
  Future<PersonalPageStatus?> personalPageStatus(String teacherId);

  /// رفع صورة ملف (شخصية/غلاف) إلى brand-logos بمسار
  /// `<teacherId>/<kind>.<ext>` وupsert — يعيد الرابط العام، وينظّف
  /// الملف القديم مختلف الامتداد أفضل-جهد (مرآة uploadProfileImage).
  Future<String> uploadProfileImage(
    String teacherId,
    ProfileImageKind kind, {
    required List<int> bytes,
    required String? contentType,
    required String? currentUrl,
  });

  /// حذف ملف صورة مرفوع عندنا من التخزين (أفضل جهد — الروابط
  /// الخارجية لا تُمس أبدًا).
  Future<void> removeUploadedProfileImage(String? currentUrl);

  /// حفظ رابط الأفاتار في teachers.avatar_url (حفظ تلقائي — مرآة
  /// updateOwnAvatarUrl)؛ null = إزالة.
  Future<void> updateOwnAvatarUrl(String teacherId, String? url);
}
