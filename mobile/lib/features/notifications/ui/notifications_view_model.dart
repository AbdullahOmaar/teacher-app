import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';

/// فيوموديل الإشعارات — قائمة التنبيهات المشتقة كما في الويب
/// (`fetchAlerts`: الترتيب القانوني att ← absence ← prepaid ←
/// ‏fin ← grade ← proof ← backup).
class NotificationsViewModel extends Notifier<UiState<List<AlertItem>>> {
  @override
  UiState<List<AlertItem>> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final items =
          await ref.read(notificationsRepositoryProvider).alerts(teacherId);
      state = UiState.data(items);
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final notificationsViewModelProvider =
    NotifierProvider<NotificationsViewModel, UiState<List<AlertItem>>>(
  NotificationsViewModel.new,
);
