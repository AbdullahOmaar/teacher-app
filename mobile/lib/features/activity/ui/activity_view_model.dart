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

/// فيوموديل سجل النشاط (F2-T2) — قراءة فقط؛ التصفية خادمية
/// (v2.2: `list` بفلاتر ActivityFilters) — أي تغيير فلتر يعيد
/// الجلب من الريبو لا من الصفحة المحمّلة.
class ActivityViewModel extends Notifier<UiState<ActivityData>> {
  ActivityFilters _filters = const ActivityFilters();

  /// الفلاتر الحالية — لعرض حالة رقائق التصفية في الواجهة.
  ActivityFilters get filters => _filters;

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
      final items = await repo.list(teacherId, filters: _filters);
      final actors = await repo.actors(teacherId);
      state = UiState.data(ActivityData(items: items, actors: actors));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// تصفية بالفاعل (خادميًا) — null = كل الفاعلين.
  /// (البناء صريح هنا لأن copyWith لا يميّز «امسح» من «احتفظ».)
  Future<void> setActorFilter(String? actorId) async {
    _filters = ActivityFilters(
      eventType: _filters.eventType,
      actorId: actorId,
      fromDate: _filters.fromDate,
      toDate: _filters.toDate,
      search: _filters.search,
      limit: _filters.limit,
    );
    await load();
  }
}

final activityViewModelProvider =
    NotifierProvider<ActivityViewModel, UiState<ActivityData>>(
  ActivityViewModel.new,
);
