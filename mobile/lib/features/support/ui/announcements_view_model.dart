// فيوموديل قائمة الإعلانات — عقود v3.0 §9-5.
// `UiData(null)` = «قريبًا» مصممة (الدالة غير موجودة — 0065 لم
// تُطبَّق بعد)؛ `UiData([])` = فارغة؛ أي خطأ آخر = خطأ صريح
// مع إعادة المحاولة.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/support/domain/models/support.dart';

class AnnouncementsViewModel
    extends Notifier<UiState<List<PlatformAnnouncement>?>> {
  @override
  UiState<List<PlatformAnnouncement>?> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    try {
      final repository = ref.read(supportRepositoryProvider);
      final announcements = await repository.myAnnouncements();
      state = UiState.data(announcements);
      // إقرار القراءة (0118): كل إعلان معروض يُقرّ — best-effort.
      final shown = announcements ?? const [];
      if (shown.isNotEmpty) {
        await repository.markAnnouncementsRead([
          for (final announcement in shown) announcement.id,
        ]);
      }
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (e) {
      state = UiState.error(AppError.unknown());
    }
  }
}

final announcementsViewModelProvider = NotifierProvider<AnnouncementsViewModel,
    UiState<List<PlatformAnnouncement>?>>(
  AnnouncementsViewModel.new,
);
