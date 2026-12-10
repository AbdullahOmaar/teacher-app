import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

class ProfileContentState {
  const ProfileContentState({
    this.status = const UiState.loading(),
    this.saving = false,
    this.uploading = false,
    this.uploadedName,
    this.deletingId,
    this.messageKey,
    this.errorKey,
  });

  final UiState<List<ProfileContent>> status;
  final bool saving;
  final bool uploading;

  /// اسم ملف PDF رُفع وملأ الرابط (رسالة الويب الحرفية).
  final String? uploadedName;

  /// معرّف العنصر الجاري حذفه (تأكيد خطوتين في الـView).
  final String? deletingId;

  /// مفتاح ARB لرسالة نجاح آخر أمر (الـView تترجمه).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  List<ProfileContent> get items => switch (status) {
        UiData(value: final c) => c,
        _ => const [],
      };

  ProfileContentState copyWith({
    UiState<List<ProfileContent>>? status,
    bool? saving,
    bool? uploading,
    String? uploadedName,
    bool clearUploadedName = false,
    String? deletingId,
    bool clearDeletingId = false,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      ProfileContentState(
        status: status ?? this.status,
        saving: saving ?? this.saving,
        uploading: uploading ?? this.uploading,
        uploadedName:
            clearUploadedName ? null : (uploadedName ?? this.uploadedName),
        deletingId: clearDeletingId ? null : (deletingId ?? this.deletingId),
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل شاشة إدارة محتوى الصفحة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfileContentPage.tsx`: نوع (مقال/كتاب/كورس/قائمة
/// تشغيل) + عنوان ≤160 + وصف ≤1000 + نص مقال ≤40000 / رابط خارجي
/// لغير المقال + نشر/مسودة؛ والتحقق عبر `validateContentInput`
/// (يرجع مفتاح ARB)؛ و`kind` قابل للتعديل؛ وقاعدة الإجبار:
/// المقال `body` فقط، والباقي `external_url` فقط.
class ProfileContentViewModel extends Notifier<ProfileContentState> {
  @override
  ProfileContentState build() {
    Future.microtask(load);
    return const ProfileContentState();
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
      final items = await _repo.myContent(await _teacherId());
      state = state.copyWith(status: UiState.data(items));
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e));
    }
  }

  /// حفظ عنصر (إنشاء أو تعديل) — التحقق أولًا، ثم الكتابة،
  /// ثم إعادة التحميل + توست `savedToast`.
  Future<bool> save({
    ProfileContent? existing,
    required ContentInput input,
  }) async {
    if (state.saving) return false;
    final errorKey = validateContentInput(input);
    if (errorKey != null) {
      state = state.copyWith(errorKey: errorKey);
      return false;
    }
    state = state.copyWith(
      saving: true,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      if (existing == null) {
        await _repo.createContent(await _teacherId(), input);
      } else {
        await _repo.updateContent(existing.id, input);
      }
      state = state.copyWith(saving: false, messageKey: 'profile_saved_toast');
      await load();
      state = state.copyWith(messageKey: 'profile_saved_toast');
      return true;
    } on AppError catch (e) {
      state = state.copyWith(saving: false, errorKey: e.arbKey);
      return false;
    }
  }

  /// تبديل نشر/مسودة لعنصر قائم.
  Future<void> togglePublished(ProfileContent item) async {
    try {
      await _repo.updateContent(
        item.id,
        ContentInput(
          kind: item.kind,
          title: item.title,
          description: item.description,
          body: item.body,
          externalUrl: item.externalUrl,
          isPublished: !item.isPublished,
        ),
      );
      await load();
      state = state.copyWith(messageKey: 'profile_saved_toast');
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }

  /// اختيار PDF كتاب من الجهاز ورفعه — يعيد الرابط العام ليملأ
  /// حقل الرابط (الحفظ خطوة منفصلة كما في الويب — 0105).
  Future<String?> pickAndUploadBookPdf() async {
    if (state.uploading) return null;
    final picked = await ref.read(profilePdfPickerProvider).pick();
    if (picked == null) return null;
    state = state.copyWith(
      uploading: true,
      clearErrorKey: true,
      clearUploadedName: true,
    );
    try {
      final url = await _repo.uploadBookPdf(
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

  void requestDelete(String id) => state = state.copyWith(deletingId: id);
  void cancelDelete() => state = state.copyWith(clearDeletingId: true);

  Future<void> confirmDelete() async {
    final id = state.deletingId;
    if (id == null) return;
    state = state.copyWith(clearDeletingId: true);
    try {
      await _repo.deleteContent(id);
      await load();
      state = state.copyWith(messageKey: 'profile_saved_toast');
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }
}

final profileContentViewModelProvider =
    NotifierProvider<ProfileContentViewModel, ProfileContentState>(
  ProfileContentViewModel.new,
);
