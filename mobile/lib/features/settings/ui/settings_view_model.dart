import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// حالة نموذج الإعدادات — قيم الحقول حالة View (controllers)،
/// والفيوموديل يملك: التحميل + أمر الحفظ وحالته (نمط
/// `StudentFormViewModel`).
class SettingsFormState {
  const SettingsFormState({
    this.settings = const UiState.loading(),
    this.saving = false,
    this.saveError,
    this.saved = false,
  });

  /// الإعدادات المحمّلة من الريبو (أو خطأ تحميل inline).
  final UiState<TeacherSettings> settings;

  final bool saving;

  /// مفتاح ARB لخطأ الحفظ — الـView تترجمه عبر `localizeAppError`،
  /// لا نص خام.
  final String? saveError;

  /// true بعد حفظ ناجح (لتوست التأكيد) — تُصفّر عند بدء حفظ جديد.
  final bool saved;

  SettingsFormState copyWith({
    UiState<TeacherSettings>? settings,
    bool? saving,
    String? saveError,
    bool clearSaveError = false,
    bool? saved,
  }) =>
      SettingsFormState(
        settings: settings ?? this.settings,
        saving: saving ?? this.saving,
        saveError: clearSaveError ? null : (saveError ?? this.saveError),
        saved: saved ?? this.saved,
      );
}

/// فيوموديل الإعدادات الكاملة (F2-T4 — عقود v2.2 §8-4).
/// الحفظ: تطبيع ثم تحقق بنفس قواعد الويب (`validateTeacherSettingsInput`)
/// ثم `SettingsRepository.update` ثم إعادة تحميل. و`saveAll` يحفظ
/// الإعدادات + دخول البوابات (عبر `updatePortalAccess` المنفصلة)
/// في دورة حفظ واحدة — توست تأكيد واحد.
class SettingsViewModel extends Notifier<SettingsFormState> {
  @override
  SettingsFormState build() {
    Future.microtask(load);
    return const SettingsFormState();
  }

  Future<void> load() async {
    state = state.copyWith(settings: const UiState.loading());
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final settings = await ref.read(settingsRepositoryProvider).get(teacherId);
      state = state.copyWith(settings: UiState.data(settings));
    } on AppError catch (e) {
      state = state.copyWith(settings: UiState.error(e));
    } catch (_) {
      state = state.copyWith(settings: UiState.error(AppError.unknown()));
    }
  }

  Future<void> save(TeacherSettingsInput raw) async {
    state = state.copyWith(
      saving: true,
      clearSaveError: true,
      saved: false,
    );
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final input = raw.normalized();
      final errorKey = validateTeacherSettingsInput(input, teacherId);
      if (errorKey != null) {
        throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
      }
      await ref.read(settingsRepositoryProvider).update(teacherId, input);
      final settings = await ref.read(settingsRepositoryProvider).get(teacherId);
      state = state.copyWith(
        saving: false,
        settings: UiState.data(settings),
        saved: true,
      );
    } on AppError catch (e) {
      state = state.copyWith(saving: false, saveError: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        saving: false,
        saveError: AppError.unknown().arbKey,
      );
    }
  }
  /// حفظ شامل (v2.2): الإعدادات عبر `update` + دخول البوابات عبر
  /// `updatePortalAccess` المنفصلة — ثم إعادة تحميل واحدة.
  Future<void> saveAll(
    TeacherSettingsInput raw,
    PortalAccessSettings access,
  ) async {
    state = state.copyWith(
      saving: true,
      clearSaveError: true,
      saved: false,
    );
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final input = raw.normalized();
      final errorKey = validateTeacherSettingsInput(input, teacherId);
      if (errorKey != null) {
        throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
      }
      final repo = ref.read(settingsRepositoryProvider);
      await repo.update(teacherId, input);
      await repo.updatePortalAccess(teacherId, access);
      final settings = await repo.get(teacherId);
      state = state.copyWith(
        saving: false,
        settings: UiState.data(settings),
        saved: true,
      );
    } on AppError catch (e) {
      state = state.copyWith(saving: false, saveError: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        saving: false,
        saveError: AppError.unknown().arbKey,
      );
    }
  }
}

final settingsViewModelProvider =
    NotifierProvider<SettingsViewModel, SettingsFormState>(
  SettingsViewModel.new,
);
