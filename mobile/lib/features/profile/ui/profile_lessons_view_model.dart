import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// حالة مدير دروس عنصر محتوى واحد (كورس/قائمة) — مزامنة 2026-12-10.
class ProfileLessonsState {
  const ProfileLessonsState({
    this.status = const UiState.loading(),
    this.saving = false,
    this.uploading = false,
    this.uploadedName,
    this.messageKey,
    this.errorKey,
  });

  final UiState<List<ProfileLesson>> status;
  final bool saving;
  final bool uploading;

  /// اسم ملف PDF رُفع وملأ الرابط (رسالة الويب الحرفية في الـView).
  final String? uploadedName;
  final String? messageKey;
  final String? errorKey;

  List<ProfileLesson> get items => switch (status) {
        UiData(value: final c) => c,
        _ => const [],
      };

  ProfileLessonsState copyWith({
    UiState<List<ProfileLesson>>? status,
    bool? saving,
    bool? uploading,
    String? uploadedName,
    bool clearUploadedName = false,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      ProfileLessonsState(
        status: status ?? this.status,
        saving: saving ?? this.saving,
        uploading: uploading ?? this.uploading,
        uploadedName:
            clearUploadedName ? null : (uploadedName ?? this.uploadedName),
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل إدارة دروس عنصر — مرآة `LessonsManager.tsx` (0113):
/// CRUD + نشر/مسودة + نقل لأعلى/لأسفل (تبديل ثم تطبيع sort_order
/// إلى الفهارس وتحديث الصفوف المتغيرة فقط) + رفع PDF درس.
/// دروس قائمة التشغيل فيديوهات فقط (validateLessonInput).
class ProfileLessonsViewModel
    extends FamilyNotifier<ProfileLessonsState, ProfileContent> {
  /// العنصر الأب (كورس أو قائمة تشغيل).
  late ProfileContent parent;

  @override
  ProfileLessonsState build(ProfileContent arg) {
    parent = arg;
    Future.microtask(load);
    return const ProfileLessonsState();
  }

  ProfileRepository get _repo => ref.read(profileRepositoryProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load() async {
    state = state.copyWith(
      status: const UiState.loading(),
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final all = await _repo.myLessons(await _teacherId());
      state = state.copyWith(
        status: UiState.data(
          all.where((l) => l.courseId == parent.id).toList(),
        ),
      );
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e));
    }
  }

  Future<void> _reloadWithToast() async {
    await load();
    state = state.copyWith(messageKey: 'profile_saved_toast');
  }

  /// حفظ درس (إنشاء أو تعديل) — التحقق أولًا كما في الويب.
  Future<bool> save({
    ProfileLesson? existing,
    required LessonInput input,
  }) async {
    if (state.saving) return false;
    final errorKey = validateLessonInput(input, parent.kind);
    if (errorKey != null) {
      state = state.copyWith(errorKey: errorKey);
      return false;
    }
    state = state.copyWith(
      saving: true,
      clearMessageKey: true,
      clearErrorKey: true,
      clearUploadedName: true,
    );
    try {
      if (existing == null) {
        await _repo.createLesson(await _teacherId(), input);
      } else {
        await _repo.updateLesson(existing.id, input);
      }
      state = state.copyWith(saving: false);
      await _reloadWithToast();
      return true;
    } on AppError catch (e) {
      state = state.copyWith(saving: false, errorKey: e.arbKey);
      return false;
    }
  }

  Future<void> togglePublished(ProfileLesson lesson) async {
    try {
      await _repo.updateLesson(
        lesson.id,
        lesson.toInput(isPublished: !lesson.isPublished),
      );
      await _reloadWithToast();
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }

  /// نقل لأعلى/لأسفل: تبديل مع الجار ثم تطبيع الترتيب إلى
  /// الفهارس، وتحديث الصفوف التي تغيّر ترتيبها فقط (مرآة الويب).
  Future<void> move(ProfileLesson lesson, int delta) async {
    final items = [...state.items];
    final index = items.indexWhere((l) => l.id == lesson.id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= items.length) return;
    final moved = items.removeAt(index);
    items.insert(target, moved);
    try {
      for (var i = 0; i < items.length; i++) {
        if (items[i].sortOrder != i) {
          await _repo.updateLesson(items[i].id, items[i].toInput(sortOrder: i));
        }
      }
      await _reloadWithToast();
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
      await load();
    }
  }

  Future<void> delete(ProfileLesson lesson) async {
    try {
      await _repo.deleteLesson(lesson.id);
      await _reloadWithToast();
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }

  /// اختيار PDF من الجهاز ورفعه — يعيد الرابط العام ليملأ حقل
  /// الرابط في المحرّر (الحفظ خطوة منفصلة كما في الويب).
  Future<String?> pickAndUploadPdf() async {
    if (state.uploading) return null;
    final picked = await ref.read(profilePdfPickerProvider).pick();
    if (picked == null) return null;
    state = state.copyWith(
      uploading: true,
      clearErrorKey: true,
      clearUploadedName: true,
    );
    try {
      final url = await _repo.uploadLessonPdf(
        await _teacherId(),
        bytes: picked.bytes,
        contentType: picked.contentType,
        name: picked.name,
      );
      state = state.copyWith(uploading: false, uploadedName: picked.name);
      return url;
    } on AppError catch (e) {
      state = state.copyWith(uploading: false, errorKey: e.arbKey);
      return null;
    }
  }
}

final profileLessonsViewModelProvider = NotifierProvider.family<
    ProfileLessonsViewModel, ProfileLessonsState, ProfileContent>(
  ProfileLessonsViewModel.new,
);
