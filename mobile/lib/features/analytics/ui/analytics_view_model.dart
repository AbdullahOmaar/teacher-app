import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/analytics/domain/models/analytics.dart';

/// فيوموديل التحليلات (family بشهر البداية 'YYYY-MM-01').
///
/// ملاحظة عقد: `fetch` يأخذ `monthStart` فقط بلا مدى — المدى المعروض
/// هو ما يرجعه الريبو (`months.length`)؛ الواجهة لا تفترض مدى معينًا.
class AnalyticsViewModel
    extends FamilyNotifier<UiState<AnalyticsData>, String> {
  @override
  UiState<AnalyticsData> build(String monthStart) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final data = await ref
          .read(analyticsRepositoryProvider)
          .fetch(teacherId, monthStart: arg);
      state = UiState.data(data);
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final analyticsViewModelProvider = NotifierProvider.family<
    AnalyticsViewModel, UiState<AnalyticsData>, String>(
  AnalyticsViewModel.new,
);
