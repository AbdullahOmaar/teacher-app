import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/domain/models/activity.dart';

/// بيانات سجل النشاط — آخر صفحة أحداث + خيارات الفاعلين للتصفية.
class ActivityData {
  const ActivityData({required this.items, required this.actors});

  final List<ActivityLogItem> items;
  final List<ActivityActorOption> actors;
}

/// فيوموديل سجل النشاط (F2-T2) — قراءة فقط؛ العقد list() بلا
/// معاملات تصفية (الويب يصفّي خادميًا) فالتصفية هنا محلية على
/// الصفحة المحمّلة.
class ActivityViewModel extends Notifier<UiState<ActivityData>> {
  @override
  UiState<ActivityData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(activityRepositoryProvider);
      final items = await repo.list(teacherId);
      final actors = await repo.actors(teacherId);
      state = UiState.data(ActivityData(items: items, actors: actors));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final activityViewModelProvider =
    NotifierProvider<ActivityViewModel, UiState<ActivityData>>(
  ActivityViewModel.new,
);
