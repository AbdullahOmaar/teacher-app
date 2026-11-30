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
}
