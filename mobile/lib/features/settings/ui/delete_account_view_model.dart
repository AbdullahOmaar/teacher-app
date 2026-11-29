import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// حالة تدفق حذف الحساب — آلة الخطوات الثلاث كما في
/// `DeleteAccountCard.tsx` في الويب: زر مسلّح ← كتابة بريد الحساب
/// كاملاً للتأكيد ← كلمة السر (إعادة مصادقة) ← تقرير الحذف الناعم.
class DeleteAccountState {
  const DeleteAccountState({
    this.armed = false,
    this.busy = false,
    this.report,
    this.error,
  });

  /// true بعد ضغط «أريد حذف حسابي» — يُظهر حقلي التأكيد.
  final bool armed;

  /// true أثناء نداء الحذف.
  final bool busy;

  /// تقرير الحذف الناعم عند النجاح (لا رجوع فيه).
  final DeleteAccountReport? report;

  /// خطأ الحذف — الـView تترجمه (مفاتيح الحذف بلا مقابل في ARB
  /// بعد؛ انظر `deleteAccountErrorMessage` في الحوار).
  final AppError? error;

  bool get done => report != null;

  DeleteAccountState copyWith({
    bool? armed,
    bool? busy,
    DeleteAccountReport? report,
    AppError? error,
    bool clearError = false,
  }) =>
      DeleteAccountState(
        armed: armed ?? this.armed,
        busy: busy ?? this.busy,
        report: report ?? this.report,
        error: clearError ? null : (error ?? this.error),
      );
}

/// فيوموديل حذف الحساب (F2-T4 — عقود v2.0 §8-4).
/// الحذف عبر `SettingsRepository.deleteMyAccount` فقط — لا نداء
/// Supabase هنا (الريبو هو SSOT)؛ والتحقق من التأكيد يتم في
/// الريبو (هو من يعرف بريد الحساب من الجلسة، كما في الويب).
class DeleteAccountViewModel extends Notifier<DeleteAccountState> {
  @override
  DeleteAccountState build() => const DeleteAccountState();

  void arm() {
    state = state.copyWith(armed: true, clearError: true);
  }

  void disarm() {
    state = state.copyWith(armed: false, clearError: true);
  }

  Future<void> confirm({
    required String password,
    required String confirmationEmail,
  }) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      // الريبو يقرأ بريد الحساب من جلسته هو (لا يُمرَّر البريد
      // المتوقَّع هنا — كما في `deleteMyAccount` في الويب).
      final report = await ref.read(settingsRepositoryProvider).deleteMyAccount(
            password: password,
            confirmationEmail: confirmationEmail,
          );
      state = state.copyWith(busy: false, report: report);
    } on AppError catch (e) {
      state = state.copyWith(busy: false, error: e);
    } catch (_) {
      state = state.copyWith(busy: false, error: AppError.unknown());
    }
  }
}

final deleteAccountViewModelProvider =
    NotifierProvider<DeleteAccountViewModel, DeleteAccountState>(
  DeleteAccountViewModel.new,
);
