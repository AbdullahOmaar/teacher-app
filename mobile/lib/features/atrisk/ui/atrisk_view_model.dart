import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';

/// فيوموديل قائمة «معرّضون للفقد» (F2-T2) — مصدرها RPC الويب
/// عبر AtRiskRepository.fetch (القائمة مباشرة — v2.2).
class AtRiskViewModel extends Notifier<UiState<List<AtRiskStudent>>> {
  @override
  UiState<List<AtRiskStudent>> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      state = UiState.data(
        await ref.read(atRiskRepositoryProvider).fetch(teacherId),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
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
