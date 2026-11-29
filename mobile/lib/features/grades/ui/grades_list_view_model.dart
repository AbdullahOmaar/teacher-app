import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';

/// بيانات قائمة التقييمات — التقييمات + مجموعات التصفية.
class GradesData {
  const GradesData({required this.items, required this.groups});

  final List<AssessmentListItem> items;
  final List<Group> groups;
}

/// فيوموديل قائمة التقييمات (امتحانات وواجبات) — الأحدث أولًا من الريبو.
class GradesListViewModel extends Notifier<UiState<GradesData>> {
  @override
  UiState<GradesData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final items = await ref.read(gradesRepositoryProvider).list(teacherId);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      state = UiState.data(GradesData(items: items, groups: groups));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final gradesListViewModelProvider =
    NotifierProvider<GradesListViewModel, UiState<GradesData>>(
  GradesListViewModel.new,
);
