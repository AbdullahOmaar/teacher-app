import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_shared.dart';

/// حالة فهرس المال `/money` — بوابة مالك فقط كما MoneyGate في
/// الويب؛ لا قراءة مالية أصلًا لغير المالك.
class MoneyIndexState {
  const MoneyIndexState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.currentMonth = '',
  });

  final bool loading;
  final bool isOwner;
  final AppError? error;
  final String currentMonth;

  MoneyIndexState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    String? currentMonth,
  }) => MoneyIndexState(
    loading: loading ?? this.loading,
    isOwner: isOwner ?? this.isOwner,
    error: clearError ? null : (error ?? this.error),
    currentMonth: currentMonth ?? this.currentMonth,
  );
}

class MoneyIndexViewModel extends Notifier<MoneyIndexState> {
  @override
  MoneyIndexState build() {
    Future.microtask(load);
    return const MoneyIndexState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final gate = await resolveMoneyGate(ref);
      final now = ref.read(nowProvider)();
      state = state.copyWith(
        loading: false,
        isOwner: gate.isOwner,
        currentMonth: monthStartOf(dateStrOf(now)),
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }
}

final moneyIndexViewModelProvider =
    NotifierProvider<MoneyIndexViewModel, MoneyIndexState>(
      MoneyIndexViewModel.new,
    );
