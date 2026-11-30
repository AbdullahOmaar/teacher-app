import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// تنفيذ ProfileRepository — مرآة `src/features/profile/api.ts` حرفيًا
/// (أعمدة الاستعلامات + الترتيب + onConflict + updated_at من العميل).
/// الأخطاء: ترجمة على نمط onError في صفحات الويب — الشبكة/المهلة
/// وغياب المخطط يُعادان كما هما، والباقي خطأ حفظ عام؛ والـupsert
/// يميّز تعارض التفرد (23505) برسالة «الاسم مستخدم» المحددة.
class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(this._service);

  final SupabaseService _service;

  static const String profileCols =
      'teacher_id, slug, headline, bio, cover_image_url, is_public, created_at, updated_at';
  static const String postCols =
      'id, teacher_id, title, body, is_published, sort_order, created_at, updated_at';
  static const String contentCols =
      'id, teacher_id, kind, title, description, body, external_url, is_published, sort_order, created_at, updated_at';
  static const String ratingCols =
      'id, teacher_id, student_id, reviewer_kind, guardian_id, stars, comment, is_hidden, created_at, updated_at';

  String _nowIso() => DateTime.now().toUtc().toIso8601String();

  /// الفارغ بعد القصّ ⇒ null (العنوان/النبذة/الغلاف — عقد الإدخال §4).
  String? _nullIfBlank(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// ترجمة خطأ حفظ عام: الشبكة/المهلة وغياب المخطط يُعادان كما هما
  /// (المتصل يميّزهما)؛ أي خطأ آخر ⇒ `profile_err_save_generic`.
  AppError _saveError(AppError e) {
    if (e.arbKey == 'common_network_error' ||
        e.arbKey == 'common_timeout' ||
        e.arbKey == 'common_schema_missing') {
      return e;
    }
    return const AppError(
      kind: AppErrorKind.unknown,
      arbKey: 'profile_err_save_generic',
    );
  }

  /// ترجمة خطأ الـupsert: تعارض التفرد (23505) ⇒ الاسم مستخدم
  /// (القيد هو الحاكم عند سباق الفحص الودود)؛ والباقي كالحفظ العام.
  AppError _upsertError(AppError e) {
    if (e.arbKey == 'common_duplicate_entry') {
      return const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'profile_err_slug_taken',
      );
    }
    return _saveError(e);
  }

  @override
  Future<TeacherProfile?> myProfile(String teacherId) async {
    final rows = await _service.select(
      'teacher_profiles',
      columns: profileCols,
      filters: {'teacher_id': teacherId},
    );
    if (rows.isEmpty) return null;
    return TeacherProfile.fromJson(rows.first);
  }

  @override
  Future<void> upsertProfile(
    String teacherId,
    ProfileUpsertInput input,
  ) async {
    final headline = _nullIfBlank(input.headline);
    final bio = _nullIfBlank(input.bio);
    final cover = _nullIfBlank(input.coverImageUrl);
    // MR-D52: رابط غلاف غير آمن لا يُحفظ أبداً — الحارس هنا في طبقة
    // الحفظ المشتركة فيغطّي كل مسارات التعديل. القيمة الفارغة مسموحة
    // (مسح الغلاف)؛ والسقف 500 من isValidCoverUrl (قيد المخطط).
    if (cover != null && !isValidCoverUrl(cover)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'profile_err_url_invalid',
      );
    }
    try {
      await _service.upsertRow(
        'teacher_profiles',
        {
          'teacher_id': teacherId,
          'slug': input.slug,
          'headline': headline,
          'bio': bio,
          'cover_image_url': cover,
          'is_public': input.isPublic,
          'updated_at': _nowIso(),
        },
        onConflict: 'teacher_id',
      );
    } on AppError catch (e) {
      throw _upsertError(e);
    }
  }

  @override
  Future<bool> isSlugTakenByOther(String teacherId, String slug) async {
    // بلا neq في واجهة الخدمة — يُجلب صف السلاج ويُستبعد صاحب
    // المعرّف في العميل (نفس نمط جلب العمود الإضافي والترشيح في
    // خدمة المساعد)؛ والسلاج فريد فالصف واحد على الأكثر.
    final rows = await _service.select(
      'teacher_profiles',
      columns: 'teacher_id',
      filters: {'slug': slug},
    );
    return rows.any((row) => row['teacher_id'] != teacherId);
  }

  @override
  Future<List<ProfilePost>> myPosts(String teacherId) async {
    final rows = await _service.select(
      'teacher_profile_posts',
      columns: postCols,
      filters: {'teacher_id': teacherId},
    );
    final posts = rows.map(ProfilePost.fromJson).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return posts;
  }

  @override
  Future<void> createPost(String teacherId, PostInput input) async {
    final problem = validatePostInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    try {
      await _service.insertRow('teacher_profile_posts', {
        'teacher_id': teacherId,
        'title': input.title,
        'body': input.body,
        'is_published': input.isPublished,
      });
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }

  @override
  Future<void> updatePost(String id, PostInput input) async {
    final problem = validatePostInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    try {
      await _service.updateRow(
        'teacher_profile_posts',
        {
          'title': input.title,
          'body': input.body,
          'is_published': input.isPublished,
          'updated_at': _nowIso(),
        },
        filters: {'id': id},
      );
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }

  @override
  Future<void> deletePost(String id) async {
    try {
      await _service.deleteRow(
        'teacher_profile_posts',
        filters: {'id': id},
      );
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }

  @override
  Future<List<ProfileContent>> myContent(String teacherId) async {
    final rows = await _service.select(
      'teacher_profile_content',
      columns: contentCols,
      filters: {'teacher_id': teacherId},
    );
    final items = rows.map(ProfileContent.fromJson).toList()
      ..sort((a, b) {
        final byKind = a.kind.name.compareTo(b.kind.name);
        if (byKind != 0) return byKind;
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        return b.createdAt.compareTo(a.createdAt);
      });
    return items;
  }

  /// قاعدة body/external_url حسب النوع — مرآة createContent في الويب:
  /// المقال نص فقط، وغيره رابط فقط، والآخر يُجبر null دائمًا.
  Map<String, dynamic> _contentValues(ContentInput input) => {
        'kind': input.kind.name,
        'title': input.title,
        'description': input.description,
        'body': input.kind == ProfileContentKind.article ? input.body : null,
        'external_url':
            input.kind == ProfileContentKind.article ? null : input.externalUrl,
        'is_published': input.isPublished,
      };

  @override
  Future<void> createContent(String teacherId, ContentInput input) async {
    final problem = validateContentInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    try {
      await _service.insertRow('teacher_profile_content', {
        'teacher_id': teacherId,
        ..._contentValues(input),
      });
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }

  @override
  Future<void> updateContent(String id, ContentInput input) async {
    final problem = validateContentInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    try {
      await _service.updateRow(
        'teacher_profile_content',
        {
          ..._contentValues(input),
          'updated_at': _nowIso(),
        },
        filters: {'id': id},
      );
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }

  @override
  Future<void> deleteContent(String id) async {
    try {
      await _service.deleteRow(
        'teacher_profile_content',
        filters: {'id': id},
      );
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }

  @override
  Future<List<TeacherRating>> myRatings(String teacherId) async {
    final rows = await _service.select(
      'teacher_profile_ratings',
      columns: ratingCols,
      filters: {'teacher_id': teacherId},
    );
    final ratings = rows.map(TeacherRating.fromJson).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return ratings;
  }

  @override
  Future<void> setRatingHidden(String ratingId, bool hidden) async {
    try {
      await _service.rpc('set_teacher_rating_hidden', {
        'p_rating_id': ratingId,
        'p_hidden': hidden,
      });
    } on AppError catch (e) {
      throw _saveError(e);
    }
  }
}
