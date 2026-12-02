import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/error_log/data/client_error_reporter.dart';
import 'package:mister/features/error_log/domain/error_report.dart';

/// حالة صفحة سجل الأخطاء: لقطة القارئ + علم الملكية (البطاقة
/// للمالك فقط — القراءة RLS مالك فقط أصلًا، مرآة `ErrorLogCard`).
class ErrorLogViewState {
  const ErrorLogViewState({
    this.status = const UiState.loading(),
    this.isOwner = false,
    this.loaded = false,
  });

  final UiState<ErrorLogSnapshot> status;
  final bool isOwner;
  final bool loaded;

  ErrorLogViewState copyWith({
    UiState<ErrorLogSnapshot>? status,
    bool? isOwner,
    bool? loaded,
  }) =>
      ErrorLogViewState(
        status: status ?? this.status,
        isOwner: isOwner ?? this.isOwner,
        loaded: loaded ?? this.loaded,
      );
}

class ErrorLogViewModel extends Notifier<ErrorLogViewState> {
  @override
  ErrorLogViewState build() {
    Future.microtask(load);
    return const ErrorLogViewState();
  }

  ClientErrorReporter get _reporter => ref.read(clientErrorReporterProvider);

  Future<void> load() async {
    state = state.copyWith(status: const UiState.loading());
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      if (!isOwner) {
        state = state.copyWith(
          isOwner: false,
          loaded: true,
          status: const UiState.data(ErrorLogNotActive()),
        );
        return;
      }
      final snapshot =
          await ref.read(errorLogRepositoryProvider).last7Days(teacherId);
      state = state.copyWith(
        isOwner: true,
        loaded: true,
        status: UiState.data(snapshot),
      );
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e), loaded: true);
    }
  }

  /// بلاغ تجريبي من البطاقة نفسها (مرآة زر الويب): يُرسل عبر
  /// المُرسِل ثم يُعاد الجلب بعد مهلة قصيرة ليراه المالك في العدّاد.
  Future<void> sendTestReport(String testMessage) async {
    _reporter.report(
      ErrorReportKind.unhandled,
      Exception(testMessage),
    );
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    await load();
  }
}

final errorLogViewModelProvider =
    NotifierProvider<ErrorLogViewModel, ErrorLogViewState>(
  ErrorLogViewModel.new,
);
