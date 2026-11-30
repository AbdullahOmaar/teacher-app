import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';

class ProfileRatingsState {
  const ProfileRatingsState({
    this.status = const UiState.loading(),
    this.studentNames = const {},
    this.messageKey,
    this.errorKey,
  });

  final UiState<List<TeacherRating>> status;

  /// أسماء الطلاب بالمعرّف — لحلّ اسم المقيّم (الغائب ⇒ '—').
  final Map<String, String> studentNames;

  /// مفتاح ARB لرسالة نجاح آخر أمر (الـView تترجمه).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  List<TeacherRating> get ratings => switch (status) {
        UiData(value: final r) => r,
        _ => const [],
      };

  /// اسم المقيّم المعروض: من قائمة الطلاب بالـ`student_id`؛
  /// الغائب ⇒ '—' (مرآة `ProfileRatingsPage.tsx`).
  String reviewerName(TeacherRating rating) =>
      studentNames[rating.studentId] ?? '—';

  ProfileRatingsState copyWith({
    UiState<List<TeacherRating>>? status,
    Map<String, String>? studentNames,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      ProfileRatingsState(
        status: status ?? this.status,
        studentNames: studentNames ?? this.studentNames,
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل شاشة إدارة التقييمات الواردة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfileRatingsPage.tsx`: قائمة كل التقييمات بما فيها
/// المخفي (شارة `profile_hidden_chip`) + زر واحد لكل تقييم:
/// إخفاء/إظهار عبر `setRatingHidden`؛ نجاح ⇒ توست
/// `profile_saved_toast`؛ فشل ⇒ توست `profile_err_save_generic`.
/// **لا تعديل نص ولا حذف أبدًا** — سلامة إشراف بالتصميم.
class ProfileRatingsViewModel extends Notifier<ProfileRatingsState> {
  @override
  ProfileRatingsState build() {
    Future.microtask(load);
    return const ProfileRatingsState();
  }

  ProfileRepository get _repo => ref.read(profileRepositoryProvider);
  StudentsRepository get _students => ref.read(studentsRepositoryProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load() async {
    state = state.copyWith(
      status: const UiState.loading(),
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final results = await Future.wait([
        _repo.myRatings(teacherId),
        _students.list(teacherId),
      ]);
      final ratings = results[0] as List<TeacherRating>;
      final students = results[1] as List<Student>;
      state = state.copyWith(
        status: UiState.data(ratings),
        studentNames: {
          for (final s in students) s.id: s.name,
        },
      );
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e));
    }
  }

  /// إخفاء/إظهار تقييم — ثم إعادة التحميل + توست `savedToast`.
  Future<void> toggleHidden(TeacherRating rating) async {
    try {
      await _repo.setRatingHidden(rating.id, !rating.isHidden);
      await load();
      state = state.copyWith(messageKey: 'profile_saved_toast');
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }
}

final profileRatingsViewModelProvider =
    NotifierProvider<ProfileRatingsViewModel, ProfileRatingsState>(
  ProfileRatingsViewModel.new,
);
