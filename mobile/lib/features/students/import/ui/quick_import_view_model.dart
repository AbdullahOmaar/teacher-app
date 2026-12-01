import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/students/import/data/student_import_service.dart';
import 'package:mister/features/students/ui/students_list_view_model.dart';

/// حالة بطاقة الاستيراد النصي السريع في شاشة التصدير والاستيراد
/// (عقود v3.10 ‏§9-12 هـ — مستهلك ثانٍ لعقد الـbulk نفسه).
class QuickImportViewState {
  const QuickImportViewState({
    this.importing = false,
    this.failed = false,
    this.result,
  });

  final bool importing;

  /// فشل كلي (شبكة/خادم) — لا نتيجة جزئية تُعرض.
  final bool failed;
  final QuickImportResult? result;

  QuickImportViewState copyWith({
    bool? importing,
    bool? failed,
    QuickImportResult? result,
    bool clearResult = false,
  }) =>
      QuickImportViewState(
        importing: importing ?? this.importing,
        failed: failed ?? this.failed,
        result: clearResult ? null : (result ?? this.result),
      );
}

class QuickImportViewModel extends Notifier<QuickImportViewState> {
  @override
  QuickImportViewState build() => const QuickImportViewState();

  Future<void> run(
    String text, {
    required String Function(String firstName) guardianNameFor,
  }) async {
    if (state.importing || text.trim().isEmpty) return;
    state = state.copyWith(importing: true, failed: false, clearResult: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final result = await ref.read(studentImportServiceProvider).quickImport(
            teacherId,
            text,
            guardianNameFor: guardianNameFor,
          );
      state = state.copyWith(importing: false, result: result);
      ref.invalidate(studentsListViewModelProvider);
    } catch (_) {
      state = state.copyWith(importing: false, failed: true);
    }
  }
}

final quickImportViewModelProvider =
    NotifierProvider<QuickImportViewModel, QuickImportViewState>(
  QuickImportViewModel.new,
);
