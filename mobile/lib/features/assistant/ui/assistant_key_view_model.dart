import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';

class AssistantKeyState {
  const AssistantKeyState({
    this.status = const UiState.loading(),
    this.isOwner = false,
    this.isDemo = false,
    this.loaded = false,
    this.provider = AssistantProviderId.gemini,
    this.model = '',
    this.baseUrl = '',
    this.keyValue = '',
    this.saving = false,
    this.removing = false,
    this.confirmRemove = false,
    this.messageKey,
    this.errorKey,
    this.clearKeyNonce = 0,
  });

  /// حالة المفتاح (تحميل/بيانات/خطأ).
  final UiState<ProviderKeyStatus> status;

  /// هل المستخدم الحالي مالك السنتر — الشاشة مالك فقط (مرآة
  /// `AssistantKeyCard.tsx`: تعود null لغير المالك).
  final bool isOwner;

  /// هل الحساب الحالي هو الديمو المشترك (0081) — البطاقة كلها
  /// قراءة فقط (ملاحظة + تعطيل الحقول والأزرار)؛ والقفل الحقيقي
  /// خادمي في المهاجرة (يرفض الحفظ/الحذف أصلًا).
  final bool isDemo;

  /// اكتمل فحص المالك + الحالة (قبلها شاشة تحميل).
  final bool loaded;

  /// حقول النموذج (تُزامَن من الـView عند كل تغيير).
  final AssistantProviderId provider;
  final String model;
  final String baseUrl;
  final String keyValue;

  final bool saving;
  final bool removing;

  /// تأكيد الإزالة بخطوتين — الضغطة الأولى تفعّله فقط.
  final bool confirmRemove;

  /// مفتاح ARB لرسالة نجاح آخر أمر (الـView تترجمه).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  /// عدّاد مسح حقل المفتاح بعد حفظ ناجح (الـView تستمع له).
  final int clearKeyNonce;

  ProviderKeyStatus? get keyStatus {
    return switch (status) {
      UiData(value: final s) => s,
      _ => null,
    };
  }

  AssistantKeyState copyWith({
    UiState<ProviderKeyStatus>? status,
    bool? isOwner,
    bool? isDemo,
    bool? loaded,
    AssistantProviderId? provider,
    String? model,
    String? baseUrl,
    String? keyValue,
    bool? saving,
    bool? removing,
    bool? confirmRemove,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
    int? clearKeyNonce,
  }) =>
      AssistantKeyState(
        status: status ?? this.status,
        isOwner: isOwner ?? this.isOwner,
        isDemo: isDemo ?? this.isDemo,
        loaded: loaded ?? this.loaded,
        provider: provider ?? this.provider,
        model: model ?? this.model,
        baseUrl: baseUrl ?? this.baseUrl,
        keyValue: keyValue ?? this.keyValue,
        saving: saving ?? this.saving,
        removing: removing ?? this.removing,
        confirmRemove: confirmRemove ?? this.confirmRemove,
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
        clearKeyNonce: clearKeyNonce ?? this.clearKeyNonce,
      );
}

/// فيوموديل شاشة مفتاح مزوّد المساعد (F3-T2 — عقود v3.1 §9-1).
///
/// مرآة `AssistantKeyCard.tsx`: مالك فقط (المقارنة
/// `currentWorkspace().ownerUserId == currentUserId` — نفس
/// `TeacherMember.role` بالمعنى)؛ الحفظ يعرض الحالة فقط (محفوظ
/// بتاريخ… + المزوّد + النموذج) والمفتاح نفسه write-only يُمسح
/// بعد الحفظ؛ والحذف بتأكيد خطوتين؛ والديمو قراءة فقط
/// (`isDemoEmail` على بريد الجلسة الحالية — نظير `useAuth` في
/// الويب — والقفل الحقيقي خادمي في مهاجرة 0081).
class AssistantKeyViewModel extends Notifier<AssistantKeyState> {
  @override
  AssistantKeyState build() {
    Future.microtask(load);
    return const AssistantKeyState();
  }

