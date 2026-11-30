import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// التنفيذ الوهمي (وضع USE_FAKE_DATA) — نفس واجهة عقد v3.3 §9-3.
/// بيانات حتمية في الذاكرة: ملف واحد + قوائم؛ بلا بيانات مخترعة
/// خارج ما يزرعه الاختبار/الواجهة. يحاكي قواعد الريبو الحقيقي:
/// حارس الغلاف، تحقق الإدخال، قاعدة body/external_url، وتفرد
/// السلاج عبر سجل المالكين (القيد هو الحاكم في الحقيقي).
class FakeProfileRepository implements ProfileRepository {
  TeacherProfile? profile;

  /// السلاج ⇒ معرّف مالكه (لتفرد السلاج بين المدرّسين).
  final Map<String, String> slugOwners = {};

  final List<ProfilePost> posts = [];
  final List<ProfileContent> contents = [];
  final List<TeacherRating> ratings = [];

  /// خطأ يُرمى بدل التنفيذ — لفحص مسارات الخطأ في F3-T5.
  Object? errorToThrow;

  int _nextPost = 1;
  int _nextContent = 1;

  void _maybeThrow() {
    final e = errorToThrow;
    if (e != null) throw e;
  }

  String _nowIso() => DateTime.now().toUtc().toIso8601String();

  String? _nullIfBlank(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<TeacherProfile?> myProfile(String teacherId) async {
    _maybeThrow();
    final p = profile;
    if (p == null || p.teacherId != teacherId) return null;
    return p;
  }

  @override
  Future<void> upsertProfile(
    String teacherId,
    ProfileUpsertInput input,
  ) async {
    _maybeThrow();
    final headline = _nullIfBlank(input.headline);
    final bio = _nullIfBlank(input.bio);
    final cover = _nullIfBlank(input.coverImageUrl);
    if (cover != null && !isValidCoverUrl(cover)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'profile_err_url_invalid',
      );
    }
    final owner = slugOwners[input.slug];
    if (owner != null && owner != teacherId) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'profile_err_slug_taken',
      );
    }
    final now = DateTime.parse(_nowIso());
    final previous = profile;
    profile = TeacherProfile(
      teacherId: teacherId,
      slug: input.slug,
      headline: headline,
      bio: bio,
      coverImageUrl: cover,
      isPublic: input.isPublic,
      createdAt: previous?.createdAt ?? now,
      updatedAt: now,
    );
    slugOwners[input.slug] = teacherId;
  }

  @override
  Future<bool> isSlugTakenByOther(String teacherId, String slug) async {
    _maybeThrow();
    final owner = slugOwners[slug];
    return owner != null && owner != teacherId;
  }

  @override
  Future<List<ProfilePost>> myPosts(String teacherId) async {
    _maybeThrow();
    final items = posts.where((p) => p.teacherId == teacherId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<void> createPost(String teacherId, PostInput input) async {
    _maybeThrow();
    final problem = validatePostInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    final now = DateTime.parse(_nowIso());
    posts.add(
      ProfilePost(
        id: 'fake-post-${_nextPost++}',
        teacherId: teacherId,
        title: input.title,
        body: input.body,
        isPublished: input.isPublished,
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<void> updatePost(String id, PostInput input) async {
    _maybeThrow();
    final problem = validatePostInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    final index = posts.indexWhere((p) => p.id == id);
    if (index == -1) return;
    final old = posts[index];
    posts[index] = ProfilePost(
      id: old.id,
      teacherId: old.teacherId,
      title: input.title,
      body: input.body,
      isPublished: input.isPublished,
      sortOrder: old.sortOrder,
      createdAt: old.createdAt,
      updatedAt: DateTime.parse(_nowIso()),
    );
  }

  @override
  Future<void> deletePost(String id) async {
    _maybeThrow();
    posts.removeWhere((p) => p.id == id);
  }

  @override
  Future<List<ProfileContent>> myContent(String teacherId) async {
    _maybeThrow();
    final items = contents.where((c) => c.teacherId == teacherId).toList()
      ..sort((a, b) {
        final byKind = a.kind.name.compareTo(b.kind.name);
        if (byKind != 0) return byKind;
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        return b.createdAt.compareTo(a.createdAt);
      });
    return items;
  }

  @override
  Future<void> createContent(String teacherId, ContentInput input) async {
    _maybeThrow();
    final problem = validateContentInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    final now = DateTime.parse(_nowIso());
    contents.add(
      ProfileContent(
        id: 'fake-content-${_nextContent++}',
        teacherId: teacherId,
        kind: input.kind,
        title: input.title,
        description: input.description,
        body: input.kind == ProfileContentKind.article ? input.body : null,
        externalUrl:
            input.kind == ProfileContentKind.article ? null : input.externalUrl,
        isPublished: input.isPublished,
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<void> updateContent(String id, ContentInput input) async {
    _maybeThrow();
    final problem = validateContentInput(input);
    if (problem != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: problem);
    }
    final index = contents.indexWhere((c) => c.id == id);
    if (index == -1) return;
    final old = contents[index];
    contents[index] = ProfileContent(
      id: old.id,
      teacherId: old.teacherId,
      kind: input.kind,
      title: input.title,
      description: input.description,
      body: input.kind == ProfileContentKind.article ? input.body : null,
      externalUrl:
          input.kind == ProfileContentKind.article ? null : input.externalUrl,
      isPublished: input.isPublished,
      sortOrder: old.sortOrder,
      createdAt: old.createdAt,
      updatedAt: DateTime.parse(_nowIso()),
    );
  }

  @override
  Future<void> deleteContent(String id) async {
    _maybeThrow();
    contents.removeWhere((c) => c.id == id);
  }

  @override
  Future<List<TeacherRating>> myRatings(String teacherId) async {
    _maybeThrow();
    final items = ratings.where((r) => r.teacherId == teacherId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<void> setRatingHidden(String ratingId, bool hidden) async {
    _maybeThrow();
    final index = ratings.indexWhere((r) => r.id == ratingId);
    if (index == -1) return;
    final old = ratings[index];
    ratings[index] = TeacherRating(
      id: old.id,
      teacherId: old.teacherId,
      studentId: old.studentId,
      reviewerKind: old.reviewerKind,
      guardianId: old.guardianId,
      stars: old.stars,
      comment: old.comment,
      isHidden: hidden,
      createdAt: old.createdAt,
      updatedAt: old.updatedAt,
    );
  }
}
