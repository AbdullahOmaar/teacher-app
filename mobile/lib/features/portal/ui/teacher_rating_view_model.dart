// فيوموديل بطاقة تقييم المدرس — مرآة TeacherRatingCard.tsx:
// جلب التقييم الحالي (خطؤه يخفي البطاقة بصمت)، تهيئة النجوم منه
// مرة واحدة، وإرسال upsert خادمي؛ غياب المخطط عند الإرسال يخفي
// البطاقة بدل أي خطأ خام (isProfileSchemaMissing في الويب).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

/// مدخلات بطاقة التقييم — الدور + توكن الرابط + الطالب (ولي أمر).
typedef TeacherRatingArgs = ({
  PortalAccountRole mode,
  String rawToken,
  String? studentId,
});

/// بيانات بطاقة التقييم.
class TeacherRatingData {
  const TeacherRatingData({
    this.loaded = false,
    this.hidden = false,
    this.mine,
    this.stars = 0,
    this.submitting = false,
    this.thanks = false,
    this.error = false,
  });

  /// اكتمل جلب التقييم الحالي (قبله لا تُرسم البطاقة كما الويب).
  final bool loaded;

  /// مخفية بصمت: خطأ جلب أو غياب مخطط عند الإرسال.
  final bool hidden;
  final MyTeacherRating? mine;
  final int stars;
  final bool submitting;
  final bool thanks;
  final bool error;

  TeacherRatingData copyWith({
    bool? loaded,
    bool? hidden,
    MyTeacherRating? mine,
    int? stars,
    bool? submitting,
    bool? thanks,
    bool? error,
  }) =>
      TeacherRatingData(
        loaded: loaded ?? this.loaded,
        hidden: hidden ?? this.hidden,
        mine: mine ?? this.mine,
        stars: stars ?? this.stars,
        submitting: submitting ?? this.submitting,
        thanks: thanks ?? this.thanks,
        error: error ?? this.error,
      );
}

/// فيوموديل بطاقة التقييم (family بمدخلات البطاقة).
class TeacherRatingViewModel
    extends FamilyNotifier<TeacherRatingData, TeacherRatingArgs> {
  @override
  TeacherRatingData build(TeacherRatingArgs arg) {
    Future.microtask(load);
    return const TeacherRatingData();
  }

  Future<void> load() async {
    // بلا توكن (أو بلا طالب لولي الأمر) لا سطح أصلًا — enabled ويب.
    if (arg.rawToken.isEmpty ||
        (arg.mode == PortalAccountRole.guardian && arg.studentId == null)) {
      state = const TeacherRatingData(loaded: true, hidden: true);
      return;
    }
    try {
      final repo = ref.read(portalRepositoryProvider);
      final mine = arg.mode == PortalAccountRole.guardian
          ? await repo.myGuardianRating(arg.rawToken, arg.studentId!)
          : await repo.myStudentRating(arg.rawToken);
      state = TeacherRatingData(
        loaded: true,
        mine: mine,
        stars: mine?.stars ?? 0,
      );
    } on AppError {
      // تدهور صامت: غير مسجّل/رمز منتهٍ/غياب مخطط — البطاقة تختفي.
      state = const TeacherRatingData(loaded: true, hidden: true);
    }
  }

  void setStars(int stars) {
    state = state.copyWith(stars: stars);
  }

  /// إرسال التقييم — تعليق فارغ بعد القص = null كما الويب.
  Future<void> submit(String comment) async {
    if (state.stars == 0 || state.submitting) return;
    state = state.copyWith(submitting: true, error: false);
    final trimmed = comment.trim();
    try {
      final repo = ref.read(portalRepositoryProvider);
      if (arg.mode == PortalAccountRole.guardian) {
        await repo.submitGuardianRating(
          arg.rawToken,
          arg.studentId!,
          stars: state.stars,
          comment: trimmed.isEmpty ? null : trimmed,
        );
      } else {
        await repo.submitStudentRating(
          arg.rawToken,
          stars: state.stars,
          comment: trimmed.isEmpty ? null : trimmed,
        );
      }
      state = state.copyWith(
        submitting: false,
        thanks: true,
        mine: MyTeacherRating(
          stars: state.stars,
          comment: trimmed.isEmpty ? null : trimmed,
        ),
      );
    } on AppError catch (e) {
      // غياب المخطط (0074 غير مطبّقة) يخفي البطاقة بدل خطأ خام.
      if (e.arbKey == 'common_schema_missing') {
        state = state.copyWith(submitting: false, hidden: true);
      } else {
        state = state.copyWith(submitting: false, error: true);
      }
    }
  }
}

final teacherRatingViewModelProvider = NotifierProvider.family<
    TeacherRatingViewModel, TeacherRatingData, TeacherRatingArgs>(
  TeacherRatingViewModel.new,
);
