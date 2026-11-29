import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';

/// فيوموديل قائمة «معرّضون للفقد» (F2-T2) — مصدرها RPC الويب
/// عبر AtRiskRepository.fetch (القائمة مباشرة — v2.2).
///
/// F2-T6 — اسم السنتر لتحية واتساب: يُجلب بأفضل جهد من
/// SettingsRepository (‏`brand_name` — مرآة `brand.name` في الويب)
/// عند كل تحميل؛ null عند غيابه (اختبار بلا override أو خطأ) فيستخدم
/// الافتراضي من ARB (‏`atrisk_api_default_centre`) — لا يفشل تحميل
/// القائمة أبدًا بسبب الإعدادات.
class AtRiskViewModel extends Notifier<UiState<List<AtRiskStudent>>> {
  /// اسم السنتر لرسالة واتساب — null = الافتراضي من ARB.
  String? centreName;

  @override
  UiState<List<AtRiskStudent>> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final result =
          await ref.read(atRiskRepositoryProvider).fetch(teacherId);
      centreName = await _loadCentreName(teacherId);
      state = UiState.data(result);
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// اسم السنتر بأفضل جهد — أي فشل (بلا override في اختبار، أو
  /// خطأ شبكة) يعيد null بصمت؛ القائمة لا تعتمد عليه.
  Future<String?> _loadCentreName(String teacherId) async {
    try {
      final settings =
          await ref.read(settingsRepositoryProvider).get(teacherId);
      final name = settings.brandName?.trim();
      return (name == null || name.isEmpty) ? null : name;
    } catch (_) {
      return null;
    }
  }

  /// تعليم طالب كمُتابَع (RPC + صف سجل نشاط) — يعيد AppError عند
  /// الفشل؛ الأخطاء هنا توست (نمط ‏*_toast — عقد v1.1 §5-3).
  Future<AppError?> markFollowedUp(String studentId) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(atRiskRepositoryProvider).markFollowedUp(
            teacherId,
            studentId,
          );
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final atRiskViewModelProvider =
    NotifierProvider<AtRiskViewModel, UiState<List<AtRiskStudent>>>(
  AtRiskViewModel.new,
);
