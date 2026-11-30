import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

class ProfilePostsState {
  const ProfilePostsState({
    this.status = const UiState.loading(),
    this.saving = false,
    this.deletingId,
    this.messageKey,
    this.errorKey,
  });

  final UiState<List<ProfilePost>> status;
  final bool saving;

  /// معرّف المنشور الجاري حذفه (تأكيد خطوتين في الـView).
  final String? deletingId;

  /// مفتاح ARB لرسالة نجاح آخر أمر (الـView تترجمه).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  List<ProfilePost> get posts => switch (status) {
        UiData(value: final p) => p,
        _ => const [],
      };

  ProfilePostsState copyWith({
    UiState<List<ProfilePost>>? status,
    bool? saving,
    String? deletingId,
    bool clearDeletingId = false,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      ProfilePostsState(
        status: status ?? this.status,
        saving: saving ?? this.saving,
        deletingId: clearDeletingId ? null : (deletingId ?? this.deletingId),
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل شاشة إدارة منشورات الصفحة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfilePostsPage.tsx`: قائمة + محرر (عنوان ≤160 + نص
/// ≤20000 + نشر/مسودة) + تبديل نشر/إلغاء نشر + حذف بتأكيد +
/// حالة فراغ + `savedToast` عند النجاح؛ والتحقق قبل الكتابة:
/// العنوان **والنص** (فارغ ⇒ `errTitleRequired`/`errBodyRequired`).
class ProfilePostsViewModel extends Notifier<ProfilePostsState> {
  @override
  ProfilePostsState build() {
    Future.microtask(load);
    return const ProfilePostsState();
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
      final posts = await _repo.myPosts(await _teacherId());
      state = state.copyWith(status: UiState.data(posts));
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e));
    }
  }

  /// حفظ منشور (إنشاء أو تعديل) — التحقق أولًا، ثم الكتابة،
  /// ثم إعادة التحميل + توست `savedToast`.
  Future<bool> save({ProfilePost? existing, required PostInput input}) async {
    if (state.saving) return false;
    final errorKey = validatePostInput(input);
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
        await _repo.createPost(await _teacherId(), input);
      } else {
        await _repo.updatePost(existing.id, input);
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

  /// تبديل نشر/مسودة لمنشور قائم (مرآة زر النشر في الويب).
  Future<void> togglePublished(ProfilePost post) async {
    try {
      await _repo.updatePost(
        post.id,
        PostInput(
          title: post.title,
          body: post.body,
          isPublished: !post.isPublished,
        ),
      );
      await load();
      state = state.copyWith(messageKey: 'profile_saved_toast');
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }

  void requestDelete(String id) => state = state.copyWith(deletingId: id);
  void cancelDelete() => state = state.copyWith(clearDeletingId: true);

  Future<void> confirmDelete() async {
    final id = state.deletingId;
    if (id == null) return;
    state = state.copyWith(clearDeletingId: true);
    try {
      await _repo.deletePost(id);
      await load();
      state = state.copyWith(messageKey: 'profile_saved_toast');
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    }
  }
}

final profilePostsViewModelProvider =
    NotifierProvider<ProfilePostsViewModel, ProfilePostsState>(
  ProfilePostsViewModel.new,
);
