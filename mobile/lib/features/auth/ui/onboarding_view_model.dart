import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/ui/handle_field.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// حالة شاشة إكمال الحساب — مرآة `Onboarding` في الويب.
class OnboardingState {
  const OnboardingState({
    this.busy = false,
    this.error,
    this.pendingHandle,
  });

  final bool busy;
  final AppError? error;

  /// اسم محفوظ معلّقًا لما بعد التفعيل (D121) — الـView تعرض
  /// ملاحظة `auth_handle_pending_activation` به.
  final String? pendingHandle;

  OnboardingState copyWith({
    bool? busy,
    AppError? error,
    bool clearError = false,
    String? pendingHandle,
  }) {
    return OnboardingState(
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
      pendingHandle: pendingHandle ?? this.pendingHandle,
    );
  }
}

/// فيوموديل إكمال الحساب: إنشاء ملف المدرّس بالاسم المختار
/// داخل RPC الإنشاء نفسه (D121/0115)، وادعاء صريح عند الحاجة
/// مع حفظ معلّق عند رفض بوابة التفعيل — لا خطأ عام يضيّع
/// اختيار المستخدم. النجاح يُبطل حلّ الهوية فيعرض الغلاف
/// المحتوى (مرآة إبطال `current-teacher` في الويب).
class OnboardingViewModel extends Notifier<OnboardingState> {
  @override
  OnboardingState build() => const OnboardingState();

  /// true عند اكتمال الإنشاء (مع أو بلا اسم معلّق).
  Future<bool> submit({
    required String displayName,
    required String phone,
    required String handle,
    required HandleCheckState handleCheck,
  }) async {
    AppError? validation;
    if (displayName.trim().isEmpty) {
      validation = const AppError(
          kind: AppErrorKind.validation, arbKey: 'auth_name_required',);
    } else if (handle.isNotEmpty &&
        handleCheck.kind == HandleCheckKind.invalid) {
      validation = const AppError(
          kind: AppErrorKind.validation, arbKey: 'auth_handle_invalid',);
    } else if (handle.isNotEmpty &&
        handleCheck.kind == HandleCheckKind.reserved) {
      validation = const AppError(
          kind: AppErrorKind.validation, arbKey: 'auth_handle_reserved',);
    } else if (handle.isNotEmpty &&
        handleCheck.kind == HandleCheckKind.taken) {
      validation = const AppError(
          kind: AppErrorKind.validation, arbKey: 'auth_handle_taken',);
    }
    if (validation != null) {
      state = state.copyWith(error: validation);
      return false;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      final teachers = ref.read(teacherRepositoryProvider);
      final teacher = await teachers.ensureOwnProfile(
        displayName: displayName.trim(),
        phone: phone.trim().isEmpty ? null : phone.trim(),
        handle: handle.isEmpty ? null : handle,
      );
      if (handle.isNotEmpty &&
          teacher.handle != normalizeHandleInput(handle)) {
        try {
          await ref
              .read(handleServiceProvider)
              .claimHandle(teacher.id, handle);
        } on AppError catch (e) {
          if (e.arbKey == 'common_account_not_activated') {
            // 0091: الحساب الجديد غير مفعّل فترفض البوابة كتابة
            // الاسم — يُحفظ معلّقًا ويُطبّق أوتوماتيك عند
            // التفعيل، ونقول الحقيقة صراحة (مرآة الويب).
            await teachers.savePendingHandle(teacher.id, handle);
            state = state.copyWith(
              pendingHandle: normalizeHandleInput(handle),
            );
          } else if (e.arbKey != 'common_schema_missing') {
            // رفض حقيقي (اتّخد في سباق) يبقي المستخدم هنا
            // ليختار غيره — الملف قائم والادعاء آمن التكرار.
            // غياب 0085 = الميزة نائمة: الدخول يكمل بلا اسم.
            rethrow;
          }
        }
      }
      state = state.copyWith(busy: false);
      ref.invalidate(currentTeacherIdProvider);
      ref.invalidate(accountDeletedAtProvider);
      return true;
    } on AppError catch (e) {
      state = state.copyWith(busy: false, error: e);
      return false;
    } catch (_) {
      state = state.copyWith(
        busy: false,
        error: const AppError(
            kind: AppErrorKind.unknown, arbKey: 'auth_profile_create_failed',),
      );
      return false;
    }
  }

  Future<void> signOut() => ref.read(authRepositoryProvider).signOut();
}

final onboardingViewModelProvider =
    NotifierProvider<OnboardingViewModel, OnboardingState>(
  OnboardingViewModel.new,
);
