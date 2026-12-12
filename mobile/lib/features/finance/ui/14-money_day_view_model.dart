import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_shared.dart';

/// حالة مال اليوم `/money/day` — تدقيق اليوم + الخزنة والإغلاق،
/// وبوابة مالك قبل أي قراءة مالية.
class MoneyDayState {
  const MoneyDayState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.teacherId = '',
    this.today = '',
    this.date = '',
    this.summary,
    this.closings = const [],
    this.auditRunning = false,
    this.auditData,
    this.auditFailed = false,
  });

  final bool loading;
  final bool isOwner;
  final AppError? error;
  final String teacherId;
  final String today;
  final String date;
  final DaySummary? summary;
  final List<DailyClosing> closings;
  final bool auditRunning;
  final DailyAuditData? auditData;
  final bool auditFailed;

  MoneyDayState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    String? teacherId,
    String? today,
    String? date,
    DaySummary? summary,
    List<DailyClosing>? closings,
    bool? auditRunning,
    DailyAuditData? auditData,
    bool clearAudit = false,
    bool? auditFailed,
  }) => MoneyDayState(
    loading: loading ?? this.loading,
    isOwner: isOwner ?? this.isOwner,
    error: clearError ? null : (error ?? this.error),
    teacherId: teacherId ?? this.teacherId,
    today: today ?? this.today,
    date: date ?? this.date,
    summary: summary ?? this.summary,
    closings: closings ?? this.closings,
    auditRunning: auditRunning ?? this.auditRunning,
    auditData: clearAudit ? null : (auditData ?? this.auditData),
    auditFailed: auditFailed ?? this.auditFailed,
  );
}

class MoneyDayViewModel extends Notifier<MoneyDayState> {
  @override
  MoneyDayState build() {
    Future.microtask(load);
    return const MoneyDayState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final gate = await resolveMoneyGate(ref);
      final today = dateStrOf(ref.read(nowProvider)());
      final date = state.date.isEmpty ? today : state.date;
      if (!gate.isOwner) {
        state = state.copyWith(
          loading: false,
          isOwner: false,
          teacherId: gate.teacherId,
          today: today,
          date: date,
        );
        return;
      }
      final repo = ref.read(moneyRepositoryProvider);
      final results = await Future.wait<dynamic>([
        repo.daySummary(gate.teacherId, date),
        repo.closings(gate.teacherId),
      ]);
      state = state.copyWith(
        loading: false,
        isOwner: true,
        teacherId: gate.teacherId,
        today: today,
        date: date,
        summary: results[0] as DaySummary,
        closings: results[1] as List<DailyClosing>,
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  Future<void> selectDate(String date) async {
    if (date == state.date || date.compareTo(state.today) > 0) return;
    state = state.copyWith(
      date: date,
      loading: true,
      clearError: true,
      clearAudit: true,
      auditFailed: false,
    );
    try {
      final summary = await ref
          .read(moneyRepositoryProvider)
          .daySummary(state.teacherId, date);
      state = state.copyWith(loading: false, summary: summary);
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  Future<void> runAudit() async {
    state = state.copyWith(
      auditRunning: true,
      clearAudit: true,
      auditFailed: false,
    );
    try {
      final data = await ref
          .read(moneyRepositoryProvider)
          .dailyAudit(state.teacherId, state.today);
      state = state.copyWith(auditRunning: false, auditData: data);
    } catch (_) {
      // التدقيق لا يخترع تقريرًا عند الفشل — سطر خطأ مصمم فقط.
      state = state.copyWith(auditRunning: false, auditFailed: true);
    }
  }
}

final moneyDayViewModelProvider =
    NotifierProvider<MoneyDayViewModel, MoneyDayState>(MoneyDayViewModel.new);