  AssistantService get _service => ref.read(assistantServiceProvider);

  TeacherRepository get _teachers => ref.read(teacherRepositoryProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load() async {
    state = state.copyWith(status: const UiState.loading());
    try {
      final teacherId = await _teacherId();
      final workspace = await _teachers.currentWorkspace();
      final gateway = ref.read(authGatewayProvider);
      final uid = gateway.currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      final isDemo = isDemoEmail(gateway.currentUserEmail);
      state = state.copyWith(isOwner: isOwner, isDemo: isDemo, loaded: true);
      if (!isOwner) return;
      final keyStatus = await _service.keyStatus(teacherId);
      state = state.copyWith(
        status: UiState.data(keyStatus),
        provider: AssistantProviderId.fromWire(keyStatus.provider) ??
            AssistantProviderId.gemini,
      );
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e), loaded: true);
    } catch (_) {
      state = state.copyWith(
        status: UiState.error(AppError.unknown()),
        loaded: true,
      );
    }
  }

  void setProvider(AssistantProviderId provider) {
    state = state.copyWith(
      provider: provider,
      clearMessageKey: true,
      clearErrorKey: true,
    );
  }

  void setModel(String model) {
    state = state.copyWith(model: model, clearErrorKey: true);
  }

  void setBaseUrl(String baseUrl) {
    state = state.copyWith(baseUrl: baseUrl, clearErrorKey: true);
  }

  void setKeyValue(String keyValue) {
    state = state.copyWith(keyValue: keyValue, clearErrorKey: true);
  }

  Future<void> save() async {
    if (state.saving || state.isDemo) return;
    final input = ProviderKeyInput(
      provider: state.provider,
      model: state.model.isEmpty ? null : state.model,
      baseUrl: state.baseUrl.isEmpty ? null : state.baseUrl,
      keyValue: state.keyValue,
    );
    final invalidKey = input.validate();
    if (invalidKey != null) {
      state = state.copyWith(errorKey: invalidKey, clearMessageKey: true);
      return;
    }
    state = state.copyWith(
      saving: true,
      clearErrorKey: true,
      clearMessageKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final keyStatus = await _service.saveProviderKey(teacherId, input);
      state = state.copyWith(
        status: UiState.data(keyStatus),
        keyValue: '',
        clearKeyNonce: state.clearKeyNonce + 1,
        messageKey: 'assistant_key_saved_msg',
      );
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(errorKey: 'assistant_key_save_failed');
    } finally {
      state = state.copyWith(saving: false);
    }
  }

  /// الإزالة بتأكيد خطوتين: الأولى تفعّل التأكيد فقط، والتانية
  /// تنفّذ (مرآة `AssistantKeyCard.tsx`).
  Future<void> remove() async {
    if (state.removing || state.isDemo) return;
    if (!state.confirmRemove) {
      state = state.copyWith(confirmRemove: true);
      return;
    }
    state = state.copyWith(removing: true, clearErrorKey: true);
    try {
      final teacherId = await _teacherId();
      await _service.deleteProviderKey(teacherId);
      state = state.copyWith(
        status: const UiState.data(
          ProviderKeyStatus(
            isSet: false,
            provider: null,
            model: null,
            updatedAt: null,
          ),
        ),
        confirmRemove: false,
        messageKey: 'assistant_key_removed_msg',
      );
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(errorKey: 'assistant_key_save_failed');
    } finally {
      state = state.copyWith(removing: false);
    }
  }

  void cancelRemoveConfirm() {
    if (state.confirmRemove) {
      state = state.copyWith(confirmRemove: false);
    }
  }
}

final assistantKeyViewModelProvider =
    NotifierProvider<AssistantKeyViewModel, AssistantKeyState>(
  AssistantKeyViewModel.new,
);
